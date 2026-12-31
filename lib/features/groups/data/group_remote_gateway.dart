import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../../domain/groups/group_models.dart';
import '../../../domain/groups/group_wire.dart';
import '../../../domain/sync/sync_contracts.dart';

/// Remote boundary for all authenticated Habit Groups RPCs.
///
/// Mutation results remain decoded JSON objects because G3's frozen contracts
/// are command acknowledgements, while `groups_pull` is the only full model read.
abstract interface class GroupRemoteGateway {
  Future<Map<String, Object?>> createHabitGroup(
    CreateHabitGroupRequest request,
  );
  Future<Map<String, Object?>> joinHabitGroup(JoinHabitGroupRequest request);
  Future<Map<String, Object?>> setHabitGroupLink(
    SetHabitGroupLinkRequest request,
  );
  Future<Map<String, Object?>> leaveHabitGroup(LeaveHabitGroupRequest request);
  Future<Map<String, Object?>> updateHabitGroup(
    UpdateHabitGroupRequest request,
  );
  Future<Map<String, Object?>> createHabitGroupInvite(
    CreateHabitGroupInviteRequest request,
  );
  Future<Map<String, Object?>> revokeHabitGroupInvite(
    RevokeHabitGroupInviteRequest request,
  );
  Future<GroupsPullResponse> groupsPull(GroupsPullRequest request);
}

const Set<String> _knownGroupErrorCodes = <String>{
  ...GroupErrorCode.all,
  SyncErrorCode.authRequired,
  SyncErrorCode.accountMerged,
  SyncErrorCode.deviceKeyNotBound,
  SyncErrorCode.invalidPayload,
  SyncErrorCode.internalError,
  SyncErrorCode.networkUnavailable,
  SyncErrorCode.sessionExpired,
  SyncErrorCode.invalidToken,
};

/// Maps transport and Supabase failures to stable, non-identifying group errors.
GroupException mapSupabaseGroupError(Object error) {
  if (error is GroupException) {
    return GroupException(error.code, _messageForCode(error.code));
  }
  if (error is CloudUnavailableException ||
      error is SocketException ||
      error is http.ClientException ||
      error is TimeoutException ||
      error is HttpException ||
      error is HandshakeException) {
    return GroupException(
      SyncErrorCode.networkUnavailable,
      _messageForCode(SyncErrorCode.networkUnavailable),
    );
  }
  if (error is supabase.PostgrestException) {
    return _mapPostgrestError(error);
  }
  if (error is supabase.AuthException) {
    return GroupException(
      SyncErrorCode.sessionExpired,
      _messageForCode(SyncErrorCode.sessionExpired),
    );
  }
  return GroupException(
    SyncErrorCode.internalError,
    _messageForCode(SyncErrorCode.internalError),
  );
}

GroupException _mapPostgrestError(supabase.PostgrestException error) {
  final direct =
      _extractKnownCode(error.message) ??
      _extractKnownCode(error.details?.toString()) ??
      _extractKnownCode(error.hint);
  if (direct != null) return GroupException(direct, _messageForCode(direct));
  final code = switch (error.code) {
    'PGRST301' || 'PGRST302' => SyncErrorCode.sessionExpired,
    '42501' => SyncErrorCode.authRequired,
    '22P02' || '23514' => SyncErrorCode.invalidPayload,
    _ => SyncErrorCode.internalError,
  };
  return GroupException(code, _messageForCode(code));
}

String? _extractKnownCode(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  for (final code in _knownGroupErrorCodes) {
    if (raw.contains(code)) return code;
  }
  return null;
}

/// Calm UI-safe copy. Untrusted server messages are never returned.
String groupErrorMessage(String code) => _messageForCode(code);

String _messageForCode(String code) => switch (code) {
  GroupErrorCode.inviteNotFound => 'That invite could not be found.',
  GroupErrorCode.inviteExpired => 'That invite has expired or was revoked.',
  GroupErrorCode.groupFull => 'This group has reached its member limit.',
  GroupErrorCode.habitNotLinkable =>
    'Choose an active, synced habit to count for this group.',
  GroupErrorCode.notMember => 'You are no longer a member of this group.',
  GroupErrorCode.notOwner => 'Only the group owner can do that.',
  GroupErrorCode.rateLimited => 'Too many join attempts. Try again shortly.',
  SyncErrorCode.networkUnavailable =>
    'Unable to connect. Your cached groups are still available.',
  SyncErrorCode.sessionExpired ||
  SyncErrorCode.invalidToken ||
  SyncErrorCode.cloudUnavailable => 'Your cloud session needs attention.',
  SyncErrorCode.authRequired => 'Cloud sign-in is required.',
  SyncErrorCode.accountMerged => 'This account has already been merged.',
  SyncErrorCode.deviceKeyNotBound =>
    'This device is not connected to the account.',
  SyncErrorCode.invalidPayload => 'The group request could not be accepted.',
  _ => 'The group request could not be completed. Try again later.',
};

Map<String, Object?> _decodeObject(Object? raw, String label) {
  Object? decoded = raw;
  if (raw is String) {
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      decoded = null;
    }
  }
  if (decoded is Map) {
    return <String, Object?>{
      for (final entry in decoded.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
  }
  throw GroupException(
    SyncErrorCode.invalidPayload,
    _messageForCode(SyncErrorCode.invalidPayload),
  );
}

/// Zero-network implementation selected by providers when cloud mode is absent.
final class UnavailableGroupRemoteGateway implements GroupRemoteGateway {
  const UnavailableGroupRemoteGateway();

  @override
  Future<Map<String, Object?>> createHabitGroup(
    CreateHabitGroupRequest request,
  ) => _unavailable();

  @override
  Future<Map<String, Object?>> joinHabitGroup(JoinHabitGroupRequest request) =>
      _unavailable();

  @override
  Future<Map<String, Object?>> setHabitGroupLink(
    SetHabitGroupLinkRequest request,
  ) => _unavailable();

  @override
  Future<Map<String, Object?>> leaveHabitGroup(
    LeaveHabitGroupRequest request,
  ) => _unavailable();

  @override
  Future<Map<String, Object?>> updateHabitGroup(
    UpdateHabitGroupRequest request,
  ) => _unavailable();

  @override
  Future<Map<String, Object?>> createHabitGroupInvite(
    CreateHabitGroupInviteRequest request,
  ) => _unavailable();

  @override
  Future<Map<String, Object?>> revokeHabitGroupInvite(
    RevokeHabitGroupInviteRequest request,
  ) => _unavailable();

  @override
  Future<GroupsPullResponse> groupsPull(GroupsPullRequest request) =>
      _unavailable();

  Future<T> _unavailable<T>() async => throw const CloudUnavailableException();
}

/// Production gateway backed only by the eight frozen SECURITY DEFINER RPCs.
final class SupabaseGroupRemoteGateway implements GroupRemoteGateway {
  final supabase.SupabaseClient _client;

  const SupabaseGroupRemoteGateway(this._client);

  @override
  Future<Map<String, Object?>> createHabitGroup(
    CreateHabitGroupRequest request,
  ) => _mutate(request);

  @override
  Future<Map<String, Object?>> joinHabitGroup(
    JoinHabitGroupRequest request,
  ) async {
    final result = await _mutate(request);
    if (result['ok'] == false) {
      final code = result['error_code'];
      if (code is String && _knownGroupErrorCodes.contains(code)) {
        throw GroupException(code, _messageForCode(code));
      }
      throw GroupException(
        SyncErrorCode.invalidPayload,
        _messageForCode(SyncErrorCode.invalidPayload),
      );
    }
    return result;
  }

  @override
  Future<Map<String, Object?>> setHabitGroupLink(
    SetHabitGroupLinkRequest request,
  ) => _mutate(request);

  @override
  Future<Map<String, Object?>> leaveHabitGroup(
    LeaveHabitGroupRequest request,
  ) => _mutate(request);

  @override
  Future<Map<String, Object?>> updateHabitGroup(
    UpdateHabitGroupRequest request,
  ) => _mutate(request);

  @override
  Future<Map<String, Object?>> createHabitGroupInvite(
    CreateHabitGroupInviteRequest request,
  ) => _mutate(request);

  @override
  Future<Map<String, Object?>> revokeHabitGroupInvite(
    RevokeHabitGroupInviteRequest request,
  ) => _mutate(request);

  @override
  Future<GroupsPullResponse> groupsPull(GroupsPullRequest request) async {
    try {
      final raw = await _client.rpc<Object?>(
        request.rpcName,
        params: request.toJson(),
      );
      return parseGroupsPullResponse(raw);
    } catch (error) {
      throw mapSupabaseGroupError(error);
    }
  }

  Future<Map<String, Object?>> _mutate(GroupRpcRequest request) async {
    try {
      final raw = await _client.rpc<Object?>(
        request.rpcName,
        params: request.toJson(),
      );
      return _decodeObject(raw, request.rpcName);
    } catch (error) {
      throw mapSupabaseGroupError(error);
    }
  }
}
