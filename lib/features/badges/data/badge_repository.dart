import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/clock/local_date_clock.dart';
import '../../../core/database/app_database.dart';
import '../../../domain/badges/badge_evaluator.dart';

/// Persisted monotonic milestone badge unlock returned by [BadgeRepository].
final class BadgeUnlock {
  /// Catalog identifier (e.g. `'first_checkin'`, `'streak_7'`, `'shield_saver'`).
  final String badgeId;

  /// Identifier of the habit that triggered this unlock, if any.
  final String? habitId;

  /// UTC timestamp when the badge was unlocked.
  final DateTime unlockedAt;

  const BadgeUnlock({
    required this.badgeId,
    required this.habitId,
    required this.unlockedAt,
  });

  /// Constructs a [BadgeUnlock] from a Drift [BadgeUnlockRow].
  factory BadgeUnlock.fromRow(BadgeUnlockRow row) {
    return BadgeUnlock(
      badgeId: row.badgeId,
      habitId: row.habitId,
      unlockedAt: DateTime.parse(row.unlockedAt).toUtc(),
    );
  }

  /// Serializes this unlock into the snake_case JSON snapshot stored in
  /// `sync_outbox.payload_json`.
  Map<String, Object?> toOutboxPayload() {
    return <String, Object?>{
      'badge_id': badgeId,
      'habit_id': habitId,
      'unlocked_at': unlockedAt.toUtc().toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is BadgeUnlock &&
            other.badgeId == badgeId &&
            other.habitId == habitId &&
            other.unlockedAt == unlockedAt);
  }

  @override
  int get hashCode => Object.hash(badgeId, habitId, unlockedAt);

  @override
  String toString() =>
      'BadgeUnlock(badgeId: $badgeId, habitId: $habitId, '
      'unlockedAt: $unlockedAt)';
}

/// Offline-first repository for monotonic milestone badge unlocks and
/// transactional `sync_outbox` persistence.
///
/// Badge unlocks are strictly monotonic: this repository intentionally exposes
/// no delete or revoke methods.
class BadgeRepository {
  final AppDatabase _db;
  final LocalDateClock _clock;
  final Uuid _uuid;

  BadgeRepository({
    required AppDatabase database,
    required this._clock,
    Uuid? uuid,
  }) : _db = database,
       _uuid = uuid ?? const Uuid();

  /// Streams all unlocked milestone badges ordered by `unlocked_at ASC`.
  Stream<List<BadgeUnlock>> watchUnlockedBadges() {
    final query = _db.select(_db.badgeUnlocks)
      ..orderBy([
        (b) => OrderingTerm.asc(b.unlockedAt),
        (b) => OrderingTerm.asc(b.badgeId),
      ]);
    return query.watch().map((rows) => rows.map(BadgeUnlock.fromRow).toList());
  }

  /// Returns all currently unlocked milestone badges ordered by
  /// `unlocked_at ASC`.
  Future<List<BadgeUnlock>> getUnlockedBadges() async {
    final query = _db.select(_db.badgeUnlocks)
      ..orderBy([
        (b) => OrderingTerm.asc(b.unlockedAt),
        (b) => OrderingTerm.asc(b.badgeId),
      ]);
    final rows = await query.get();
    return rows.map(BadgeUnlock.fromRow).toList();
  }

  /// Idempotently persists newly earned [candidates] into `badge_unlocks` and
  /// appends matching `sync_outbox` (`entity_type: 'badge_unlock'`,
  /// `operation: 'upsert'`) entries inside a single Drift transaction.
  ///
  /// Any `badgeId` already present in `badge_unlocks` is ignored. Returns only
  /// the newly inserted [BadgeUnlock] records.
  Future<List<BadgeUnlock>> persistNewUnlocks(
    List<BadgeUnlockCandidate> candidates,
  ) async {
    if (candidates.isEmpty) {
      return const [];
    }

    return _db.transaction(() async {
      final existingRows = await _db.select(_db.badgeUnlocks).get();
      final existingIds = <String>{for (final row in existingRows) row.badgeId};

      final persisted = <BadgeUnlock>[];
      final nowUtc = _clock.nowUtc().toUtc();
      final nowIso = nowUtc.toIso8601String();

      for (final candidate in candidates) {
        if (!existingIds.add(candidate.badgeId)) {
          continue;
        }

        final unlock = BadgeUnlock(
          badgeId: candidate.badgeId,
          habitId: candidate.habitId,
          unlockedAt: nowUtc,
        );

        await _db
            .into(_db.badgeUnlocks)
            .insert(
              BadgeUnlocksCompanion.insert(
                badgeId: unlock.badgeId,
                habitId: Value(unlock.habitId),
                unlockedAt: nowIso,
              ),
            );

        await _db
            .into(_db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: _uuid.v4(),
                entityType: 'badge_unlock',
                entityId: unlock.badgeId,
                operation: 'upsert',
                payloadJson: jsonEncode(unlock.toOutboxPayload()),
                createdAt: nowIso,
              ),
            );

        persisted.add(unlock);
      }

      return List<BadgeUnlock>.unmodifiable(persisted);
    });
  }
}
