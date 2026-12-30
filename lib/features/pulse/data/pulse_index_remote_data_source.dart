import 'dart:async';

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

  /// Returns the newest published snapshot rows (up to [limit]).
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
      final rows = await _client
          .from(snapshotsTable)
          .select(_snapshotColumns)
          .order('published_at', ascending: false)
          .order('period_key', ascending: false)
          .order('region_code', ascending: true)
          .limit(limit);
      return List<PulseIndexSnapshot>.unmodifiable(<PulseIndexSnapshot>[
        for (final row in rows)
          PulseIndexSnapshot.fromJson(_rowToJson(row, snapshotsTable)),
      ]);
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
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
