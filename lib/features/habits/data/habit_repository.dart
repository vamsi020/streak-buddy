import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/habit_validation.dart';
import '../../../domain/models/local_date.dart';
import '../../../domain/streak_engine/streak_engine.dart';

/// Persisted habit entity returned by [HabitRepository].
final class Habit {
  /// Client-generated UUID v4 primary key.
  final String id;

  /// Trimmed habit title (`1..60` characters).
  final String title;

  /// Optional trimmed habit description (`1..200` characters, or `null`).
  final String? description;

  /// Allowlisted icon key from [kAllowedHabitIconKeys].
  final String iconKey;

  /// Allowlisted semantic color key from [kAllowedHabitColorKeys].
  final String colorKey;

  /// Semantic kind (`standard` or `reflection`), fixed at creation and
  /// immutable afterwards (Spec 006).
  final HabitKind habitKind;

  /// Cadence type (`daily` or `weekly`).
  final FrequencyType frequencyType;

  /// Target distinct check-in days per ISO week (`7` for `daily`, `1..6` for
  /// `weekly`).
  final int targetDaysPerWeek;

  /// Derived rest-day allowance per week (`7 - targetDaysPerWeek`).
  final int restDaysPerWeek;

  /// Starting shield balance granted at habit creation (`0..3`).
  final int initialShields;

  /// Cached latest shield balance derived by [StreakEngine] (`0..3`).
  final int shieldsRemaining;

  /// UTC creation timestamp.
  final DateTime createdAt;

  /// UTC last-modification timestamp.
  final DateTime updatedAt;

  /// UTC archival timestamp; non-null hides the habit from the Today Dashboard.
  final DateTime? archivedAt;

  /// UTC soft-delete tombstone timestamp.
  final DateTime? deletedAt;

  const Habit({
    required this.id,
    required this.title,
    required this.description,
    required this.iconKey,
    required this.colorKey,
    required this.habitKind,
    required this.frequencyType,
    required this.targetDaysPerWeek,
    required this.restDaysPerWeek,
    required this.initialShields,
    required this.shieldsRemaining,
    required this.createdAt,
    required this.updatedAt,
    required this.archivedAt,
    required this.deletedAt,
  });

  /// Constructs a [Habit] from a Drift [HabitRow].
  factory Habit.fromRow(HabitRow row) {
    return Habit(
      id: row.id,
      title: row.title,
      description: row.description,
      iconKey: row.iconKey,
      colorKey: row.colorKey,
      // Local-row parse: unknown legacy/corrupt values fall back to standard.
      habitKind: HabitKind.parseOrDefault(row.habitKind),
      frequencyType: FrequencyType.fromWireValue(row.frequencyType),
      targetDaysPerWeek: row.targetDaysPerWeek,
      restDaysPerWeek: row.restDaysPerWeek,
      initialShields: row.initialShields,
      shieldsRemaining: row.shieldsRemaining,
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      archivedAt: row.archivedAt == null
          ? null
          : DateTime.parse(row.archivedAt!).toUtc(),
      deletedAt: row.deletedAt == null
          ? null
          : DateTime.parse(row.deletedAt!).toUtc(),
    );
  }

  /// Whether this habit is archived (hidden from Today Dashboard).
  bool get isArchived => archivedAt != null;

  /// Whether this habit has been soft-deleted.
  bool get isDeleted => deletedAt != null;

  /// Whether this habit is active (`!isArchived && !isDeleted`).
  bool get isActive => archivedAt == null && deletedAt == null;

  /// Converts this habit into the minimal [HabitConfig] required by
  /// [StreakEngine.evaluate].
  HabitConfig toHabitConfig() {
    return HabitConfig(
      id: id,
      frequencyType: frequencyType,
      targetDaysPerWeek: targetDaysPerWeek,
      initialShields: initialShields,
      habitKind: habitKind,
    );
  }

  /// Serializes this habit into the snake_case JSON snapshot stored in
  /// `sync_outbox.payload_json`.
  ///
  /// `habit_kind` is always emitted so the server can persist it on insert;
  /// servers ignore it on update because kind is immutable after creation.
  Map<String, Object?> toOutboxPayload() {
    return <String, Object?>{
      'id': id,
      'title': title,
      'description': description,
      'icon_key': iconKey,
      'color_key': colorKey,
      'habit_kind': habitKind.wireValue,
      'frequency_type': frequencyType.wireValue,
      'target_days_per_week': targetDaysPerWeek,
      'rest_days_per_week': restDaysPerWeek,
      'initial_shields': initialShields,
      'shields_remaining': shieldsRemaining,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'archived_at': archivedAt?.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is Habit &&
            other.id == id &&
            other.title == title &&
            other.description == description &&
            other.iconKey == iconKey &&
            other.colorKey == colorKey &&
            other.habitKind == habitKind &&
            other.frequencyType == frequencyType &&
            other.targetDaysPerWeek == targetDaysPerWeek &&
            other.restDaysPerWeek == restDaysPerWeek &&
            other.initialShields == initialShields &&
            other.shieldsRemaining == shieldsRemaining &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.archivedAt == archivedAt &&
            other.deletedAt == deletedAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    description,
    iconKey,
    colorKey,
    habitKind,
    frequencyType,
    targetDaysPerWeek,
    restDaysPerWeek,
    initialShields,
    shieldsRemaining,
    createdAt,
    updatedAt,
    archivedAt,
    deletedAt,
  );

  @override
  String toString() =>
      'Habit(id: $id, title: $title, habitKind: ${habitKind.wireValue}, '
      'frequencyType: ${frequencyType.wireValue}, '
      'targetDaysPerWeek: $targetDaysPerWeek, restDaysPerWeek: $restDaysPerWeek, '
      'shieldsRemaining: $shieldsRemaining, isArchived: $isArchived, '
      'isDeleted: $isDeleted)';
}

/// Input payload for creating a new habit via [HabitRepository.createHabit].
final class CreateHabitInput {
  final String title;
  final String? description;
  final String iconKey;
  final String colorKey;

  /// Semantic kind chosen at creation; immutable afterwards (Spec 006).
  /// Defaults to [HabitKind.standard] so existing callers are unchanged.
  final HabitKind habitKind;
  final FrequencyType frequencyType;
  final int targetDaysPerWeek;
  final int initialShields;

  const CreateHabitInput({
    required this.title,
    this.description,
    required this.iconKey,
    required this.colorKey,
    this.habitKind = HabitKind.standard,
    required this.frequencyType,
    required this.targetDaysPerWeek,
    this.initialShields = kDefaultInitialShields,
  });
}

/// Input payload for updating an existing habit via [HabitRepository.updateHabit].
///
/// Deliberately omits `habitKind`: kind is immutable after creation and an
/// update always preserves the persisted value.
final class UpdateHabitInput {
  final String title;
  final String? description;
  final String iconKey;
  final String colorKey;
  final FrequencyType frequencyType;
  final int targetDaysPerWeek;

  const UpdateHabitInput({
    required this.title,
    this.description,
    required this.iconKey,
    required this.colorKey,
    required this.frequencyType,
    required this.targetDaysPerWeek,
  });
}

/// Offline-first repository for habit CRUD, archival, soft-delete tombstones,
/// and transactional `sync_outbox` persistence.
class HabitRepository {
  final AppDatabase _db;
  final LocalDateClock _clock;
  final Uuid _uuid;

  HabitRepository({
    required AppDatabase database,
    required this._clock,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Streams all non-deleted, non-archived habits ordered by `created_at ASC`.
  Stream<List<Habit>> watchActiveHabits() {
    final query = _db.select(_db.habits)
      ..where((h) => h.deletedAt.isNull() & h.archivedAt.isNull())
      ..orderBy([
        (h) => OrderingTerm.asc(h.createdAt),
        (h) => OrderingTerm.asc(h.id),
      ]);
    return query.watch().map((rows) => rows.map(Habit.fromRow).toList());
  }

  /// Returns persisted archive intervals as pure local-calendar pause ranges.
  Future<List<PauseRange>> getPauseRanges(String habitId) async {
    final rows =
        await (_db.select(_db.habitPausePeriods)
              ..where((p) => p.habitId.equals(habitId))
              ..orderBy([
                (p) => OrderingTerm.asc(p.startedAt),
                (p) => OrderingTerm.asc(p.id),
              ]))
            .get();
    return rows.map(_toPauseRange).toList(growable: false);
  }

  /// Streams persisted archive intervals as pure local-calendar pause ranges
  /// ordered by `started_at ASC`.
  ///
  /// Reactive so archiving/restoring immediately invalidates streak
  /// evaluations that depend on pause intervals.
  Stream<List<PauseRange>> watchPauseRanges(String habitId) {
    final query = _db.select(_db.habitPausePeriods)
      ..where((p) => p.habitId.equals(habitId))
      ..orderBy([
        (p) => OrderingTerm.asc(p.startedAt),
        (p) => OrderingTerm.asc(p.id),
      ]);
    return query.watch().map(
      (rows) => rows.map(_toPauseRange).toList(growable: false),
    );
  }

  PauseRange _toPauseRange(HabitPausePeriod row) {
    return PauseRange(
      startDate: LocalDate.parse(row.startDate),
      endDate: row.endDate == null ? null : LocalDate.parse(row.endDate!),
    );
  }

  /// Streams all non-deleted archived habits ordered by `archived_at DESC`.
  Stream<List<Habit>> watchArchivedHabits() {
    final query = _db.select(_db.habits)
      ..where((h) => h.deletedAt.isNull() & h.archivedAt.isNotNull())
      ..orderBy([
        (h) => OrderingTerm.desc(h.archivedAt),
        (h) => OrderingTerm.asc(h.id),
      ]);
    return query.watch().map((rows) => rows.map(Habit.fromRow).toList());
  }

  /// Streams a single non-deleted habit by [habitId], or `null` if absent or
  /// soft-deleted.
  Stream<Habit?> watchHabitById(String habitId) {
    final query = _db.select(_db.habits)
      ..where((h) => h.id.equals(habitId) & h.deletedAt.isNull());
    return query.watchSingleOrNull().map(
      (row) => row == null ? null : Habit.fromRow(row),
    );
  }

  /// Fetches a single non-deleted habit by [habitId], or `null` if absent or
  /// soft-deleted.
  Future<Habit?> getHabitById(String habitId) async {
    final row =
        await (_db.select(_db.habits)
              ..where((h) => h.id.equals(habitId) & h.deletedAt.isNull()))
            .getSingleOrNull();
    return row == null ? null : Habit.fromRow(row);
  }

  /// Validates [input], persists a new habit with derived `restDaysPerWeek`,
  /// and appends an `upsert` entry to `sync_outbox` atomically.
  ///
  /// Throws [DomainValidationException] before any database write if any field
  /// violates [HabitValidation] constraints.
  Future<Habit> createHabit(CreateHabitInput input) async {
    final title = HabitValidation.validateTitle(input.title);
    final description = HabitValidation.validateDescription(input.description);
    final iconKey = HabitValidation.validateIconKey(input.iconKey);
    final colorKey = HabitValidation.validateColorKey(input.colorKey);
    HabitValidation.validateTargetDays(
      frequencyType: input.frequencyType,
      targetDaysPerWeek: input.targetDaysPerWeek,
    );
    if (input.initialShields < 0 || input.initialShields > kMaxShields) {
      throw const DomainValidationException(
        'initialShields',
        'invalid_initial_shields',
        'Initial shields must be between 0 and $kMaxShields.',
      );
    }

    final restDaysPerWeek = 7 - input.targetDaysPerWeek;
    final id = _uuid.v4();
    final nowUtc = _clock.nowUtc().toUtc();
    final nowIso = nowUtc.toIso8601String();

    final habit = Habit(
      id: id,
      title: title,
      description: description,
      iconKey: iconKey,
      colorKey: colorKey,
      habitKind: input.habitKind,
      frequencyType: input.frequencyType,
      targetDaysPerWeek: input.targetDaysPerWeek,
      restDaysPerWeek: restDaysPerWeek,
      initialShields: input.initialShields,
      shieldsRemaining: input.initialShields,
      createdAt: nowUtc,
      updatedAt: nowUtc,
      archivedAt: null,
      deletedAt: null,
    );

    await _db.transaction(() async {
      await _db
          .into(_db.habits)
          .insert(
            HabitsCompanion.insert(
              id: habit.id,
              title: habit.title,
              description: Value(habit.description),
              iconKey: habit.iconKey,
              colorKey: habit.colorKey,
              habitKind: Value(habit.habitKind.wireValue),
              frequencyType: habit.frequencyType.wireValue,
              targetDaysPerWeek: habit.targetDaysPerWeek,
              restDaysPerWeek: habit.restDaysPerWeek,
              initialShields: Value(habit.initialShields),
              shieldsRemaining: Value(habit.shieldsRemaining),
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      await _insertOutbox(
        entityId: habit.id,
        operation: 'upsert',
        payload: habit.toOutboxPayload(),
        createdAtIso: nowIso,
      );
    });

    return habit;
  }

  /// Validates [input], updates an existing non-deleted habit, and appends an
  /// `upsert` entry to `sync_outbox` atomically.
  ///
  /// Throws [DomainValidationException] on invalid input, or
  /// [HabitStateException] with `'habit_not_found'` / `'habit_not_active'` if
  /// the habit does not exist or is soft-deleted.
  Future<Habit> updateHabit(String habitId, UpdateHabitInput input) async {
    final title = HabitValidation.validateTitle(input.title);
    final description = HabitValidation.validateDescription(input.description);
    final iconKey = HabitValidation.validateIconKey(input.iconKey);
    final colorKey = HabitValidation.validateColorKey(input.colorKey);
    HabitValidation.validateTargetDays(
      frequencyType: input.frequencyType,
      targetDaysPerWeek: input.targetDaysPerWeek,
    );

    final restDaysPerWeek = 7 - input.targetDaysPerWeek;

    return _db.transaction(() async {
      final existingRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingleOrNull();

      if (existingRow == null) {
        throw HabitStateException(
          'habit_not_found',
          'Habit "$habitId" does not exist.',
        );
      }
      if (existingRow.deletedAt != null) {
        throw HabitStateException(
          'habit_not_active',
          'Habit "$habitId" has been soft-deleted.',
        );
      }

      final nowUtc = _clock.nowUtc().toUtc();
      final nowIso = nowUtc.toIso8601String();

      await (_db.update(_db.habits)..where((h) => h.id.equals(habitId))).write(
        HabitsCompanion(
          title: Value(title),
          description: Value(description),
          iconKey: Value(iconKey),
          colorKey: Value(colorKey),
          // `habit_kind` is immutable after creation: deliberately not
          // writable through updates and preserved in the outbox snapshot.
          frequencyType: Value(input.frequencyType.wireValue),
          targetDaysPerWeek: Value(input.targetDaysPerWeek),
          restDaysPerWeek: Value(restDaysPerWeek),
          updatedAt: Value(nowIso),
        ),
      );

      final updatedRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingle();
      final updated = Habit.fromRow(updatedRow);

      await _insertOutbox(
        entityId: updated.id,
        operation: 'upsert',
        payload: updated.toOutboxPayload(),
        createdAtIso: nowIso,
      );

      return updated;
    });
  }

  /// Archives a non-deleted habit (`archived_at = nowUtc`) and writes an
  /// `upsert` entry to `sync_outbox` atomically.
  Future<void> archiveHabit(String habitId) async {
    await _db.transaction(() async {
      final existingRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingleOrNull();

      if (existingRow == null) {
        throw HabitStateException(
          'habit_not_found',
          'Habit "$habitId" does not exist.',
        );
      }
      if (existingRow.deletedAt != null) {
        throw HabitStateException(
          'habit_not_active',
          'Habit "$habitId" has been soft-deleted.',
        );
      }
      if (existingRow.archivedAt != null) {
        return;
      }

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();

      await (_db.update(_db.habits)..where((h) => h.id.equals(habitId))).write(
        HabitsCompanion(archivedAt: Value(nowIso), updatedAt: Value(nowIso)),
      );
      final pauseId = _uuid.v4();
      final pauseStartDate = _clock.todayLocalDate().toIsoString();
      await _db
          .into(_db.habitPausePeriods)
          .insert(
            HabitPausePeriodsCompanion.insert(
              id: pauseId,
              habitId: habitId,
              startDate: pauseStartDate,
              startedAt: nowIso,
              createdAt: nowIso,
            ),
          );
      await _insertOutbox(
        entityType: 'habit_pause_period',
        entityId: pauseId,
        operation: 'upsert',
        payload: _pauseOutboxPayload(
          id: pauseId,
          habitId: habitId,
          startDate: pauseStartDate,
          endDate: null,
          startedAt: nowIso,
          endedAt: null,
          createdAt: nowIso,
        ),
        createdAtIso: nowIso,
      );

      final updatedRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingle();
      final updated = Habit.fromRow(updatedRow);

      await _insertOutbox(
        entityId: updated.id,
        operation: 'upsert',
        payload: updated.toOutboxPayload(),
        createdAtIso: nowIso,
      );
    });
  }

  /// Restores an archived habit (`archived_at = NULL`) back to active status
  /// and writes an `upsert` entry to `sync_outbox` atomically.
  Future<void> unarchiveHabit(String habitId) async {
    await _db.transaction(() async {
      final existingRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingleOrNull();

      if (existingRow == null) {
        throw HabitStateException(
          'habit_not_found',
          'Habit "$habitId" does not exist.',
        );
      }
      if (existingRow.deletedAt != null) {
        throw HabitStateException(
          'habit_not_active',
          'Habit "$habitId" has been soft-deleted.',
        );
      }
      if (existingRow.archivedAt == null) {
        return;
      }

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();

      final openPause =
          await (_db.select(_db.habitPausePeriods)
                ..where((p) => p.habitId.equals(habitId) & p.endedAt.isNull())
                ..orderBy([(p) => OrderingTerm.desc(p.startedAt)])
                ..limit(1))
              .getSingleOrNull();
      if (openPause == null) {
        throw HabitStateException(
          'pause_period_not_found',
          'Archived habit "$habitId" has no open pause period.',
        );
      }

      await (_db.update(_db.habits)..where((h) => h.id.equals(habitId))).write(
        HabitsCompanion(
          archivedAt: const Value(null),
          updatedAt: Value(nowIso),
        ),
      );
      final endDate = _clock.todayLocalDate().toIsoString();
      await (_db.update(
        _db.habitPausePeriods,
      )..where((p) => p.id.equals(openPause.id))).write(
        HabitPausePeriodsCompanion(
          endDate: Value(endDate),
          endedAt: Value(nowIso),
        ),
      );
      await _insertOutbox(
        entityType: 'habit_pause_period',
        entityId: openPause.id,
        operation: 'upsert',
        payload: _pauseOutboxPayload(
          id: openPause.id,
          habitId: openPause.habitId,
          startDate: openPause.startDate,
          endDate: endDate,
          startedAt: openPause.startedAt,
          endedAt: nowIso,
          createdAt: openPause.createdAt,
        ),
        createdAtIso: nowIso,
      );

      final updatedRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingle();
      final updated = Habit.fromRow(updatedRow);

      await _insertOutbox(
        entityId: updated.id,
        operation: 'upsert',
        payload: updated.toOutboxPayload(),
        createdAtIso: nowIso,
      );
    });
  }

  /// Soft-deletes a habit (`deleted_at = nowUtc`), closes any still-open
  /// `habit_pause_periods` row (`end_date = todayLocalDate`, `ended_at =
  /// nowUtc`), and writes the pause + habit `delete` `sync_outbox` entries
  /// atomically.
  ///
  /// Preserves tombstone row and never revokes unlocked milestone badges.
  Future<void> softDeleteHabit(String habitId) async {
    await _db.transaction(() async {
      final existingRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingleOrNull();

      if (existingRow == null) {
        throw HabitStateException(
          'habit_not_found',
          'Habit "$habitId" does not exist.',
        );
      }
      if (existingRow.deletedAt != null) {
        return;
      }

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();
      final endDate = _clock.todayLocalDate().toIsoString();

      await (_db.update(_db.habits)..where((h) => h.id.equals(habitId))).write(
        HabitsCompanion(deletedAt: Value(nowIso), updatedAt: Value(nowIso)),
      );

      // A soft-deleted archived habit must not leave an open-ended pause
      // interval behind; close it at the current local date so Slice 2 sync
      // sees a bounded interval matching the tombstone.
      final openPauses = await (_db.select(_db.habitPausePeriods)
            ..where(
              (p) => p.habitId.equals(habitId) & p.endedAt.isNull(),
            )
            ..orderBy([(p) => OrderingTerm.asc(p.id)]))
          .get();
      for (final pause in openPauses) {
        await (_db.update(
          _db.habitPausePeriods,
        )..where((p) => p.id.equals(pause.id))).write(
          HabitPausePeriodsCompanion(
            endDate: Value(endDate),
            endedAt: Value(nowIso),
          ),
        );
        await _insertOutbox(
          entityType: 'habit_pause_period',
          entityId: pause.id,
          operation: 'upsert',
          payload: _pauseOutboxPayload(
            id: pause.id,
            habitId: pause.habitId,
            startDate: pause.startDate,
            endDate: endDate,
            startedAt: pause.startedAt,
            endedAt: nowIso,
            createdAt: pause.createdAt,
          ),
          createdAtIso: nowIso,
        );
      }

      final deletedRow = await (_db.select(
        _db.habits,
      )..where((h) => h.id.equals(habitId))).getSingle();
      final deleted = Habit.fromRow(deletedRow);

      await _insertOutbox(
        entityId: deleted.id,
        operation: 'delete',
        payload: deleted.toOutboxPayload(),
        createdAtIso: nowIso,
      );
    });
  }

  Map<String, Object?> _pauseOutboxPayload({
    required String id,
    required String habitId,
    required String startDate,
    required String? endDate,
    required String startedAt,
    required String? endedAt,
    required String createdAt,
  }) {
    return <String, Object?>{
      'id': id,
      'habit_id': habitId,
      'start_date': startDate,
      'end_date': endDate,
      'started_at': startedAt,
      'ended_at': endedAt,
      'created_at': createdAt,
    };
  }

  Future<void> _insertOutbox({
    String entityType = 'habit',
    required String entityId,
    required String operation,
    required Map<String, Object?> payload,
    required String createdAtIso,
  }) async {
    await _db
        .into(_db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: _uuid.v4(),
            entityType: entityType,
            entityId: entityId,
            operation: operation,
            payloadJson: jsonEncode(payload),
            createdAt: createdAtIso,
          ),
        );
  }
}
