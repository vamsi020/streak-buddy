import '../models/habit_models.dart';
import '../models/local_date.dart';
import 'sync_enums.dart';
import 'sync_errors.dart';

final RegExp _utcIsoPattern = RegExp(
  r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z$',
);

String _requireString(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! String) {
    throw SyncException(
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
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid nullable string field "$key".',
    );
  }
  return value;
}

int _requireInt(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! int) {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Missing or invalid integer field "$key".',
    );
  }
  return value;
}

DateTime _requireUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
  return _parseUtcTimestamp(raw, key);
}

DateTime? _optionalUtcTimestamp(Map<String, Object?> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null) return null;
  return _parseUtcTimestamp(raw, key);
}

DateTime _parseUtcTimestamp(String raw, String key) {
  if (!_utcIsoPattern.hasMatch(raw)) {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  final parsed = DateTime.tryParse(raw);
  if (parsed == null || !parsed.isUtc) {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid UTC ISO-8601 timestamp for "$key".',
    );
  }
  return parsed;
}

LocalDate _requireLocalDate(Map<String, Object?> json, String key) {
  final raw = _requireString(json, key);
  try {
    return LocalDate.parse(raw);
  } on FormatException {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid calendar date for "$key".',
    );
  }
}

LocalDate? _optionalLocalDate(Map<String, Object?> json, String key) {
  final raw = _optionalString(json, key);
  if (raw == null) return null;
  try {
    return LocalDate.parse(raw);
  } on FormatException {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid calendar date for "$key".',
    );
  }
}

/// Parses optional `habit_kind` (absent/null defaults to `standard`).
///
/// Rejects non-string or unknown values with [SyncErrorCode.invalidPayload].
HabitKind _optionalHabitKind(Map<String, Object?> json) {
  final raw = json['habit_kind'];
  if (raw == null) return HabitKind.standard;
  if (raw is! String) {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid string field "habit_kind".',
    );
  }
  try {
    return HabitKind.fromWireValue(raw);
  } on ArgumentError {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Invalid habit_kind value.',
    );
  }
}

Map<String, Object?> _requireMap(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! Map) {
    throw SyncException(
      SyncErrorCode.invalidPayload,
      'Missing or invalid object field "$key".',
    );
  }
  return <String, Object?>{
    for (final entry in value.entries)
      if (entry.key is String) entry.key as String: entry.value,
  };
}

/// Base type for strongly typed snake_case sync wire payload snapshots.
sealed class SyncEntityPayload {
  const SyncEntityPayload();

  /// The [SyncEntityType] corresponding to this payload snapshot.
  SyncEntityType get entityType;

  /// Encodes this snapshot into its exact snake_case wire JSON map.
  Map<String, Object?> toJson();
}

/// Wire snapshot for `habit` matching Slice 1 `Habit.toOutboxPayload()`.
final class HabitWirePayload extends SyncEntityPayload {
  final String id;
  final String title;
  final String? description;
  final String iconKey;
  final String colorKey;
  final String frequencyType;
  final int targetDaysPerWeek;
  final int restDaysPerWeek;
  final int initialShields;
  final int shieldsRemaining;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;
  final DateTime? deletedAt;

  /// Optional wire `habit_kind` (Spec 006); absent decodes to
  /// [HabitKind.standard].
  final HabitKind habitKind;

  const HabitWirePayload({
    required this.id,
    required this.title,
    this.description,
    required this.iconKey,
    required this.colorKey,
    required this.frequencyType,
    required this.targetDaysPerWeek,
    required this.restDaysPerWeek,
    required this.initialShields,
    required this.shieldsRemaining,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
    this.deletedAt,
    this.habitKind = HabitKind.standard,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.habit;

  factory HabitWirePayload.fromJson(Map<String, Object?> json) {
    return HabitWirePayload(
      id: _requireString(json, 'id'),
      title: _requireString(json, 'title'),
      description: _optionalString(json, 'description'),
      iconKey: _requireString(json, 'icon_key'),
      colorKey: _requireString(json, 'color_key'),
      frequencyType: _requireString(json, 'frequency_type'),
      targetDaysPerWeek: _requireInt(json, 'target_days_per_week'),
      restDaysPerWeek: _requireInt(json, 'rest_days_per_week'),
      initialShields: _requireInt(json, 'initial_shields'),
      shieldsRemaining: _requireInt(json, 'shields_remaining'),
      createdAt: _requireUtcTimestamp(json, 'created_at'),
      updatedAt: _requireUtcTimestamp(json, 'updated_at'),
      archivedAt: _optionalUtcTimestamp(json, 'archived_at'),
      deletedAt: _optionalUtcTimestamp(json, 'deleted_at'),
      habitKind: _optionalHabitKind(json),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'description': description,
    'icon_key': iconKey,
    'color_key': colorKey,
    'frequency_type': frequencyType,
    'target_days_per_week': targetDaysPerWeek,
    'rest_days_per_week': restDaysPerWeek,
    'initial_shields': initialShields,
    'shields_remaining': shieldsRemaining,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'archived_at': archivedAt?.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
    'habit_kind': habitKind.wireValue,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitWirePayload &&
          other.id == id &&
          other.title == title &&
          other.description == description &&
          other.iconKey == iconKey &&
          other.colorKey == colorKey &&
          other.frequencyType == frequencyType &&
          other.targetDaysPerWeek == targetDaysPerWeek &&
          other.restDaysPerWeek == restDaysPerWeek &&
          other.initialShields == initialShields &&
          other.shieldsRemaining == shieldsRemaining &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.archivedAt == archivedAt &&
          other.deletedAt == deletedAt &&
          other.habitKind == habitKind);

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    iconKey,
    colorKey,
    frequencyType,
    targetDaysPerWeek,
    restDaysPerWeek,
    initialShields,
    shieldsRemaining,
    createdAt,
    updatedAt,
    archivedAt,
    deletedAt,
    habitKind,
  );
}

/// Wire snapshot for `habit_pause_period` matching Slice 1 outbox payloads plus
/// optional server tombstone `deleted_at`.
final class HabitPausePeriodWirePayload extends SyncEntityPayload {
  final String id;
  final String habitId;
  final LocalDate startDate;
  final LocalDate? endDate;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const HabitPausePeriodWirePayload({
    required this.id,
    required this.habitId,
    required this.startDate,
    this.endDate,
    required this.startedAt,
    this.endedAt,
    required this.createdAt,
    this.deletedAt,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.habitPausePeriod;

  factory HabitPausePeriodWirePayload.fromJson(Map<String, Object?> json) {
    return HabitPausePeriodWirePayload(
      id: _requireString(json, 'id'),
      habitId: _requireString(json, 'habit_id'),
      startDate: _requireLocalDate(json, 'start_date'),
      endDate: _optionalLocalDate(json, 'end_date'),
      startedAt: _requireUtcTimestamp(json, 'started_at'),
      endedAt: _optionalUtcTimestamp(json, 'ended_at'),
      createdAt: _requireUtcTimestamp(json, 'created_at'),
      deletedAt: _optionalUtcTimestamp(json, 'deleted_at'),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'start_date': startDate.toIsoString(),
    'end_date': endDate?.toIsoString(),
    'started_at': startedAt.toUtc().toIso8601String(),
    'ended_at': endedAt?.toUtc().toIso8601String(),
    'created_at': createdAt.toUtc().toIso8601String(),
    if (deletedAt != null) 'deleted_at': deletedAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is HabitPausePeriodWirePayload &&
          other.id == id &&
          other.habitId == habitId &&
          other.startDate == startDate &&
          other.endDate == endDate &&
          other.startedAt == startedAt &&
          other.endedAt == endedAt &&
          other.createdAt == createdAt &&
          other.deletedAt == deletedAt);

  @override
  int get hashCode => Object.hash(
    id,
    habitId,
    startDate,
    endDate,
    startedAt,
    endedAt,
    createdAt,
    deletedAt,
  );
}

/// Wire snapshot for `check_in` matching Slice 1 `CheckIn.toOutboxPayload()`.
final class CheckInWirePayload extends SyncEntityPayload {
  final String id;
  final String habitId;
  final LocalDate localDate;
  final String? note;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? deletedAt;

  const CheckInWirePayload({
    required this.id,
    required this.habitId,
    required this.localDate,
    this.note,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.checkIn;

  factory CheckInWirePayload.fromJson(Map<String, Object?> json) {
    return CheckInWirePayload(
      id: _requireString(json, 'id'),
      habitId: _requireString(json, 'habit_id'),
      localDate: _requireLocalDate(json, 'local_date'),
      note: _optionalString(json, 'note'),
      createdAt: _requireUtcTimestamp(json, 'created_at'),
      updatedAt: _requireUtcTimestamp(json, 'updated_at'),
      deletedAt: _optionalUtcTimestamp(json, 'deleted_at'),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'local_date': localDate.toIsoString(),
    'note': note,
    'created_at': createdAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'deleted_at': deletedAt?.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is CheckInWirePayload &&
          other.id == id &&
          other.habitId == habitId &&
          other.localDate == localDate &&
          other.note == note &&
          other.createdAt == createdAt &&
          other.updatedAt == updatedAt &&
          other.deletedAt == deletedAt);

  @override
  int get hashCode =>
      Object.hash(id, habitId, localDate, note, createdAt, updatedAt, deletedAt);
}

/// Wire snapshot for `shield_usage` matching Slice 1 outbox payloads plus
/// optional server tombstone `deleted_at`.
final class ShieldUsageWirePayload extends SyncEntityPayload {
  final String id;
  final String habitId;
  final LocalDate coveredDate;
  final String reason;
  final DateTime createdAt;
  final DateTime? deletedAt;

  const ShieldUsageWirePayload({
    required this.id,
    required this.habitId,
    required this.coveredDate,
    required this.reason,
    required this.createdAt,
    this.deletedAt,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.shieldUsage;

  factory ShieldUsageWirePayload.fromJson(Map<String, Object?> json) {
    return ShieldUsageWirePayload(
      id: _requireString(json, 'id'),
      habitId: _requireString(json, 'habit_id'),
      coveredDate: _requireLocalDate(json, 'covered_date'),
      reason: _requireString(json, 'reason'),
      createdAt: _requireUtcTimestamp(json, 'created_at'),
      deletedAt: _optionalUtcTimestamp(json, 'deleted_at'),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'habit_id': habitId,
    'covered_date': coveredDate.toIsoString(),
    'reason': reason,
    'created_at': createdAt.toUtc().toIso8601String(),
    if (deletedAt != null) 'deleted_at': deletedAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ShieldUsageWirePayload &&
          other.id == id &&
          other.habitId == habitId &&
          other.coveredDate == coveredDate &&
          other.reason == reason &&
          other.createdAt == createdAt &&
          other.deletedAt == deletedAt);

  @override
  int get hashCode =>
      Object.hash(id, habitId, coveredDate, reason, createdAt, deletedAt);
}

/// Wire snapshot for `badge_unlock` matching Slice 1
/// `BadgeUnlock.toOutboxPayload()`.
final class BadgeUnlockWirePayload extends SyncEntityPayload {
  final String badgeId;
  final String? habitId;
  final DateTime unlockedAt;

  const BadgeUnlockWirePayload({
    required this.badgeId,
    this.habitId,
    required this.unlockedAt,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.badgeUnlock;

  factory BadgeUnlockWirePayload.fromJson(Map<String, Object?> json) {
    return BadgeUnlockWirePayload(
      badgeId: _requireString(json, 'badge_id'),
      habitId: _optionalString(json, 'habit_id'),
      unlockedAt: _requireUtcTimestamp(json, 'unlocked_at'),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'badge_id': badgeId,
    'habit_id': habitId,
    'unlocked_at': unlockedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BadgeUnlockWirePayload &&
          other.badgeId == badgeId &&
          other.habitId == habitId &&
          other.unlockedAt == unlockedAt);

  @override
  int get hashCode => Object.hash(badgeId, habitId, unlockedAt);
}

/// Wire snapshot for `profile` visibility tier updates.
final class ProfileWirePayload extends SyncEntityPayload {
  final VisibilityTier visibilityTier;
  final DateTime updatedAt;

  const ProfileWirePayload({
    required this.visibilityTier,
    required this.updatedAt,
  });

  @override
  SyncEntityType get entityType => SyncEntityType.profile;

  factory ProfileWirePayload.fromJson(Map<String, Object?> json) {
    return ProfileWirePayload(
      visibilityTier: VisibilityTier.parse(
        _requireString(json, 'visibility_tier'),
      ),
      updatedAt: _requireUtcTimestamp(json, 'updated_at'),
    );
  }

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'visibility_tier': visibilityTier.wireValue,
    'updated_at': updatedAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ProfileWirePayload &&
          other.visibilityTier == visibilityTier &&
          other.updatedAt == updatedAt);

  @override
  int get hashCode => Object.hash(visibilityTier, updatedAt);
}

/// Envelope for a single outbox event transmitted to `sync_push`.
final class OutboxWireEvent {
  final String eventId;
  final SyncEntityType entityType;
  final String entityId;
  final SyncOperation operation;
  final SyncEntityPayload payload;
  final DateTime createdAt;

  const OutboxWireEvent({
    required this.eventId,
    required this.entityType,
    required this.entityId,
    required this.operation,
    required this.payload,
    required this.createdAt,
  });

  /// Serializes this event into the exact `sync_push` JSON wire shape.
  Map<String, Object?> toJson() => <String, Object?>{
    'event_id': eventId,
    'entity_type': entityType.wireValue,
    'entity_id': entityId,
    'operation': operation.wireValue,
    'payload': encodeOutboxPayload(payload),
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is OutboxWireEvent &&
          other.eventId == eventId &&
          other.entityType == entityType &&
          other.entityId == entityId &&
          other.operation == operation &&
          other.payload == payload &&
          other.createdAt == createdAt);

  @override
  int get hashCode =>
      Object.hash(eventId, entityType, entityId, operation, payload, createdAt);
}

/// Parses a raw snake_case outbox event map into a typed [OutboxWireEvent].
///
/// Unknown fields on both the outer envelope and nested entity payload are
/// ignored for forward compatibility. Unknown `entity_type` values throw
/// [SyncException] with [SyncErrorCode.unsupportedEntity].
OutboxWireEvent parseOutboxEvent(Map<String, Object?> json) {
  final eventId = _requireString(json, 'event_id');
  final entityType = SyncEntityType.parse(_requireString(json, 'entity_type'));
  final entityId = _requireString(json, 'entity_id');
  final operation = SyncOperation.parse(_requireString(json, 'operation'));
  final payloadMap = _requireMap(json, 'payload');
  final createdAt = _requireUtcTimestamp(json, 'created_at');

  return OutboxWireEvent(
    eventId: eventId,
    entityType: entityType,
    entityId: entityId,
    operation: operation,
    payload: decodeOutboxPayload(entityType, payloadMap),
    createdAt: createdAt,
  );
}

/// Decodes a raw snake_case entity payload map for [entityType], ignoring
/// unknown keys.
SyncEntityPayload decodeOutboxPayload(
  SyncEntityType entityType,
  Map<String, Object?> json,
) {
  return switch (entityType) {
    SyncEntityType.habit => HabitWirePayload.fromJson(json),
    SyncEntityType.habitPausePeriod =>
      HabitPausePeriodWirePayload.fromJson(json),
    SyncEntityType.checkIn => CheckInWirePayload.fromJson(json),
    SyncEntityType.shieldUsage => ShieldUsageWirePayload.fromJson(json),
    SyncEntityType.badgeUnlock => BadgeUnlockWirePayload.fromJson(json),
    SyncEntityType.profile => ProfileWirePayload.fromJson(json),
  };
}

/// Encodes a typed [SyncEntityPayload] into its snake_case wire JSON map.
Map<String, Object?> encodeOutboxPayload(SyncEntityPayload payload) {
  return payload.toJson();
}
