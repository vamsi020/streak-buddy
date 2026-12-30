import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';
import 'pulse_remote_gateway.dart';

/// Edge Function name serving the read-only Social Pulse heatmap contract
/// (`GET /functions/v1/get-pulse-heatmap`, Spec 004).
const String kPulseHeatmapFunctionName = 'get-pulse-heatmap';

/// Remote data source boundary for the Social Pulse global heatmap and topic
/// drill-down response contract (Spec 004, ADR 011).
///
/// Implementations must return validated [PulseHeatmapResponse] values and
/// map transport/server failures to typed [PulseException]s with static,
/// sanitized messages so raw server text, tokens, or query parameters never
/// leak into exceptions or logs.
abstract interface class PulseHeatmapRemoteDataSource {
  /// Fetches the heatmap for [window], optionally narrowed to [topicId].
  Future<PulseHeatmapResponse> fetchHeatmap({
    required PulseHeatmapWindow window,
    String? topicId,
  });
}

/// Decodes a raw `get-pulse-heatmap` JSON payload (decoded object or JSON
/// string) into a validated [PulseHeatmapResponse].
///
/// Throws a typed [PulseException] with
/// [PulseErrorCode.invalidPayload] when the payload is malformed or violates
/// the frozen response contract.
PulseHeatmapResponse decodePulseHeatmapResponse(Object? data) {
  return PulseHeatmapResponse.fromJson(_decodeJsonObject(data));
}

Map<String, Object?> _decodeJsonObject(Object? data) {
  if (data is Map) {
    return <String, Object?>{
      for (final entry in data.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
  if (data is String) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return <String, Object?>{
          for (final entry in decoded.entries)
            if (entry.key is String) entry.key as String: entry.value,
        };
      }
    } on FormatException {
      // Fall through to the typed invalid_payload error below.
    }
  }
  throw const PulseException(
    PulseErrorCode.invalidPayload,
    'Unexpected response format for get-pulse-heatmap.',
  );
}

/// No-network [PulseHeatmapRemoteDataSource] used when `CloudMode.unavailable`
/// or no Supabase client exists.
final class UnavailablePulseHeatmapRemoteDataSource
    implements PulseHeatmapRemoteDataSource {
  const UnavailablePulseHeatmapRemoteDataSource();

  @override
  Future<PulseHeatmapResponse> fetchHeatmap({
    required PulseHeatmapWindow window,
    String? topicId,
  }) async {
    throw const CloudUnavailableException();
  }
}

/// Production [PulseHeatmapRemoteDataSource] backed by the
/// `get-pulse-heatmap` Edge Function (`GET` with query parameters).
///
/// Never logs tokens, query parameters, or the response body.
final class SupabasePulseHeatmapRemoteDataSource
    implements PulseHeatmapRemoteDataSource {
  final supabase.SupabaseClient _client;

  const SupabasePulseHeatmapRemoteDataSource(this._client);

  @override
  Future<PulseHeatmapResponse> fetchHeatmap({
    required PulseHeatmapWindow window,
    String? topicId,
  }) async {
    try {
      final response = await _client.functions.invoke(
        kPulseHeatmapFunctionName,
        method: supabase.HttpMethod.get,
        queryParameters: <String, dynamic>{
          'window': window.wireValue,
          'topic_id': ?topicId,
        },
      );
      return decodePulseHeatmapResponse(response.data);
    } on supabase.FunctionsFetchException {
      // FunctionsFetchException is thrown when the request never reached the
      // function (DNS/socket/IO failure). Its wrapped cause is not always
      // visible to mapSupabasePulseError, so preserve the offline semantics
      // explicitly while still using the shared sanitizer.
      throw mapSupabasePulseError(
        const SocketException('Failed to reach get-pulse-heatmap.'),
      );
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }
}

/// One recorded [FakePulseHeatmapRemoteDataSource.fetchHeatmap] invocation.
final class PulseHeatmapCall {
  final PulseHeatmapWindow window;
  final String? topicId;

  const PulseHeatmapCall({required this.window, this.topicId});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PulseHeatmapCall &&
          other.window == window &&
          other.topicId == topicId);

  @override
  int get hashCode => Object.hash(window, topicId);

  @override
  String toString() =>
      'PulseHeatmapCall(window: ${window.wireValue}, topicId: $topicId)';
}

final class _FakeHeatmapOutcome {
  final FutureOr<PulseHeatmapResponse> Function()? response;
  final Object? error;

  const _FakeHeatmapOutcome.response(this.response) : error = null;

  const _FakeHeatmapOutcome.error(this.error) : response = null;
}

/// Deterministic in-memory [PulseHeatmapRemoteDataSource] test double with
/// call recording, ordered queued responses/errors (including [Future] /
/// [Completer] responses for out-of-order race tests), error injection, and
/// raw fixture JSON parsing.
final class FakePulseHeatmapRemoteDataSource
    implements PulseHeatmapRemoteDataSource {
  final List<PulseHeatmapCall> calls = <PulseHeatmapCall>[];
  final List<_FakeHeatmapOutcome> _queue = <_FakeHeatmapOutcome>[];

  /// One-shot error consumed after any queued outcomes are exhausted.
  Object? nextError;

  /// Fallback handler invoked when the queue is empty and [nextError] is unset.
  FutureOr<PulseHeatmapResponse> Function(PulseHeatmapCall call)? onFetch;

  /// Queues a validated response for the next fetch.
  void enqueueResponse(PulseHeatmapResponse response) {
    _queue.add(_FakeHeatmapOutcome.response(() => response));
  }

  /// Queues a future response (for example `completer.future`) for the next
  /// fetch so tests can control completion ordering.
  void enqueueFuture(Future<PulseHeatmapResponse> future) {
    _queue.add(_FakeHeatmapOutcome.response(() => future));
  }

  /// Convenience wrapper around [enqueueFuture].
  void enqueueCompleter(Completer<PulseHeatmapResponse> completer) {
    enqueueFuture(completer.future);
  }

  /// Queues a raw JSON payload (map, JSON string, or fixture response map) for
  /// the next fetch, parsed through [decodePulseHeatmapResponse].
  void enqueueRawJson(Object? rawJson) {
    _queue.add(
      _FakeHeatmapOutcome.response(() => decodePulseHeatmapResponse(rawJson)),
    );
  }

  /// Queues an error for the next fetch. Errors are normalized through
  /// [mapSupabasePulseError] so raw messages never leak.
  void enqueueError(Object error) {
    _queue.add(_FakeHeatmapOutcome.error(error));
  }

  @override
  Future<PulseHeatmapResponse> fetchHeatmap({
    required PulseHeatmapWindow window,
    String? topicId,
  }) async {
    final call = PulseHeatmapCall(window: window, topicId: topicId);
    calls.add(call);
    try {
      if (_queue.isNotEmpty) {
        final outcome = _queue.removeAt(0);
        if (outcome.error != null) {
          throw mapSupabasePulseError(outcome.error!);
        }
        return await outcome.response!();
      }
      final queuedError = nextError;
      if (queuedError != null) {
        nextError = null;
        throw mapSupabasePulseError(queuedError);
      }
      final handler = onFetch;
      if (handler != null) {
        return await handler(call);
      }
      return PulseHeatmapResponse(
        window: window,
        generatedAt: DateTime.utc(2026, 12, 30, 12),
        cells: const <PulseHeatmapCell>[],
        suppressedNotice: true,
      );
    } on PulseException {
      rethrow;
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }
}
