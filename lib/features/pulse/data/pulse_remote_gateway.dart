import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../core/crypto/identity_service.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/pulse/pulse_contracts.dart';
import '../../../domain/sync/sync_contracts.dart';

/// Edge Function `get-pulse-heatmap` machine error code returned with HTTP 400
/// when a `topic_id` is unknown, cyclic, or dangling after alias resolution.
///
/// Kept outside the frozen [PulseErrorCode.all] contract set so existing
/// Pulse RPC/wire code assertions stay stable while the heatmap data source
/// preserves the server's not-found signal for the UI.
const String kPulseInvalidTopicErrorCode = 'invalid_topic';

/// Machine-readable error codes recognized by the Social Pulse remote gateway
/// (combines frozen [PulseErrorCode] values with shared transport codes from
/// [SyncErrorCode] and heatmap-specific Edge Function codes).
const Set<String> _knownPulseGatewayErrorCodes = <String>{
  ...PulseErrorCode.all,
  kPulseInvalidTopicErrorCode,
  SyncErrorCode.deviceKeyNotBound,
  SyncErrorCode.accountMerged,
  SyncErrorCode.networkUnavailable,
  SyncErrorCode.sessionExpired,
  SyncErrorCode.authRequired,
  SyncErrorCode.internalError,
};

/// Remote RPC and Edge Function boundary for Social Pulse (ADR 008, ADR 010,
/// ADR 013).
///
/// Separate from Slice 2 [SyncTransport] so `sync_push`/`sync_pull` remain
/// untouched.
abstract interface class PulseRemoteGateway {
  /// Invokes `pulse_push(p_device_public_key, p_events)`.
  Future<PulsePushResponse> pulsePush({
    required String devicePublicKey,
    required List<PulsePushEvent> events,
  });

  /// Invokes `pulse_pull(p_device_public_key, p_since_rev, p_limit)`.
  Future<PulsePullResponse> pulsePull({
    required String devicePublicKey,
    required int sinceRev,
    int limit = 100,
  });

  /// Invokes `pulse_catalog(p_questions_since_v, p_topics_since_v)`.
  Future<PulseCatalogResponse> pulseCatalog({
    required int questionsSinceVersion,
    required int topicsSinceVersion,
  });

  /// Invokes `pulse_activity_sync(p_device_public_key, p_dates)`.
  ///
  /// Sends [dates] as strict `YYYY-MM-DD` strings (`at most 1,000 per call`)
  /// and returns the caller's full sorted, unique server activity date set.
  Future<PulseActivitySyncResponse> pulseActivitySync({
    required String devicePublicKey,
    required List<LocalDate> dates,
  });

  /// Invokes Edge Function `classify-pulse-writing` with an Ed25519
  /// [SignedPayload] (`purpose: "pulse_classify"`).
  Future<PulseClassificationResult> classifyPulseWriting({
    required SignedPayload signedEnvelope,
  });
}

/// Maps Supabase PostgREST, Functions, and transport errors into typed,
/// sanitized [PulseException] instances preserving frozen Pulse and transport
/// error codes.
///
/// Security invariant: never includes writing plaintext, ciphertext, nonces,
/// DEK bytes, or auth tokens in the returned message.
PulseException mapSupabasePulseError(Object error) {
  if (error is PulseException) {
    return PulseException(error.code, _staticMessageForCode(error.code));
  }
  if (error is CloudUnavailableException) {
    return PulseException(
      SyncErrorCode.networkUnavailable,
      _staticMessageForCode(SyncErrorCode.networkUnavailable),
    );
  }
  if (error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException ||
      error is HttpException ||
      error is HandshakeException) {
    return PulseException(
      SyncErrorCode.networkUnavailable,
      _staticMessageForCode(SyncErrorCode.networkUnavailable),
    );
  }
  if (error is supabase.FunctionException) {
    return _mapFunctionException(error);
  }
  if (error is supabase.PostgrestException) {
    return _mapPostgrestException(error);
  }
  if (error is supabase.AuthException) {
    return PulseException(
      SyncErrorCode.sessionExpired,
      _staticMessageForCode(SyncErrorCode.sessionExpired),
    );
  }
  return PulseException(
    SyncErrorCode.internalError,
    _staticMessageForCode(SyncErrorCode.internalError),
  );
}

PulseException _mapFunctionException(supabase.FunctionException error) {
  final parsed = _parseErrorEnvelope(error.details);
  if (parsed != null) {
    return parsed;
  }
  final code = _codeFromHttpStatus(error.status);
  return PulseException(code, _staticMessageForCode(code));
}

PulseException _mapPostgrestException(supabase.PostgrestException error) {
  final directCode =
      _extractKnownCode(error.message) ??
      _extractKnownCode(error.details?.toString()) ??
      _extractKnownCode(error.hint);
  if (directCode != null) {
    return PulseException(directCode, _staticMessageForCode(directCode));
  }
  final mappedCode = switch (error.code) {
    'PGRST301' || 'PGRST302' => SyncErrorCode.sessionExpired,
    '42501' => SyncErrorCode.authRequired,
    '22P02' || '23514' => PulseErrorCode.invalidPayload,
    _ => SyncErrorCode.internalError,
  };
  return PulseException(mappedCode, _staticMessageForCode(mappedCode));
}

PulseException? _parseErrorEnvelope(Object? details) {
  Map<String, Object?>? map;
  if (details is Map) {
    map = _toStringKeyMap(details);
  } else if (details is String && details.trim().startsWith('{')) {
    try {
      final decoded = jsonDecode(details);
      if (decoded is Map) {
        map = _toStringKeyMap(decoded);
      }
    } on FormatException {
      return null;
    }
  }
  if (map == null) return null;

  final inner = map['error'];
  if (inner is Map) {
    final innerMap = _toStringKeyMap(inner);
    final code = innerMap['code'];
    if (code is String && _knownPulseGatewayErrorCodes.contains(code)) {
      return PulseException(code, _staticMessageForCode(code));
    }
  }

  final topCode = map['code'];
  if (topCode is String && _knownPulseGatewayErrorCodes.contains(topCode)) {
    return PulseException(topCode, _staticMessageForCode(topCode));
  }
  return null;
}

String? _extractKnownCode(String? text) {
  if (text == null || text.isEmpty) return null;
  for (final code in _knownPulseGatewayErrorCodes) {
    if (text.contains(code)) {
      return code;
    }
  }
  return null;
}

String _codeFromHttpStatus(int status) {
  if (status == 401) return SyncErrorCode.sessionExpired;
  if (status == 403) return SyncErrorCode.authRequired;
  if (status == 404) return PulseErrorCode.writingNotFound;
  if (status == 409) return PulseErrorCode.staleRevision;
  if (status == 422) return PulseErrorCode.submissionRejected;
  if (status == 429) return PulseErrorCode.rateLimited;
  if (status >= 500) return SyncErrorCode.networkUnavailable;
  return SyncErrorCode.internalError;
}

/// Returns a static, non-identifying message for every known Social Pulse and
/// transport error code so untrusted server text can never leak plaintext,
/// base64 payloads, or tokens into exceptions or logs.
String _staticMessageForCode(String code) => switch (code) {
  PulseErrorCode.weeklyQuotaExceeded => 'Weekly writing quota reached.',
  PulseErrorCode.invalidWeekKey => 'Invalid writing week key.',
  PulseErrorCode.invalidPayload => 'Invalid Social Pulse payload.',
  PulseErrorCode.writingNotFound => 'Writing was not found.',
  PulseErrorCode.staleRevision => 'Writing revision is out of date.',
  PulseErrorCode.rateLimited => 'Rate limit exceeded. Try again later.',
  PulseErrorCode.submissionRejected => 'Submission was rejected.',
  kPulseInvalidTopicErrorCode => 'Topic was not found.',
  SyncErrorCode.deviceKeyNotBound => 'Device identity key is not bound.',
  SyncErrorCode.accountMerged => 'Account has already been merged.',
  SyncErrorCode.networkUnavailable =>
    'Unable to reach the Social Pulse service.',
  SyncErrorCode.sessionExpired => 'Cloud session expired.',
  SyncErrorCode.authRequired => 'Authentication is required.',
  _ => 'Social Pulse request failed.',
};

Map<String, Object?> _toStringKeyMap(Map<Object?, Object?> raw) =>
    <String, Object?>{
      for (final entry in raw.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };

Map<String, Object?> _decodeJsonObject(Object? data, String label) {
  if (data is Map) {
    return _toStringKeyMap(data);
  }
  if (data is String) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) {
        return _toStringKeyMap(decoded);
      }
    } on FormatException {
      // Fall through to typed invalid_payload error below.
    }
  }
  throw PulseException(
    PulseErrorCode.invalidPayload,
    'Unexpected response format for $label.',
  );
}

/// No-network [PulseRemoteGateway] used when `CloudMode.unavailable`.
final class UnavailablePulseRemoteGateway implements PulseRemoteGateway {
  const UnavailablePulseRemoteGateway();

  @override
  Future<PulsePushResponse> pulsePush({
    required String devicePublicKey,
    required List<PulsePushEvent> events,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<PulsePullResponse> pulsePull({
    required String devicePublicKey,
    required int sinceRev,
    int limit = 100,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<PulseCatalogResponse> pulseCatalog({
    required int questionsSinceVersion,
    required int topicsSinceVersion,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<PulseActivitySyncResponse> pulseActivitySync({
    required String devicePublicKey,
    required List<LocalDate> dates,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<PulseClassificationResult> classifyPulseWriting({
    required SignedPayload signedEnvelope,
  }) async {
    throw const CloudUnavailableException();
  }
}

/// Production [PulseRemoteGateway] backed by Supabase RPCs and the
/// `classify-pulse-writing` Edge Function.
final class SupabasePulseRemoteGateway implements PulseRemoteGateway {
  final supabase.SupabaseClient _client;

  const SupabasePulseRemoteGateway(this._client);

  @override
  Future<PulsePushResponse> pulsePush({
    required String devicePublicKey,
    required List<PulsePushEvent> events,
  }) async {
    try {
      final data = await _client.rpc<Object?>(
        'pulse_push',
        params: <String, Object?>{
          'p_device_public_key': devicePublicKey,
          'p_events': <Map<String, Object?>>[
            for (final event in events) event.toJson(),
          ],
        },
      );
      return PulsePushResponse.fromJson(_decodeJsonObject(data, 'pulse_push'));
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<PulsePullResponse> pulsePull({
    required String devicePublicKey,
    required int sinceRev,
    int limit = 100,
  }) async {
    try {
      final data = await _client.rpc<Object?>(
        'pulse_pull',
        params: <String, Object?>{
          'p_device_public_key': devicePublicKey,
          'p_since_rev': sinceRev,
          'p_limit': limit,
        },
      );
      return PulsePullResponse.fromJson(_decodeJsonObject(data, 'pulse_pull'));
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<PulseCatalogResponse> pulseCatalog({
    required int questionsSinceVersion,
    required int topicsSinceVersion,
  }) async {
    try {
      final data = await _client.rpc<Object?>(
        'pulse_catalog',
        params: <String, Object?>{
          'p_questions_since_v': questionsSinceVersion,
          'p_topics_since_v': topicsSinceVersion,
        },
      );
      return PulseCatalogResponse.fromJson(
        _decodeJsonObject(data, 'pulse_catalog'),
      );
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<PulseActivitySyncResponse> pulseActivitySync({
    required String devicePublicKey,
    required List<LocalDate> dates,
  }) async {
    try {
      if (dates.length > PulseActivitySyncRequest.maxDatesPerCall) {
        throw PulseException(
          PulseErrorCode.invalidPayload,
          'pulse_activity_sync accepts at most '
          '${PulseActivitySyncRequest.maxDatesPerCall} dates per call.',
        );
      }
      final data = await _client.rpc<Object?>(
        'pulse_activity_sync',
        params: <String, Object?>{
          'p_device_public_key': devicePublicKey,
          'p_dates': <String>[for (final date in dates) date.toIsoString()],
        },
      );
      return PulseActivitySyncResponse.fromJson(
        _decodeJsonObject(data, 'pulse_activity_sync'),
      );
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }

  @override
  Future<PulseClassificationResult> classifyPulseWriting({
    required SignedPayload signedEnvelope,
  }) async {
    try {
      final response = await _client.functions.invoke(
        'classify-pulse-writing',
        body: <String, Object?>{
          'signed': <String, Object?>{
            'public_key_b64': signedEnvelope.publicKeyB64,
            'signature_b64': signedEnvelope.signatureB64,
            'payload_utf8': signedEnvelope.payloadUtf8,
          },
        },
      );
      return PulseClassificationResult.fromJson(
        _decodeJsonObject(response.data, 'classify-pulse-writing'),
      );
    } catch (error) {
      throw mapSupabasePulseError(error);
    }
  }
}

/// Recorded invocation emitted by [FakePulseRemoteGateway].
final class FakePulseCall {
  final String method;
  final Map<String, Object?> args;

  const FakePulseCall(this.method, this.args);
}

/// Deterministic in-memory [PulseRemoteGateway] test double with controllable
/// responses, error injection, and call recording.
final class FakePulseRemoteGateway implements PulseRemoteGateway {
  final List<FakePulseCall> calls = <FakePulseCall>[];

  Object? nextPushError;
  Object? nextPullError;
  Object? nextCatalogError;
  Object? nextActivitySyncError;
  Object? nextClassifyError;

  /// Simulated server-side activity date log for the default
  /// `pulseActivitySync` behavior. The fake unions incoming dates into this set
  /// and returns the full sorted set, modeling `pulse_activity_sync`.
  final List<LocalDate> activityServerDates = <LocalDate>[];

  FutureOr<PulseActivitySyncResponse> Function(
    String devicePublicKey,
    List<LocalDate> dates,
  )?
  onActivitySync;

  FutureOr<PulsePushResponse> Function(
    String devicePublicKey,
    List<PulsePushEvent> events,
  )?
  onPush;

  FutureOr<PulsePullResponse> Function(
    String devicePublicKey,
    int sinceRev,
    int limit,
  )?
  onPull;

  FutureOr<PulseCatalogResponse> Function(
    int questionsSinceVersion,
    int topicsSinceVersion,
  )?
  onCatalog;

  FutureOr<PulseClassificationResult> Function(SignedPayload signedEnvelope)?
  onClassify;

  @override
  Future<PulsePushResponse> pulsePush({
    required String devicePublicKey,
    required List<PulsePushEvent> events,
  }) async {
    calls.add(
      FakePulseCall('pulsePush', <String, Object?>{
        'p_device_public_key': devicePublicKey,
        'p_events': <Map<String, Object?>>[
          for (final event in events) event.toJson(),
        ],
      }),
    );
    final err = nextPushError;
    if (err != null) {
      nextPushError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onPush;
    if (handler != null) {
      return await handler(devicePublicKey, events);
    }
    return PulsePushResponse(
      results: <PulsePushEventResult>[
        for (var i = 0; i < events.length; i++)
          PulsePushEventResult(
            eventId: events[i].eventId,
            status: 'applied',
            revision: events[i].writing.revision + 1,
          ),
      ],
    );
  }

  @override
  Future<PulsePullResponse> pulsePull({
    required String devicePublicKey,
    required int sinceRev,
    int limit = 100,
  }) async {
    calls.add(
      FakePulseCall('pulsePull', <String, Object?>{
        'p_device_public_key': devicePublicKey,
        'p_since_rev': sinceRev,
        'p_limit': limit,
      }),
    );
    final err = nextPullError;
    if (err != null) {
      nextPullError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onPull;
    if (handler != null) {
      return await handler(devicePublicKey, sinceRev, limit);
    }
    return PulsePullResponse(
      writings: const <PulseWritingWire>[],
      cursorRev: sinceRev,
      hasMore: false,
    );
  }

  @override
  Future<PulseCatalogResponse> pulseCatalog({
    required int questionsSinceVersion,
    required int topicsSinceVersion,
  }) async {
    calls.add(
      FakePulseCall('pulseCatalog', <String, Object?>{
        'p_questions_since_v': questionsSinceVersion,
        'p_topics_since_v': topicsSinceVersion,
      }),
    );
    final err = nextCatalogError;
    if (err != null) {
      nextCatalogError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onCatalog;
    if (handler != null) {
      return await handler(questionsSinceVersion, topicsSinceVersion);
    }
    return PulseCatalogResponse(
      questions: const <PulseQuestion>[],
      topics: const <PulseTopic>[],
      questionsVersion: questionsSinceVersion,
      topicsVersion: topicsSinceVersion,
    );
  }

  @override
  Future<PulseActivitySyncResponse> pulseActivitySync({
    required String devicePublicKey,
    required List<LocalDate> dates,
  }) async {
    calls.add(
      FakePulseCall('pulseActivitySync', <String, Object?>{
        'p_device_public_key': devicePublicKey,
        'p_dates': <String>[for (final date in dates) date.toIsoString()],
      }),
    );
    final err = nextActivitySyncError;
    if (err != null) {
      nextActivitySyncError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onActivitySync;
    if (handler != null) {
      try {
        return await handler(devicePublicKey, dates);
      } catch (error) {
        throw mapSupabasePulseError(error);
      }
    }
    activityServerDates.addAll(dates);
    final unique = activityServerDates.toSet().toList()..sort();
    activityServerDates
      ..clear()
      ..addAll(unique);
    return PulseActivitySyncResponse(
      dates: List<LocalDate>.unmodifiable(unique),
    );
  }

  @override
  Future<PulseClassificationResult> classifyPulseWriting({
    required SignedPayload signedEnvelope,
  }) async {
    calls.add(
      FakePulseCall('classifyPulseWriting', <String, Object?>{
        'signed': <String, Object?>{
          'public_key_b64': signedEnvelope.publicKeyB64,
          'signature_b64': signedEnvelope.signatureB64,
          'payload_utf8': signedEnvelope.payloadUtf8,
        },
      }),
    );
    final err = nextClassifyError;
    if (err != null) {
      nextClassifyError = null;
      throw mapSupabasePulseError(err);
    }
    final handler = onClassify;
    if (handler != null) {
      try {
        return await handler(signedEnvelope);
      } catch (error) {
        throw mapSupabasePulseError(error);
      }
    }
    final decoded = jsonDecode(signedEnvelope.payloadUtf8) as Map;
    return PulseClassificationResult(
      writingId: decoded['writing_id'] as String,
      revision: decoded['revision'] as int,
      topicIds: const <String>['self-growth'],
      confidence: 0.9,
      safetyStatus: PulseSafetyStatus.ok,
      classifiedAt: DateTime.now().toUtc(),
    );
  }
}
