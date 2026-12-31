import '../models/local_date.dart';

/// Pure-Dart domain contracts for Habit Groups (spec 005, ADR 015).
///
/// Zero coupling to Pulse writings, classifications, aggregates, or any
/// `sync_outbox` entity type. Group check-ins are derived on the server from a
/// linked personal habit; personal habit title, ID, and notes never enter any
/// group model, table, or wire response.

/// Canonical machine-readable error codes for group RPCs (spec 005).
///
/// Shared authentication/device errors reuse `SyncErrorCode` (`auth_required`,
/// `account_merged`, `device_key_not_bound`, `invalid_payload`, `internal_error`).
abstract final class GroupErrorCode {
  static const String inviteNotFound = 'invite_not_found';
  static const String inviteExpired = 'invite_expired';
  static const String groupFull = 'group_full';
  static const String habitNotLinkable = 'habit_not_linkable';
  static const String notMember = 'not_member';
  static const String notOwner = 'not_owner';
  static const String rateLimited = 'rate_limited';

  /// Complete set of frozen group-specific machine error codes.
  static const Set<String> all = <String>{
    inviteNotFound,
    inviteExpired,
    groupFull,
    habitNotLinkable,
    notMember,
    notOwner,
    rateLimited,
  };
}

/// Frozen group size and invite constants shared by SQL, Dart, and tests.
abstract final class GroupLimits {
  /// Suggested lower bound for the target squad size; groups of 1–2 are
  /// allowed while filling up.
  static const int suggestedMinMembers = 3;

  /// Hard cap on active members (and `habit_groups.max_members`).
  static const int maxMembers = 8;

  /// Invite code length in Crockford Base32 characters.
  static const int inviteCodeLength = 8;

  /// Invite lifetime in days from creation (`expires_at`).
  static const int inviteValidDays = 7;

  /// Starting team shield pool.
  static const int startShields = 1;

  /// Maximum team shield pool.
  static const int maxShields = 3;

  /// Consecutive completed daily periods that earn one shield.
  static const int dailyPeriodsPerShield = 7;

  /// Consecutive completed weekly periods that earn one shield.
  static const int weeklyPeriodsPerShield = 2;

  /// Maximum join attempts allowed per [joinAttemptWindowMinutes] window.
  static const int maxJoinAttemptsPerWindow = 10;

  /// Sliding/fixed join rate-limit window in minutes.
  static const int joinAttemptWindowMinutes = 10;

  /// Crockford Base32 alphabet (excludes ambiguous `I`, `L`, `O`, `U`).
  static const String crockfordBase32 = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
}

/// Shared group cadence (`daily` or `weekly`, Monday–Sunday).
enum GroupFrequency {
  daily('daily'),
  weekly('weekly');

  const GroupFrequency(this.wireValue);

  final String wireValue;

  static GroupFrequency parse(String value) {
    for (final frequency in values) {
      if (frequency.wireValue == value) return frequency;
    }
    throw ArgumentError.value(value, 'value', 'Unknown GroupFrequency');
  }
}

/// Membership role within a group; at most one active owner per group.
enum GroupRole {
  owner('owner'),
  member('member');

  const GroupRole(this.wireValue);

  final String wireValue;

  static GroupRole parse(String value) {
    for (final role in values) {
      if (role.wireValue == value) return role;
    }
    throw ArgumentError.value(value, 'value', 'Unknown GroupRole');
  }
}

/// Mirrors PostgreSQL `btrim(text)` with its default character set: only ASCII
/// space (`U+0020`) is stripped, never `\n`, `\t`, NBSP, or other whitespace.
String _trimAsciiSpaces(String value) {
  var start = 0;
  var end = value.length;
  while (start < end && value.codeUnitAt(start) == 0x20) {
    start++;
  }
  while (end > start && value.codeUnitAt(end - 1) == 0x20) {
    end--;
  }
  return start == 0 && end == value.length
      ? value
      : value.substring(start, end);
}

/// Mirrors PostgreSQL `char_length(text)` (Unicode code points, not UTF-16
/// code units) so multi-byte characters such as emoji count as one character.
int _sqlCharLength(String value) => value.runes.length;

/// Strict Crockford Base32 validation matching the SQL `habit_group_invites.code`
/// CHECK (`^[0-9A-HJKMNP-TV-Z]{8}$`). Lowercase and ambiguous letters are rejected.
bool isValidGroupInviteCode(String code) {
  if (_sqlCharLength(code) != GroupLimits.inviteCodeLength) return false;
  for (final unit in code.codeUnits) {
    if (unit > 127 || !GroupLimits.crockfordBase32.contains(String.fromCharCode(unit))) {
      return false;
    }
  }
  return true;
}

/// Matches SQL `char_length(btrim(name)) BETWEEN 1 AND 48 AND name = btrim(name)`.
///
/// Uses ASCII-space-only trimming and Unicode code-point length for exact
/// parity with PostgreSQL `btrim()` / `char_length()` on the server CHECK.
bool isValidGroupName(String name) {
  if (name != _trimAsciiSpaces(name)) return false;
  final length = _sqlCharLength(name);
  return length >= 1 && length <= 48;
}

/// Matches SQL `char_length(btrim(shared_habit_title)) BETWEEN 1 AND 60 ...`.
bool isValidSharedHabitTitle(String title) {
  if (title != _trimAsciiSpaces(title)) return false;
  final length = _sqlCharLength(title);
  return length >= 1 && length <= 60;
}

/// Matches SQL `habit_groups_weekly_target_check`.
bool isValidGroupWeeklyTarget(GroupFrequency frequency, int weeklyTarget) {
  return switch (frequency) {
    GroupFrequency.daily => weeklyTarget == 7,
    GroupFrequency.weekly => weeklyTarget >= 1 && weeklyTarget <= 6,
  };
}

/// Frozen server-authoritative habit group (cached locally for offline viewing).
final class HabitGroup {
  final String id;
  final String name;
  final String sharedHabitTitle;
  final GroupFrequency frequency;
  final int weeklyTarget;
  final int maxMembers;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;
  final DateTime? deletedAtUtc;

  const HabitGroup({
    required this.id,
    required this.name,
    required this.sharedHabitTitle,
    required this.frequency,
    required this.weeklyTarget,
    this.maxMembers = GroupLimits.maxMembers,
    required this.createdAtUtc,
    required this.updatedAtUtc,
    this.deletedAtUtc,
  });

  bool get isDeleted => deletedAtUtc != null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is HabitGroup &&
            other.id == id &&
            other.name == name &&
            other.sharedHabitTitle == sharedHabitTitle &&
            other.frequency == frequency &&
            other.weeklyTarget == weeklyTarget &&
            other.maxMembers == maxMembers &&
            other.createdAtUtc == createdAtUtc &&
            other.updatedAtUtc == updatedAtUtc &&
            other.deletedAtUtc == deletedAtUtc);
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    sharedHabitTitle,
    frequency,
    weeklyTarget,
    maxMembers,
    createdAtUtc,
    updatedAtUtc,
    deletedAtUtc,
  );

  @override
  String toString() => 'HabitGroup($id: $name, $frequency/$weeklyTarget)';
}

/// One membership interval. Rejoining adds a new row; `leftAtUtc == null`
/// marks the single active row per `(group_id, user_id)`.
///
/// Contains only a server-supplied pseudonymous `displayHandle`, never a
/// personal habit title, ID, or note.
final class GroupMember {
  final String id;
  final String groupId;
  final String userId;
  final String displayHandle;
  final GroupRole role;
  final DateTime joinedAtUtc;
  final LocalDate joinedDate;
  final DateTime? leftAtUtc;
  final LocalDate? leftDate;

  const GroupMember({
    required this.id,
    required this.groupId,
    required this.userId,
    required this.displayHandle,
    required this.role,
    required this.joinedAtUtc,
    required this.joinedDate,
    this.leftAtUtc,
    this.leftDate,
  });

  bool get isActive => leftAtUtc == null && leftDate == null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GroupMember &&
            other.id == id &&
            other.groupId == groupId &&
            other.userId == userId &&
            other.displayHandle == displayHandle &&
            other.role == role &&
            other.joinedAtUtc == joinedAtUtc &&
            other.joinedDate == joinedDate &&
            other.leftAtUtc == leftAtUtc &&
            other.leftDate == leftDate);
  }

  @override
  int get hashCode => Object.hash(
    id,
    groupId,
    userId,
    displayHandle,
    role,
    joinedAtUtc,
    joinedDate,
    leftAtUtc,
    leftDate,
  );

  @override
  String toString() => 'GroupMember($displayHandle: ${role.wireValue}, $joinedDate)';
}

/// Server-derived group check-in date (ADR 015). A non-null [deletedAtUtc] is
/// a tombstone produced when the linked personal check-in is undone.
final class GroupCheckIn {
  final String groupId;
  final String userId;
  final LocalDate localDate;
  final DateTime updatedAtUtc;
  final DateTime? deletedAtUtc;

  const GroupCheckIn({
    required this.groupId,
    required this.userId,
    required this.localDate,
    required this.updatedAtUtc,
    this.deletedAtUtc,
  });

  bool get isActive => deletedAtUtc == null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GroupCheckIn &&
            other.groupId == groupId &&
            other.userId == userId &&
            other.localDate == localDate &&
            other.updatedAtUtc == updatedAtUtc &&
            other.deletedAtUtc == deletedAtUtc);
  }

  @override
  int get hashCode =>
      Object.hash(groupId, userId, localDate, updatedAtUtc, deletedAtUtc);

  @override
  String toString() =>
      'GroupCheckIn($groupId/$userId $localDate, active: $isActive)';
}

/// A caller's own link between a group and one personal habit.
///
/// Only readable by its owner: other members never see [habitId].
final class GroupLink {
  final String groupId;
  final String userId;
  final String habitId;
  final DateTime createdAtUtc;
  final DateTime updatedAtUtc;

  const GroupLink({
    required this.groupId,
    required this.userId,
    required this.habitId,
    required this.createdAtUtc,
    required this.updatedAtUtc,
  });

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GroupLink &&
            other.groupId == groupId &&
            other.userId == userId &&
            other.habitId == habitId &&
            other.createdAtUtc == createdAtUtc &&
            other.updatedAtUtc == updatedAtUtc);
  }

  @override
  int get hashCode =>
      Object.hash(groupId, userId, habitId, createdAtUtc, updatedAtUtc);

  @override
  String toString() => 'GroupLink($groupId/$userId -> $habitId)';
}

/// Revocable 7-day invite code (owner-only reads).
final class GroupInvite {
  final String code;
  final String groupId;
  final String createdBy;
  final DateTime expiresAtUtc;
  final DateTime? revokedAtUtc;
  final DateTime createdAtUtc;

  const GroupInvite({
    required this.code,
    required this.groupId,
    required this.createdBy,
    required this.expiresAtUtc,
    this.revokedAtUtc,
    required this.createdAtUtc,
  });

  bool get isRevoked => revokedAtUtc != null;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is GroupInvite &&
            other.code == code &&
            other.groupId == groupId &&
            other.createdBy == createdBy &&
            other.expiresAtUtc == expiresAtUtc &&
            other.revokedAtUtc == revokedAtUtc &&
            other.createdAtUtc == createdAtUtc);
  }

  @override
  int get hashCode => Object.hash(
    code,
    groupId,
    createdBy,
    expiresAtUtc,
    revokedAtUtc,
    createdAtUtc,
  );

  @override
  String toString() => 'GroupInvite($code -> $groupId, revoked: $isRevoked)';
}

/// Full server snapshot for one group as visible to the calling member.
///
/// [links] holds only the caller's own link and [invites] only the owner's
/// invites; G4/G6 pull fills both from membership-scoped RPC results.
final class GroupSnapshot {
  final HabitGroup group;
  final List<GroupMember> members;
  final List<GroupCheckIn> checkIns;
  final List<GroupLink> links;
  final List<GroupInvite> invites;

  const GroupSnapshot({
    required this.group,
    required this.members,
    required this.checkIns,
    this.links = const [],
    this.invites = const [],
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GroupSnapshot &&
        other.group == group &&
        _listEquals(other.members, members) &&
        _listEquals(other.checkIns, checkIns) &&
        _listEquals(other.links, links) &&
        _listEquals(other.invites, invites);
  }

  @override
  int get hashCode => Object.hash(
    group,
    Object.hashAll(members),
    Object.hashAll(checkIns),
    Object.hashAll(links),
    Object.hashAll(invites),
  );

  @override
  String toString() =>
      'GroupSnapshot(${group.id}, ${members.length} members, '
      '${checkIns.length} check-ins, ${links.length} links, '
      '${invites.length} invites)';
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
