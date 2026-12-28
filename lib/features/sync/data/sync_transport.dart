import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/sync/sync_contracts.dart';

/// Ed25519-signed canonical JSON envelope matching the Edge Function contract.
///
/// [toString] omits [signatureB64] and [payloadUtf8] so diagnostic output never
/// leaks signed payload contents or cryptographic material.
final class SignedPayload {
  final String publicKeyB64;
  final String signatureB64;
  final String payloadUtf8;

  const SignedPayload({
    required this.publicKeyB64,
    required this.signatureB64,
    required this.payloadUtf8,
  });

  Map<String, Object?> toJson() => <String, Object?>{
    'public_key_b64': publicKeyB64,
    'signature_b64': signatureB64,
    'payload_utf8': payloadUtf8,
  };

  factory SignedPayload.fromJson(Map<String, Object?> json) {
    final publicKeyB64 = json['public_key_b64'];
    final signatureB64 = json['signature_b64'];
    final payloadUtf8 = json['payload_utf8'];
    if (publicKeyB64 is! String ||
        signatureB64 is! String ||
        payloadUtf8 is! String) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Signed payload envelope is missing required fields.',
      );
    }
    return SignedPayload(
      publicKeyB64: publicKeyB64,
      signatureB64: signatureB64,
      payloadUtf8: payloadUtf8,
    );
  }

  @override
  String toString() =>
      'SignedPayload(publicKeyB64: [redacted], payloadLength: '
      '${payloadUtf8.length})';
}

/// Per-event outcome returned by `sync_push`.
final class PushEventResult {
  final String eventId;

  /// One of `applied`, `duplicate`, or `rejected`.
  final String status;

  /// Machine-readable [SyncErrorCode] when [status] is `rejected`.
  final String? errorCode;

  /// Canonical server snapshot when present.
  final Map<String, Object?>? canonical;

  const PushEventResult({
    required this.eventId,
    required this.status,
    this.errorCode,
    this.canonical,
  });

  factory PushEventResult.fromJson(Map<String, Object?> json) {
    final eventId = json['event_id'];
    final status = json['status'];
    if (eventId is! String || status is! String) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Push event result is missing required fields.',
      );
    }
    final errorCode = json['error_code'];
    final canonical = json['canonical'];
    return PushEventResult(
      eventId: eventId,
      status: status,
      errorCode: errorCode is String ? errorCode : null,
      canonical: canonical is Map ? _toStringKeyMap(canonical) : null,
    );
  }
}

/// Response returned by `sync_push`.
final class SyncPushResponse {
  final List<PushEventResult> results;
  final int serverRevHighWater;

  const SyncPushResponse({
    required this.results,
    required this.serverRevHighWater,
  });

  factory SyncPushResponse.fromJson(Map<String, Object?> json) {
    final rawResults = json['results'];
    final highWater = json['server_rev_high_water'];
    if (rawResults is! List || highWater is! int) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Invalid sync_push response payload.',
      );
    }
    final results = <PushEventResult>[
      for (final item in rawResults)
        PushEventResult.fromJson(
          item is Map
              ? _toStringKeyMap(item)
              : throw const SyncException(
                  SyncErrorCode.invalidPayload,
                  'Invalid sync_push result entry.',
                ),
        ),
    ];
    return SyncPushResponse(
      results: results,
      serverRevHighWater: highWater,
    );
  }
}

/// Single entity snapshot row returned by `sync_pull`.
final class SyncPullRow {
  final String entityType;
  final int serverRev;
  final Map<String, Object?> payload;

  const SyncPullRow({
    required this.entityType,
    required this.serverRev,
    required this.payload,
  });

  factory SyncPullRow.fromJson(Map<String, Object?> json) {
    final entityType = json['entity_type'];
    final serverRev = json['server_rev'];
    final payload = json['payload'];
    if (entityType is! String || serverRev is! int || payload is! Map) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Invalid sync_pull row payload.',
      );
    }
    return SyncPullRow(
      entityType: entityType,
      serverRev: serverRev,
      payload: _toStringKeyMap(payload),
    );
  }
}

/// Paginated response returned by `sync_pull`.
final class SyncPullResponse {
  final List<SyncPullRow> rows;
  final int nextSinceRev;
  final bool hasMore;
  final Map<String, Object?>? profile;
  final int latestRev;

  const SyncPullResponse({
    required this.rows,
    required this.nextSinceRev,
    required this.hasMore,
    this.profile,
    required this.latestRev,
  });

  factory SyncPullResponse.fromJson(Map<String, Object?> json) {
    final rawRows = json['rows'];
    final nextSinceRev = json['next_since_rev'];
    final hasMore = json['has_more'];
    final latestRev = json['latest_rev'];
    if (rawRows is! List ||
        nextSinceRev is! int ||
        hasMore is! bool ||
        latestRev is! int) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Invalid sync_pull response payload.',
      );
    }
    final rows = <SyncPullRow>[
      for (final item in rawRows)
        SyncPullRow.fromJson(
          item is Map
              ? _toStringKeyMap(item)
              : throw const SyncException(
                  SyncErrorCode.invalidPayload,
                  'Invalid sync_pull row entry.',
                ),
        ),
    ];
    final profile = json['profile'];
    return SyncPullResponse(
      rows: rows,
      nextSinceRev: nextSinceRev,
      hasMore: hasMore,
      profile: profile is Map ? _toStringKeyMap(profile) : null,
      latestRev: latestRev,
    );
  }
}

/// Response returned by `bind-device-identity`.
final class BindDeviceResponse {
  final String userId;
  final Map<String, Object?> device;
  final Map<String, Object?> profile;
  final int serverRev;

  const BindDeviceResponse({
    required this.userId,
    required this.device,
    required this.profile,
    required this.serverRev,
  });

  factory BindDeviceResponse.fromJson(Map<String, Object?> json) {
    final userId = json['user_id'];
    final device = json['device'];
    final profile = json['profile'];
    final serverRev = json['server_rev'];
    if (userId is! String ||
        device is! Map ||
        profile is! Map ||
        serverRev is! int) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Invalid bind-device-identity response payload.',
      );
    }
    return BindDeviceResponse(
      userId: userId,
      device: _toStringKeyMap(device),
      profile: _toStringKeyMap(profile),
      serverRev: serverRev,
    );
  }
}

/// Request envelope sent to `claim-account`.
///
/// [toString] deliberately omits [sourceToken] and [signed] payload contents.
final class ClaimAccountRequest {
  final String idempotencyKey;
  final String? sourceUserId;
  final String? sourceToken;
  final SignedPayload signed;

  const ClaimAccountRequest({
    required this.idempotencyKey,
    this.sourceUserId,
    this.sourceToken,
    required this.signed,
  });

  Map<String, Object?> toJson() => <String, Object?>{
    'idempotency_key': idempotencyKey,
    'source_user_id': sourceUserId,
    'source_token': sourceToken,
    'signed': signed.toJson(),
  };

  @override
  String toString() =>
      'ClaimAccountRequest(idempotencyKey: $idempotencyKey, '
      'hasSourceUser: ${sourceUserId != null})';
}

/// Response returned by `claim-account`.
final class ClaimAccountResponse {
  /// `claimed` or `already_claimed`.
  final String status;
  final String targetUserId;
  final String primaryHandle;
  final Map<String, int> mergedCounts;
  final int serverRev;

  const ClaimAccountResponse({
    required this.status,
    required this.targetUserId,
    required this.primaryHandle,
    required this.mergedCounts,
    required this.serverRev,
  });

  factory ClaimAccountResponse.fromJson(Map<String, Object?> json) {
    final status = json['status'];
    final targetUserId = json['target_user_id'];
    final primaryHandle = json['primary_handle'];
    final rawCounts = json['merged_counts'];
    final serverRev = json['server_rev'];
    if (status is! String ||
        targetUserId is! String ||
        primaryHandle is! String ||
        rawCounts is! Map ||
        serverRev is! int) {
      throw const SyncException(
        SyncErrorCode.invalidPayload,
        'Invalid claim-account response payload.',
      );
    }
    final mergedCounts = <String, int>{};
    for (final entry in rawCounts.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || value is! int) {
        throw const SyncException(
          SyncErrorCode.invalidPayload,
          'Invalid claim-account merged_counts entry.',
        );
      }
      mergedCounts[key] = value;
    }
    return ClaimAccountResponse(
      status: status,
      targetUserId: targetUserId,
      primaryHandle: primaryHandle,
      mergedCounts: mergedCounts,
      serverRev: serverRev,
    );
  }
}

/// Deletion scope accepted by `delete-cloud-account`.
enum DeleteCloudScope {
  cloudCopy('cloud_copy'),
  account('account');

  const DeleteCloudScope(this.wireValue);

  /// Exact snake_case wire string sent to `delete-cloud-account`.
  final String wireValue;
}

/// Transport boundary for Slice 2 Supabase RPCs and Edge Functions.
abstract interface class SyncTransport {
  /// Invokes `sync_push(p_device_public_key, p_events)`.
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  );

  /// Invokes `sync_pull(p_device_public_key, p_since_rev, p_limit)`.
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  });

  /// Invokes Edge Function `bind-device-identity`.
  Future<BindDeviceResponse> bindDevice(SignedPayload signed);

  /// Invokes Edge Function `claim-account`.
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request);

  /// Invokes Edge Function `delete-cloud-account`.
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  });
}

/// Maps Supabase PostgREST, Functions, and transport errors to typed,
/// sanitized [SyncException] values with frozen [SyncErrorCode]s.
SyncException mapSupabaseSyncError(Object error) {
  if (error is SyncException) {
    return SyncException(error.code, sanitizeSyncMessage(error.message));
  }
  if (error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException ||
      error is HttpException ||
      error is HandshakeException) {
    return const SyncException(
      SyncErrorCode.networkUnavailable,
      'Unable to reach the cloud sync service.',
    );
  }
  if (error is supabase.FunctionException) {
    return _mapFunctionException(error);
  }
  if (error is supabase.PostgrestException) {
    return _mapPostgrestException(error);
  }
  if (error is supabase.AuthException) {
    return SyncException(
      SyncErrorCode.sessionExpired,
      sanitizeSyncMessage(error.message),
    );
  }
  return const SyncException(
    SyncErrorCode.internalError,
    'Cloud sync request failed.',
  );
}

SyncException _mapFunctionException(supabase.FunctionException error) {
  final parsed = _parseErrorEnvelope(error.details);
  if (parsed != null) {
    return parsed;
  }
  final code = _codeFromHttpStatus(error.status);
  final rawMessage = error.reasonPhrase ?? 'Cloud function request failed.';
  return SyncException(code, sanitizeSyncMessage(rawMessage));
}

SyncException _mapPostgrestException(supabase.PostgrestException error) {
  final directCode = _extractKnownCode(error.message) ??
      _extractKnownCode(error.details?.toString()) ??
      _extractKnownCode(error.hint);
  if (directCode != null) {
    return SyncException(directCode, sanitizeSyncMessage(error.message));
  }
  final pgCode = error.code;
  final mappedCode = switch (pgCode) {
    'PGRST301' || 'PGRST302' => SyncErrorCode.sessionExpired,
    '42501' => SyncErrorCode.authRequired,
    '22P02' || '23514' => SyncErrorCode.invalidPayload,
    '23505' => SyncErrorCode.idempotencyKeyConflict,
    _ => SyncErrorCode.internalError,
  };
  return SyncException(mappedCode, sanitizeSyncMessage(error.message));
}

SyncException? _parseErrorEnvelope(Object? details) {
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
    final message = innerMap['message'];
    if (code is String && SyncErrorCode.all.contains(code)) {
      return SyncException(
        code,
        sanitizeSyncMessage(message is String ? message : 'Sync error.'),
      );
    }
  }
  final topCode = map['code'];
  if (topCode is String && SyncErrorCode.all.contains(topCode)) {
    final topMessage = map['message'];
    return SyncException(
      topCode,
      sanitizeSyncMessage(topMessage is String ? topMessage : 'Sync error.'),
    );
  }
  return null;
}

String? _extractKnownCode(String? text) {
  if (text == null || text.isEmpty) return null;
  for (final code in SyncErrorCode.all) {
    if (text.contains(code)) {
      return code;
    }
  }
  return null;
}

String _codeFromHttpStatus(int status) {
  if (status == 401) return SyncErrorCode.invalidToken;
  if (status == 403) return SyncErrorCode.authRequired;
  if (status == 400 || status == 422) return SyncErrorCode.invalidPayload;
  if (status == 409) return SyncErrorCode.idempotencyKeyConflict;
  if (status == 429 || status >= 500) return SyncErrorCode.networkUnavailable;
  return SyncErrorCode.internalError;
}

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
  throw SyncException(
    SyncErrorCode.invalidPayload,
    'Unexpected response format for $label.',
  );
}

/// No-network [SyncTransport] used when `CloudMode.unavailable`.
final class UnavailableSyncTransport implements SyncTransport {
  const UnavailableSyncTransport();

  @override
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  ) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  }) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) async {
    throw const CloudUnavailableException();
  }

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {
    throw const CloudUnavailableException();
  }
}

/// Production [SyncTransport] calling Supabase PostgREST RPCs and Edge
/// Functions exclusively (never direct writes to base sync tables).
final class SupabaseSyncTransport implements SyncTransport {
  final supabase.SupabaseClient _client;

  const SupabaseSyncTransport(this._client);

  @override
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  ) async {
    try {
      final data = await _client.rpc<Object?>(
        'sync_push',
        params: <String, Object?>{
          'p_device_public_key': devicePublicKey,
          'p_events': <Map<String, Object?>>[
            for (final event in events) event.toJson(),
          ],
        },
      );
      return SyncPushResponse.fromJson(_decodeJsonObject(data, 'sync_push'));
    } catch (error) {
      throw mapSupabaseSyncError(error);
    }
  }

  @override
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  }) async {
    try {
      final data = await _client.rpc<Object?>(
        'sync_pull',
        params: <String, Object?>{
          'p_device_public_key': devicePublicKey,
          'p_since_rev': sinceRev,
          'p_limit': limit,
        },
      );
      return SyncPullResponse.fromJson(_decodeJsonObject(data, 'sync_pull'));
    } catch (error) {
      throw mapSupabaseSyncError(error);
    }
  }

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) async {
    try {
      final response = await _client.functions.invoke(
        'bind-device-identity',
        body: <String, Object?>{'signed': signed.toJson()},
      );
      return BindDeviceResponse.fromJson(
        _decodeJsonObject(response.data, 'bind-device-identity'),
      );
    } catch (error) {
      throw mapSupabaseSyncError(error);
    }
  }

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) async {
    try {
      final response = await _client.functions.invoke(
        'claim-account',
        body: request.toJson(),
      );
      return ClaimAccountResponse.fromJson(
        _decodeJsonObject(response.data, 'claim-account'),
      );
    } catch (error) {
      throw mapSupabaseSyncError(error);
    }
  }

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {
    try {
      await _client.functions.invoke(
        'delete-cloud-account',
        body: <String, Object?>{
          'scope': scope.wireValue,
          'confirm': confirm,
        },
      );
    } catch (error) {
      throw mapSupabaseSyncError(error);
    }
  }
}

/// Recorded invocation entry emitted by [FakeSyncTransport].
final class FakeSyncCall {
  final String method;
  final Map<String, Object?> args;

  const FakeSyncCall(this.method, this.args);
}

/// Deterministic in-memory [SyncTransport] test double with controllable
/// responses, error injection, and call recording.
final class FakeSyncTransport implements SyncTransport {
  final List<FakeSyncCall> calls = <FakeSyncCall>[];

  Object? nextPushError;
  Object? nextPullError;
  Object? nextBindError;
  Object? nextClaimError;
  Object? nextDeleteError;

  SyncPushResponse Function(String deviceKey, List<OutboxWireEvent> events)?
  onPush;
  SyncPullResponse Function(String deviceKey, int sinceRev, int limit)? onPull;
  BindDeviceResponse Function(SignedPayload signed)? onBind;
  ClaimAccountResponse Function(ClaimAccountRequest request)? onClaim;
  void Function(DeleteCloudScope scope, bool confirm)? onDelete;

  @override
  Future<SyncPushResponse> pushBatch(
    String devicePublicKey,
    List<OutboxWireEvent> events,
  ) async {
    calls.add(
      FakeSyncCall('pushBatch', <String, Object?>{
        'p_device_public_key': devicePublicKey,
        'p_events': <Map<String, Object?>>[
          for (final event in events) event.toJson(),
        ],
      }),
    );
    final err = nextPushError;
    if (err != null) {
      nextPushError = null;
      throw mapSupabaseSyncError(err);
    }
    final handler = onPush;
    if (handler != null) {
      return handler(devicePublicKey, events);
    }
    return SyncPushResponse(
      results: <PushEventResult>[
        for (final event in events)
          PushEventResult(
            eventId: event.eventId,
            status: 'applied',
            canonical: encodeOutboxPayload(event.payload),
          ),
      ],
      serverRevHighWater: events.length,
    );
  }

  @override
  Future<SyncPullResponse> pullChanges(
    String devicePublicKey, {
    required int sinceRev,
    int limit = 500,
  }) async {
    calls.add(
      FakeSyncCall('pullChanges', <String, Object?>{
        'p_device_public_key': devicePublicKey,
        'p_since_rev': sinceRev,
        'p_limit': limit,
      }),
    );
    final err = nextPullError;
    if (err != null) {
      nextPullError = null;
      throw mapSupabaseSyncError(err);
    }
    final handler = onPull;
    if (handler != null) {
      return handler(devicePublicKey, sinceRev, limit);
    }
    return SyncPullResponse(
      rows: const <SyncPullRow>[],
      nextSinceRev: sinceRev,
      hasMore: false,
      latestRev: sinceRev,
    );
  }

  @override
  Future<BindDeviceResponse> bindDevice(SignedPayload signed) async {
    calls.add(
      FakeSyncCall('bindDevice', <String, Object?>{
        'signed': signed.toJson(),
      }),
    );
    final err = nextBindError;
    if (err != null) {
      nextBindError = null;
      throw mapSupabaseSyncError(err);
    }
    final handler = onBind;
    if (handler != null) {
      return handler(signed);
    }
    return const BindDeviceResponse(
      userId: 'fake-user-id',
      device: <String, Object?>{'is_primary': true},
      profile: <String, Object?>{'visibility_tier': 'anonymous'},
      serverRev: 1,
    );
  }

  @override
  Future<ClaimAccountResponse> claimAccount(ClaimAccountRequest request) async {
    calls.add(FakeSyncCall('claimAccount', request.toJson()));
    final err = nextClaimError;
    if (err != null) {
      nextClaimError = null;
      throw mapSupabaseSyncError(err);
    }
    final handler = onClaim;
    if (handler != null) {
      return handler(request);
    }
    return const ClaimAccountResponse(
      status: 'claimed',
      targetUserId: 'fake-target-user',
      primaryHandle: 'Swift-Falcon-0001',
      mergedCounts: <String, int>{
        'habits': 0,
        'habit_pause_periods': 0,
        'check_ins': 0,
        'shield_usages': 0,
        'badge_unlocks': 0,
      },
      serverRev: 1,
    );
  }

  @override
  Future<void> deleteCloudAccount({
    required DeleteCloudScope scope,
    required bool confirm,
  }) async {
    calls.add(
      FakeSyncCall('deleteCloudAccount', <String, Object?>{
        'scope': scope.wireValue,
        'confirm': confirm,
      }),
    );
    final err = nextDeleteError;
    if (err != null) {
      nextDeleteError = null;
      throw mapSupabaseSyncError(err);
    }
    if (!confirm) {
      throw const SyncException(
        SyncErrorCode.confirmationRequired,
        'Explicit confirmation is required.',
      );
    }
    onDelete?.call(scope, confirm);
  }
}
