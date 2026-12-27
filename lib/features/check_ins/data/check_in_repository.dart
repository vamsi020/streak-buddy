import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/models/habit_models.dart';
import '../../../domain/models/habit_validation.dart';
import '../../../domain/models/local_date.dart';

/// Persisted daily check-in entity returned by [CheckInRepository].
final class CheckIn {
  /// Client-generated UUID v4 primary key.
  final String id;

  /// Foreign key referencing `habits.id`.
  final String habitId;

  /// Device-local calendar date (`YYYY-MM-DD`) uniquely identifying the day.
  final LocalDate localDate;

  /// Optional trimmed note (`1..280` characters, or `null`).
  final String? note;

  /// UTC creation timestamp.
  final DateTime createdAt;

  /// UTC last-modification timestamp.
  final DateTime updatedAt;

  /// UTC soft-delete tombstone timestamp (set when undone on the same day).
  final DateTime? deletedAt;

  const CheckIn({
    required this.id,
    required this.habitId,
    required this.localDate,
    required this.note,
    required this.createdAt,
    required this.updatedAt,
    required this.deletedAt,
  });

  /// Constructs a [CheckIn] from a Drift [CheckInRow].
  factory CheckIn.fromRow(CheckInRow row) {
    return CheckIn(
      id: row.id,
      habitId: row.habitId,
      localDate: LocalDate.parse(row.localDate),
      note: row.note,
      createdAt: DateTime.parse(row.createdAt).toUtc(),
      updatedAt: DateTime.parse(row.updatedAt).toUtc(),
      deletedAt: row.deletedAt == null
          ? null
          : DateTime.parse(row.deletedAt!).toUtc(),
    );
  }

  /// Whether this check-in has been soft-deleted (undone).
  bool get isDeleted => deletedAt != null;

  /// Serializes this check-in into the snake_case JSON snapshot stored in
  /// `sync_outbox.payload_json`.
  Map<String, Object?> toOutboxPayload() {
    return <String, Object?>{
      'id': id,
      'habit_id': habitId,
      'local_date': localDate.toIsoString(),
      'note': note,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
      'deleted_at': deletedAt?.toUtc().toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is CheckIn &&
            other.id == id &&
            other.habitId == habitId &&
            other.localDate == localDate &&
            other.note == note &&
            other.createdAt == createdAt &&
            other.updatedAt == updatedAt &&
            other.deletedAt == deletedAt);
  }

  @override
  int get hashCode => Object.hash(
    id,
    habitId,
    localDate,
    note,
    createdAt,
    updatedAt,
    deletedAt,
  );

  @override
  String toString() =>
      'CheckIn(id: $id, habitId: $habitId, localDate: $localDate, '
      'note: $note, isDeleted: $isDeleted)';
}

/// Offline-first repository for idempotent same-day check-ins, same-day undo,
/// note updates, shield usage streams, and transactional `sync_outbox` writes.
class CheckInRepository {
  final AppDatabase _db;
  final LocalDateClock _clock;
  final Uuid _uuid;

  CheckInRepository({
    required AppDatabase database,
    required this._clock,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Streams all active (non-deleted) check-ins for [habitId] ordered by
  /// `local_date DESC`.
  Stream<List<CheckIn>> watchCheckInsForHabit(String habitId) {
    final query = _db.select(_db.checkIns)
      ..where((c) => c.habitId.equals(habitId) & c.deletedAt.isNull())
      ..orderBy([(c) => OrderingTerm.desc(c.localDate)]);
    return query.watch().map((rows) => rows.map(CheckIn.fromRow).toList());
  }

  /// Streams all active (non-deleted) check-ins across all habits ordered by
  /// `local_date DESC`.
  Stream<List<CheckIn>> watchAllActiveCheckIns() {
    final query = _db.select(_db.checkIns)
      ..where((c) => c.deletedAt.isNull())
      ..orderBy([(c) => OrderingTerm.desc(c.localDate)]);
    return query.watch().map((rows) => rows.map(CheckIn.fromRow).toList());
  }

  /// Streams persisted shield usages for [habitId] ordered by
  /// `covered_date DESC`.
  Stream<List<ShieldUsageRecord>> watchShieldUsagesForHabit(String habitId) {
    final query = _db.select(_db.shieldUsages)
      ..where((s) => s.habitId.equals(habitId))
      ..orderBy([(s) => OrderingTerm.desc(s.coveredDate)]);
    return query.watch().map(
      (rows) => rows
          .map(
            (row) => ShieldUsageRecord(
              coveredDate: LocalDate.parse(row.coveredDate),
              reason: ShieldUsageReason.fromWireValue(row.reason),
            ),
          )
          .toList(),
    );
  }

  /// Streams all persisted shield usages grouped by `habit_id`, ordered by
  /// `covered_date DESC` within each habit.
  Stream<Map<String, List<ShieldUsageRecord>>> watchAllShieldUsagesByHabit() {
    final query = _db.select(_db.shieldUsages)
      ..orderBy([(s) => OrderingTerm.desc(s.coveredDate)]);
    return query.watch().map((rows) {
      final grouped = <String, List<ShieldUsageRecord>>{};
      for (final row in rows) {
        grouped
            .putIfAbsent(row.habitId, () => <ShieldUsageRecord>[])
            .add(
              ShieldUsageRecord(
                coveredDate: LocalDate.parse(row.coveredDate),
                reason: ShieldUsageReason.fromWireValue(row.reason),
              ),
            );
      }
      return grouped;
    });
  }

  /// Performs an idempotent check-in for [habitId] on `clock.todayLocalDate()`.
  ///
  /// - Validates [note] (`<= 280` chars; blank normalized to `null`).
  /// - Rejects archived, soft-deleted, or missing habits with
  ///   `HabitStateException('habit_not_active')`.
  /// - If no row exists for `(habitId, todayLocalDate)`, inserts a new row.
  /// - If an active row already exists, preserves it idempotently; when a
  ///   non-null [note] is supplied, updates `note` and `updated_at`.
  /// - If a soft-deleted row exists (previously undone today), resurrects the
  ///   same row (`deleted_at = NULL`) so `UNIQUE(habit_id, local_date)` is never
  ///   violated; a null/blank [note] preserves the row's previous note.
  /// - Writes `sync_outbox` (`entity_type: 'check_in'`, `operation: 'upsert'`)
  ///   in the same Drift transaction.
  Future<CheckIn> checkInToday({required String habitId, String? note}) async {
    final validatedNote = HabitValidation.validateNote(note);
    final todayLocalDate = _clock.todayLocalDate();
    final todayIso = todayLocalDate.toIsoString();

    return _db.transaction(() async {
      await _requireActiveHabit(habitId);

      final existingRow =
          await (_db.select(_db.checkIns)..where(
                (c) => c.habitId.equals(habitId) & c.localDate.equals(todayIso),
              ))
              .getSingleOrNull();

      final nowUtc = _clock.nowUtc().toUtc();
      final nowIso = nowUtc.toIso8601String();

      if (existingRow == null) {
        final id = _uuid.v4();
        final checkIn = CheckIn(
          id: id,
          habitId: habitId,
          localDate: todayLocalDate,
          note: validatedNote,
          createdAt: nowUtc,
          updatedAt: nowUtc,
          deletedAt: null,
        );

        await _db
            .into(_db.checkIns)
            .insert(
              CheckInsCompanion.insert(
                id: checkIn.id,
                habitId: checkIn.habitId,
                localDate: todayIso,
                note: Value(checkIn.note),
                createdAt: nowIso,
                updatedAt: nowIso,
              ),
            );

        await _insertOutbox(
          entityId: checkIn.id,
          operation: 'upsert',
          payload: checkIn.toOutboxPayload(),
          createdAtIso: nowIso,
        );

        return checkIn;
      }

      if (existingRow.deletedAt != null) {
        // Resurrect previously undone check-in row for today. A null/blank
        // note preserves any previously stored note instead of clobbering it.
        await (_db.update(
          _db.checkIns,
        )..where((c) => c.id.equals(existingRow.id))).write(
          CheckInsCompanion(
            deletedAt: const Value(null),
            note: validatedNote == null
                ? const Value.absent()
                : Value(validatedNote),
            updatedAt: Value(nowIso),
          ),
        );

        final resurrectedRow = await (_db.select(
          _db.checkIns,
        )..where((c) => c.id.equals(existingRow.id))).getSingle();
        final resurrected = CheckIn.fromRow(resurrectedRow);

        await _insertOutbox(
          entityId: resurrected.id,
          operation: 'upsert',
          payload: resurrected.toOutboxPayload(),
          createdAtIso: nowIso,
        );

        return resurrected;
      }

      // Already checked in today and active: idempotent call.
      if (validatedNote != null) {
        await (_db.update(
          _db.checkIns,
        )..where((c) => c.id.equals(existingRow.id))).write(
          CheckInsCompanion(
            note: Value(validatedNote),
            updatedAt: Value(nowIso),
          ),
        );

        final updatedRow = await (_db.select(
          _db.checkIns,
        )..where((c) => c.id.equals(existingRow.id))).getSingle();
        final updated = CheckIn.fromRow(updatedRow);

        await _insertOutbox(
          entityId: updated.id,
          operation: 'upsert',
          payload: updated.toOutboxPayload(),
          createdAtIso: nowIso,
        );

        return updated;
      }

      return CheckIn.fromRow(existingRow);
    });
  }

  /// Soft-deletes today's active check-in for [habitId] and writes a `delete`
  /// entry to `sync_outbox` atomically.
  ///
  /// No-op if no active check-in exists for `(habitId, todayLocalDate)`.
  Future<void> undoCheckInToday({required String habitId}) async {
    final todayIso = _clock.todayLocalDate().toIsoString();

    await _db.transaction(() async {
      final existingRow =
          await (_db.select(_db.checkIns)..where(
                (c) =>
                    c.habitId.equals(habitId) &
                    c.localDate.equals(todayIso) &
                    c.deletedAt.isNull(),
              ))
              .getSingleOrNull();

      if (existingRow == null) {
        return;
      }

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();

      await (_db.update(
        _db.checkIns,
      )..where((c) => c.id.equals(existingRow.id))).write(
        CheckInsCompanion(deletedAt: Value(nowIso), updatedAt: Value(nowIso)),
      );

      final deletedRow = await (_db.select(
        _db.checkIns,
      )..where((c) => c.id.equals(existingRow.id))).getSingle();
      final deleted = CheckIn.fromRow(deletedRow);

      await _insertOutbox(
        entityId: deleted.id,
        operation: 'delete',
        payload: deleted.toOutboxPayload(),
        createdAtIso: nowIso,
      );
    });
  }

  /// Updates (or clears when blank/`null`) the optional note on today's active
  /// check-in for [habitId] and writes an `upsert` entry to `sync_outbox`
  /// atomically.
  ///
  /// Throws [DomainValidationException] if [note] exceeds 280 chars,
  /// `HabitStateException('habit_not_active')` if the habit is missing/archived/
  /// deleted, or `HabitStateException('check_in_not_found')` if there is no
  /// active check-in for today.
  Future<CheckIn> updateTodayNote({
    required String habitId,
    String? note,
  }) async {
    final validatedNote = HabitValidation.validateNote(note);
    final todayIso = _clock.todayLocalDate().toIsoString();

    return _db.transaction(() async {
      await _requireActiveHabit(habitId);

      final existingRow =
          await (_db.select(_db.checkIns)..where(
                (c) =>
                    c.habitId.equals(habitId) &
                    c.localDate.equals(todayIso) &
                    c.deletedAt.isNull(),
              ))
              .getSingleOrNull();

      if (existingRow == null) {
        throw HabitStateException(
          'check_in_not_found',
          'No active check-in exists for habit "$habitId" on $todayIso.',
        );
      }

      final nowIso = _clock.nowUtc().toUtc().toIso8601String();

      await (_db.update(
        _db.checkIns,
      )..where((c) => c.id.equals(existingRow.id))).write(
        CheckInsCompanion(note: Value(validatedNote), updatedAt: Value(nowIso)),
      );

      final updatedRow = await (_db.select(
        _db.checkIns,
      )..where((c) => c.id.equals(existingRow.id))).getSingle();
      final updated = CheckIn.fromRow(updatedRow);

      await _insertOutbox(
        entityId: updated.id,
        operation: 'upsert',
        payload: updated.toOutboxPayload(),
        createdAtIso: nowIso,
      );

      return updated;
    });
  }

  Future<void> _requireActiveHabit(String habitId) async {
    final habitRow = await (_db.select(
      _db.habits,
    )..where((h) => h.id.equals(habitId))).getSingleOrNull();

    if (habitRow == null ||
        habitRow.deletedAt != null ||
        habitRow.archivedAt != null) {
      throw HabitStateException(
        'habit_not_active',
        'Habit "$habitId" must exist and be active.',
      );
    }
  }

  Future<void> _insertOutbox({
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
            entityType: 'check_in',
            entityId: entityId,
            operation: operation,
            payloadJson: jsonEncode(payload),
            createdAt: createdAtIso,
          ),
        );
  }
}
