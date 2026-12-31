import 'dart:convert';

import '../models/local_date.dart';
import '../sync/sync_errors.dart';
import 'group_models.dart';

final RegExp _utcIsoPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$',
);

/// Frozen RPC names and parameter names for spec 005 (G3 implements bodies).
///
/// Every RPC is `authenticated`, `SECURITY DEFINER`, `SET search_path = ''`,
/// validates the device key via `public._sync_require_auth_context(key)`, and
/// reads `display_handle` from the server profile (never from caller input).
abstract final class GroupRpcName {
  static const String createHabitGroup = 'create_habit_group';
  static const String joinHabitGroup = 'join_habit_group';
  static const String setHabitGroupLink = 'set_habit_group_link';
  static const String leaveHabitGroup = 'leave_habit_group';
  static const String updateHabitGroup = 'update_habit_group';
  static const String createHabitGroupInvite = 'create_habit_group_invite';
  static const String revokeHabitGroupInvite = 'revoke_habit_group_invite';
  static const String groupsPull = 'groups_pull';

  static const Set<String> all = <String>{
    createHabitGroup,
    joinHabitGroup,
    setHabitGroupLink,
    leaveHabitGroup,
    updateHabitGroup,
    createHabitGroupInvite,
    revokeHabitGroupInvite,
    groupsPull,
  };
}

/// Typed exception for group validation and RPC errors.
///
/// [toString] sanitizes tokens, emails, and long blobs like `SyncException`.
class GroupException implements Exception {
  final String code;
  final String message;

  const GroupException(this.code, this.message);

  @override
  String toString() => 'GroupException($code: ${sanitizeSyncMessage(message)})';
}

String _requireString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Missing or invalid string field "$key".',
    );
  }
  return value;
}

String? _optionalString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is! String) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid nullable string field "$key".',
    );
  }
  return value;
}

int _requireInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Missing or invalid integer field "$key".',
    );
  }
  return value;
}

DateTime _requireUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
  if (!_utcIsoPattern.hasMatch(raw)) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null || !parsed.isUtc) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  return parsed;
}

DateTime? _optionalUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null) return null;
  final parsed = DateTime.tryParse(raw);
  if (!_utcIsoPattern.hasMatch(raw) || parsed == null || !parsed.isUtc) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid nullable UTC ISO-8601 timestamp for "$key".',
    );
  }
  return parsed;
}

LocalDate _requireLocalDate(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
  try {
    return LocalDate.parse(raw);
  } on FormatException {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid YYYY-MM-DD local date for "$key".',
    );
  }
}

LocalDate? _optionalLocalDate(Map<String, Object?> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null) return null;
  try {
    return LocalDate.parse(raw);
  } on FormatException {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Invalid nullable YYYY-MM-DD local date for "$key".',
    );
  }
}

Map<String, Object?> _asObject(Object? raw, String label) {
  if (raw is! Map) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Expected object for "$label".',
    );
  }
  return <String, Object?>{
    for (final entry in raw.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

List<Object?> _asList(Object? raw, String label) {
  if (raw is! List) {
    throw GroupException(
      SyncErrorCode.invalidPayload,
      'Expected array for "$label".',
    );
  }
  return raw;
}

String _formatUtc(DateTime value) => value.toUtc().toIso8601String();

String? _formatNullableUtc(DateTime? value) =>
    value == null ? null : _formatUtc(value);

/// Strict JSON codecs for the `groups_pull` snapshot payload.
extension GroupSnapshotJson on GroupSnapshot {
  Map<String, Object?> toJson() => <String, Object?>{
    'group': group.toJson(),
    'members': members.map((m) => m.toJson()).toList(),
    'check_ins': checkIns.map((c) => c.toJson()).toList(),
    'links': links.map((l) => l.toJson()).toList(),
    'invites': invites.map((i) => i.toJson()).toList(),
  };

  static GroupSnapshot fromJson(Object? raw) {
    final json = _asObject(raw, 'group_snapshot');
    return GroupSnapshot(
      group: HabitGroupJson.fromJson(json['group']),
      members: _asList(json['members'], 'members')
          .map((e) => GroupMemberJson.fromJson(e))
          .toList(),
      checkIns: _asList(json['check_ins'], 'check_ins')
          .map((e) => GroupCheckInJson.fromJson(e))
          .toList(),
      links: _asList(json['links'], 'links')
          .map((e) => GroupLinkJson.fromJson(e))
          .toList(),
      invites: _asList(json['invites'], 'invites')
          .map((e) => GroupInviteJson.fromJson(e))
          .toList(),
    );
  }
}

extension HabitGroupJson on HabitGroup {
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'shared_habit_title': sharedHabitTitle,
    'frequency': frequency.wireValue,
    'weekly_target': weeklyTarget,
    'max_members': maxMembers,
    'created_at': _formatUtc(createdAtUtc),
    'updated_at': _formatUtc(updatedAtUtc),
    'deleted_at': _formatNullableUtc(deletedAtUtc),
  };

  static HabitGroup fromJson(Object? raw) {
    final json = _asObject(raw, 'habit_group');
    final frequency = GroupFrequency.parse(_requireString(json, 'frequency'));
    final weeklyTarget = _requireInt(json, 'weekly_target');
    final maxMembers = _requireInt(json, 'max_members');
    if (!isValidGroupName(_requireString(json, 'name')) ||
        !isValidSharedHabitTitle(_requireString(json, 'shared_habit_title')) ||
        !isValidGroupWeeklyTarget(frequency, weeklyTarget) ||
        maxMembers != GroupLimits.maxMembers) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid habit group field bounds.',
      );
    }
    return HabitGroup(
      id: _requireString(json, 'id'),
      name: _requireString(json, 'name'),
      sharedHabitTitle: _requireString(json, 'shared_habit_title'),
      frequency: frequency,
      weeklyTarget: weeklyTarget,
      maxMembers: maxMembers,
      createdAtUtc: _requireUtcTimestamp(json, 'created_at'),
      updatedAtUtc: _requireUtcTimestamp(json, 'updated_at'),
      deletedAtUtc: _optionalUtcTimestamp(json, 'deleted_at'),
    );
  }
}

extension GroupMemberJson on GroupMember {
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'group_id': groupId,
    'user_id': userId,
    'display_handle': displayHandle,
    'role': role.wireValue,
    'joined_at': _formatUtc(joinedAtUtc),
    'joined_date': joinedDate.toIsoString(),
    'left_at': _formatNullableUtc(leftAtUtc),
    'left_date': leftDate?.toIsoString(),
  };

  static GroupMember fromJson(Object? raw) {
    final json = _asObject(raw, 'habit_group_member');
    final leftAt = _optionalUtcTimestamp(json, 'left_at');
    final leftDate = _optionalLocalDate(json, 'left_date');
    if ((leftAt == null) != (leftDate == null)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'left_at and left_date must be paired.',
      );
    }
    return GroupMember(
      id: _requireString(json, 'id'),
      groupId: _requireString(json, 'group_id'),
      userId: _requireString(json, 'user_id'),
      displayHandle: _requireString(json, 'display_handle'),
      role: GroupRole.parse(_requireString(json, 'role')),
      joinedAtUtc: _requireUtcTimestamp(json, 'joined_at'),
      joinedDate: _requireLocalDate(json, 'joined_date'),
      leftAtUtc: leftAt,
      leftDate: leftDate,
    );
  }
}

extension GroupCheckInJson on GroupCheckIn {
  Map<String, Object?> toJson() => <String, Object?>{
    'group_id': groupId,
    'user_id': userId,
    'local_date': localDate.toIsoString(),
    'updated_at': _formatUtc(updatedAtUtc),
    'deleted_at': _formatNullableUtc(deletedAtUtc),
  };

  static GroupCheckIn fromJson(Object? raw) {
    final json = _asObject(raw, 'habit_group_checkin');
    return GroupCheckIn(
      groupId: _requireString(json, 'group_id'),
      userId: _requireString(json, 'user_id'),
      localDate: _requireLocalDate(json, 'local_date'),
      updatedAtUtc: _requireUtcTimestamp(json, 'updated_at'),
      deletedAtUtc: _optionalUtcTimestamp(json, 'deleted_at'),
    );
  }
}

extension GroupLinkJson on GroupLink {
  Map<String, Object?> toJson() => <String, Object?>{
    'group_id': groupId,
    'user_id': userId,
    'habit_id': habitId,
    'created_at': _formatUtc(createdAtUtc),
    'updated_at': _formatUtc(updatedAtUtc),
  };

  static GroupLink fromJson(Object? raw) {
    final json = _asObject(raw, 'habit_group_link');
    return GroupLink(
      groupId: _requireString(json, 'group_id'),
      userId: _requireString(json, 'user_id'),
      habitId: _requireString(json, 'habit_id'),
      createdAtUtc: _requireUtcTimestamp(json, 'created_at'),
      updatedAtUtc: _requireUtcTimestamp(json, 'updated_at'),
    );
  }
}

extension GroupInviteJson on GroupInvite {
  Map<String, Object?> toJson() => <String, Object?>{
    'code': code,
    'group_id': groupId,
    'created_by': createdBy,
    'expires_at': _formatUtc(expiresAtUtc),
    'revoked_at': _formatNullableUtc(revokedAtUtc),
    'created_at': _formatUtc(createdAtUtc),
  };

  static GroupInvite fromJson(Object? raw) {
    final json = _asObject(raw, 'habit_group_invite');
    final code = _requireString(json, 'code');
    if (!isValidGroupInviteCode(code)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid Crockford Base32 invite code.',
      );
    }
    return GroupInvite(
      code: code,
      groupId: _requireString(json, 'group_id'),
      createdBy: _requireString(json, 'created_by'),
      expiresAtUtc: _requireUtcTimestamp(json, 'expires_at'),
      revokedAtUtc: _optionalUtcTimestamp(json, 'revoked_at'),
      createdAtUtc: _requireUtcTimestamp(json, 'created_at'),
    );
  }
}

/// Parsed `groups_pull(key)` response: `{"groups": [GroupSnapshot, ...]}`.
final class GroupsPullResponse {
  final List<GroupSnapshot> groups;

  const GroupsPullResponse(this.groups);

  Map<String, Object?> toJson() => <String, Object?>{
    'groups': groups.map((g) => g.toJson()).toList(),
  };

  static GroupsPullResponse fromJson(Object? raw) {
    final json = _asObject(raw, 'groups_pull_response');
    return GroupsPullResponse(
      _asList(json['groups'], 'groups')
          .map((e) => GroupSnapshotJson.fromJson(e))
          .toList(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! GroupsPullResponse || other.groups.length != groups.length) {
      return false;
    }
    for (var i = 0; i < groups.length; i++) {
      if (other.groups[i] != groups[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll(groups);
}

/// Base type for frozen group RPC request payloads.
///
/// `key` is the caller's active Ed25519 device public key (base64url), checked
/// by `_sync_require_auth_context` in G3 RPCs.
abstract class GroupRpcRequest {
  const GroupRpcRequest();

  String get rpcName;

  Map<String, Object?> toJson();
}

final class CreateHabitGroupRequest extends GroupRpcRequest {
  final String key;
  final String name;
  final String title;
  final GroupFrequency frequency;
  final int target;
  final String habitId;
  final LocalDate localDate;

  CreateHabitGroupRequest({
    required this.key,
    required this.name,
    required this.title,
    required this.frequency,
    required this.target,
    required this.habitId,
    required this.localDate,
  }) {
    if (!isValidGroupName(name)) {
      throw const GroupException(SyncErrorCode.invalidPayload, 'Invalid group name.');
    }
    if (!isValidSharedHabitTitle(title)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid shared habit title.',
      );
    }
    if (!isValidGroupWeeklyTarget(frequency, target)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid weekly target for group frequency.',
      );
    }
  }

  @override
  String get rpcName => GroupRpcName.createHabitGroup;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'name': name,
    'title': title,
    'frequency': frequency.wireValue,
    'target': target,
    'habit_id': habitId,
    'local_date': localDate.toIsoString(),
  };
}

final class JoinHabitGroupRequest extends GroupRpcRequest {
  final String key;
  final String code;
  final String habitId;
  final LocalDate localDate;

  JoinHabitGroupRequest({
    required this.key,
    required this.code,
    required this.habitId,
    required this.localDate,
  }) {
    if (!isValidGroupInviteCode(code)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid invite code.',
      );
    }
  }

  @override
  String get rpcName => GroupRpcName.joinHabitGroup;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'code': code,
    'habit_id': habitId,
    'local_date': localDate.toIsoString(),
  };
}

final class SetHabitGroupLinkRequest extends GroupRpcRequest {
  final String key;
  final String groupId;
  final String habitId;

  const SetHabitGroupLinkRequest({
    required this.key,
    required this.groupId,
    required this.habitId,
  });

  @override
  String get rpcName => GroupRpcName.setHabitGroupLink;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'group_id': groupId,
    'habit_id': habitId,
  };
}

final class LeaveHabitGroupRequest extends GroupRpcRequest {
  final String key;
  final String groupId;
  final LocalDate localDate;

  const LeaveHabitGroupRequest({
    required this.key,
    required this.groupId,
    required this.localDate,
  });

  @override
  String get rpcName => GroupRpcName.leaveHabitGroup;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'group_id': groupId,
    'local_date': localDate.toIsoString(),
  };
}

final class UpdateHabitGroupRequest extends GroupRpcRequest {
  final String key;
  final String groupId;
  final String name;
  final String title;

  UpdateHabitGroupRequest({
    required this.key,
    required this.groupId,
    required this.name,
    required this.title,
  }) {
    if (!isValidGroupName(name) || !isValidSharedHabitTitle(title)) {
      throw const GroupException(
        SyncErrorCode.invalidPayload,
        'Invalid group name or shared habit title.',
      );
    }
  }

  @override
  String get rpcName => GroupRpcName.updateHabitGroup;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'group_id': groupId,
    'name': name,
    'title': title,
  };
}

final class CreateHabitGroupInviteRequest extends GroupRpcRequest {
  final String key;
  final String groupId;

  const CreateHabitGroupInviteRequest({required this.key, required this.groupId});

  @override
  String get rpcName => GroupRpcName.createHabitGroupInvite;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'group_id': groupId,
  };
}

final class RevokeHabitGroupInviteRequest extends GroupRpcRequest {
  final String key;
  final String code;

  const RevokeHabitGroupInviteRequest({required this.key, required this.code});

  @override
  String get rpcName => GroupRpcName.revokeHabitGroupInvite;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'key': key,
    'code': code,
  };
}

final class GroupsPullRequest extends GroupRpcRequest {
  final String key;

  const GroupsPullRequest({required this.key});

  @override
  String get rpcName => GroupRpcName.groupsPull;

  @override
  Map<String, Object?> toJson() => <String, Object?>{'key': key};
}

/// Decodes a `groups_pull` result from either a Supabase JSON string or a
/// decoded JSON object.
GroupsPullResponse parseGroupsPullResponse(Object? raw) {
  final decoded = raw is String ? jsonDecode(raw) : raw;
  return GroupsPullResponse.fromJson(decoded);
}
