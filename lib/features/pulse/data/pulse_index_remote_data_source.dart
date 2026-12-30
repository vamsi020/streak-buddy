import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import 'pulse_remote_gateway.dart';

/// Read-only remote boundary for published Collective Wellbeing Index data
/// (Spec 004 H7a, ADR 016).
///
/// Reads `public.pulse_index_methods` and `public.pulse_index_snapshots` via
/// PostgREST SELECT only; RLS denies writes to authenticated clients.
abstract interface class PulseIndexRemoteDataSource {
  /// Returns the latest active published method row, or `null` when none is
  /// published yet.
  Future<PulseIndexMethod?> fetchActiveMethod();

  /// Returns every published snapshot row for the latest published
  /// `period_key` (never mixed with older weeks).
  ///
  /// [limit] is the page size used for paginated retrieval; it does not
  /// truncate the result set.
  Future<List<PulseIndexSnapshot>> fetchLatestSnapshots({int limit = 20});
}

/// No-network [PulseIndexRemoteDataSource] used when cloud mode is
/// unavailable; mirrors the envelope gateway convention by throwing
/// [CloudUnavailableException] so callers can render an offline state.
final class UnavailablePulseIndexRemoteDataSource
    implements PulseIndexRemoteDataSource {
  const UnavailablePulseIndexRemoteDataSource();

  @override
  Future<PulseIndexMethod?> fetchActiveMethod() async {
    throw const CloudUnavailableException();
  }

  @override
  Future<List<PulseIndexSnapshot>> fetchLatestSnapshots({
    int limit = 20,
  }) async {
    throw const CloudUnavailableException();
  }
}

/// Production [PulseIndexRemoteDataSource] backed by Supabase PostgREST SELECT
/// on the RLS-protected index tables.
final class SupabasePulseIndexRemoteDataSource
    implements PulseIndexRemoteDataSource {
  static const String methodsTable = 'pulse_index_methods';
  static const String snapshotsTable = 'pulse_index_snapshots';

  static const String _methodColumns =
      'version,dimensions_json,weights_json,confidence_method,rationale,'
      'active,published_at';

  static const String _snapshotColumns =
      'id,period_key,region_code,dimensions_json,weights_version,weights_json,'
      'confidence_bands_json,contributor_count_rounded,published_at';

  final supabase.SupabaseClient _client;

  const SupabasePulseIndexRemoteDataSource(this._client);

  @override
  Future<PulseIndexMethod?> fetchActiveMethod() async {
    try {
      final rows = await _client
          .from(methodsTable)
          .select(_methodColumns)
          .eq('active', true)
          .order('published_at', ascending: false)
          .order('version', ascending: false)
          .limit(1);
      if (rows.isEmpty) return null;
      return PulseIndexMethod.fromJson(_rowToJson(rows.first, methodsTable));
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<List<PulseIndexSnapshot>> fetchLatestSnapshots({
    int limit = 20,
  }) async {
    if (limit < 1) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Snapshot limit must be positive.',
      );
    }
    try {
      // Resolve the single latest published period first so the methodology
      // surface can never mix weeks or let older rows consume the page.
      final latestRows = await _client
          .from(snapshotsTable)
          .select('period_key')
          .order('published_at', ascending: false)
          .order('period_key', ascending: false)
          .limit(1);
      if (latestRows.isEmpty) {
        return const <PulseIndexSnapshot>[];
      }
      final latestPeriod = _parseLatestPeriodKey(latestRows.first);

      // Retrieve every qualifying region for that period page by page; no
      // fixed row cap (e.g. 20) may truncate the published week.
      final rows = <Map<String, Object?>>[];
      final seenRows = <String>{};
      var offset = 0;
      while (true) {
        final page = await _client
            .from(snapshotsTable)
            .select(_snapshotColumns)
            .eq('period_key', latestPeriod)
            .order('region_code', ascending: true)
            .range(offset, offset + limit - 1);
        if (page.isEmpty) break;
        var addedThisPage = 0;
        for (final rawRow in page) {
          final row = _rowToJson(rawRow, snapshotsTable);
          // Defensive filter: never leak another published period even if a
          // proxy or test double ignores the `period_key=eq.` predicate.
          final rowPeriod = row['period_key'];
          if (rowPeriod is String && rowPeriod != latestPeriod) continue;
          // Defensive guard against a transport/test double that ignores
          // offset/limit and returns the same page repeatedly.
          if (!seenRows.add(jsonEncode(row))) continue;
          rows.add(row);
          addedThisPage++;
        }
        if (page.length != limit || addedThisPage == 0) break;
        offset += limit;
      }

      return List<PulseIndexSnapshot>.unmodifiable(<PulseIndexSnapshot>[
        for (final row in rows) PulseIndexSnapshot.fromJson(row),
      ]);
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  String _parseLatestPeriodKey(Object? row) {
    final json = _rowToJson(row, snapshotsTable);
    final periodKey = json['period_key'];
    if (periodKey is! String || periodKey.trim().isEmpty) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Unexpected pulse_index_snapshots period row format.',
      );
    }
    return periodKey;
  }

  Map<String, Object?> _rowToJson(Object? row, String label) {
    if (row is! Map) {
      throw PulseException(
        PulseErrorCode.invalidPayload,
        'Unexpected $label row format.',
      );
    }
    final result = <String, Object?>{};
    for (final entry in row.entries) {
      final key = entry.key;
      if (key is! String) {
        throw PulseException(
          PulseErrorCode.invalidPayload,
          'Unexpected $label row key format.',
        );
      }
      result[key] = entry.value;
    }
    return result;
  }
}

/// Deterministic in-memory [PulseIndexRemoteDataSource] test double with
/// controllable responses, one-shot error injection, and call recording.
final class FakePulseIndexRemoteDataSource
    implements PulseIndexRemoteDataSource {
  PulseIndexMethod? activeMethod;
  List<PulseIndexSnapshot> snapshots;

  Object? nextMethodError;
  Object? nextSnapshotsError;

  int methodFetchCount = 0;
  int snapshotsFetchCount = 0;
  final List<int> requestedSnapshotLimits = <int>[];

  FutureOr<PulseIndexMethod?> Function()? onFetchActiveMethod;
  FutureOr<List<PulseIndexSnapshot>> Function(int limit)?
  onFetchLatestSnapshots;

  FakePulseIndexRemoteDataSource({
    this.activeMethod,
    List<PulseIndexSnapshot>? snapshots,
  }) : snapshots = snapshots ?? const <PulseIndexSnapshot>[];

  @override
  Future<PulseIndexMethod?> fetchActiveMethod() async {
    methodFetchCount++;
    final error = nextMethodError;
    if (error != null) {
      nextMethodError = null;
      throw mapSupabasePulseError(error);
    }
    final handler = onFetchActiveMethod;
    if (handler != null) {
      return await handler();
    }
    return activeMethod;
  }

  @override
  Future<List<PulseIndexSnapshot>> fetchLatestSnapshots({
    int limit = 20,
  }) async {
    snapshotsFetchCount++;
    requestedSnapshotLimits.add(limit);
    final error = nextSnapshotsError;
    if (error != null) {
      nextSnapshotsError = null;
      throw mapSupabasePulseError(error);
    }
    final handler = onFetchLatestSnapshots;
    if (handler != null) {
      return List<PulseIndexSnapshot>.unmodifiable(await handler(limit));
    }
    return List<PulseIndexSnapshot>.unmodifiable(snapshots);
  }
}
