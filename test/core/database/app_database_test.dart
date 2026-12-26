import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> insertHabit({
    String id = 'habit-1',
    String title = 'Morning Run',
  }) async {
    await db.into(db.habits).insert(
          HabitsCompanion.insert(
            id: id,
            title: title,
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: 'daily',
            targetDaysPerWeek: 7,
            restDaysPerWeek: 0,
            createdAt: '2026-01-01T08:00:00Z',
            updatedAt: '2026-01-01T08:00:00Z',
          ),
        );
  }

  group('AppDatabase schema v1', () {
    test('creates all 6 tables and check_ins composite index', () async {
      final tableRows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'table' "
            "AND name NOT LIKE 'sqlite_%'",
          )
          .get();

      final tableNames = tableRows.map((row) => row.read<String>('name')).toSet();

      expect(
        tableNames,
        containsAll(<String>{
          'identity_profile',
          'habits',
          'check_ins',
          'shield_usages',
          'badge_unlocks',
          'sync_outbox',
        }),
      );

      final indexRows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type = 'index' "
            "AND name = 'idx_check_ins_habit_date'",
          )
          .get();

      expect(indexRows, hasLength(1));
    });

    test('enforces PRAGMA foreign_keys = ON', () async {
      final pragmaRow = await db.customSelect('PRAGMA foreign_keys').getSingle();
      expect(pragmaRow.read<int>('foreign_keys'), 1);

      // Inserting a check-in referencing a non-existent habit must fail.
      await expectLater(
        () => db.into(db.checkIns).insert(
              CheckInsCompanion.insert(
                id: 'ci-orphan',
                habitId: 'missing-habit',
                localDate: '2026-01-01',
                createdAt: '2026-01-01T08:00:00Z',
                updatedAt: '2026-01-01T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Inserting a shield usage referencing a non-existent habit must fail.
      await expectLater(
        () => db.into(db.shieldUsages).insert(
              ShieldUsagesCompanion.insert(
                id: 'su-orphan',
                habitId: 'missing-habit',
                coveredDate: '2026-01-02',
                reason: 'missed_day',
                createdAt: '2026-01-03T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Inserting a badge unlock referencing a non-existent habit must fail.
      await expectLater(
        () => db.into(db.badgeUnlocks).insert(
              BadgeUnlocksCompanion.insert(
                badgeId: 'streak_3',
                habitId: const Value('missing-habit'),
                unlockedAt: '2026-01-03T08:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );
    });

    test('applies default values on habits and sync_outbox', () async {
      await insertHabit();
      final habit = await (db.select(db.habits)
            ..where((h) => h.id.equals('habit-1')))
          .getSingle();

      expect(habit.initialShields, 1);
      expect(habit.shieldsRemaining, 1);
      expect(habit.description, isNull);
      expect(habit.archivedAt, isNull);
      expect(habit.deletedAt, isNull);

      await db.into(db.syncOutbox).insert(
            SyncOutboxCompanion.insert(
              id: 'outbox-1',
              entityType: 'habit',
              entityId: 'habit-1',
              operation: 'upsert',
              payloadJson: '{"id":"habit-1"}',
              createdAt: '2026-01-01T08:00:00Z',
            ),
          );

      final outbox = await (db.select(db.syncOutbox)
            ..where((o) => o.id.equals('outbox-1')))
          .getSingle();

      expect(outbox.attempts, 0);
      expect(outbox.lastError, isNull);
    });

    test('enforces UNIQUE(habit_id, local_date) on check_ins', () async {
      await insertHabit(id: 'habit-1');
      await insertHabit(id: 'habit-2', title: 'Read 20 Pages');

      await db.into(db.checkIns).insert(
            CheckInsCompanion.insert(
              id: 'ci-1',
              habitId: 'habit-1',
              localDate: '2026-01-05',
              createdAt: '2026-01-05T08:00:00Z',
              updatedAt: '2026-01-05T08:00:00Z',
            ),
          );

      // Duplicate (habit_id, local_date) must be rejected.
      await expectLater(
        () => db.into(db.checkIns).insert(
              CheckInsCompanion.insert(
                id: 'ci-2',
                habitId: 'habit-1',
                localDate: '2026-01-05',
                createdAt: '2026-01-05T09:00:00Z',
                updatedAt: '2026-01-05T09:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Same local_date for a different habit succeeds.
      await db.into(db.checkIns).insert(
            CheckInsCompanion.insert(
              id: 'ci-3',
              habitId: 'habit-2',
              localDate: '2026-01-05',
              createdAt: '2026-01-05T09:00:00Z',
              updatedAt: '2026-01-05T09:00:00Z',
            ),
          );

      final allCheckIns = await db.select(db.checkIns).get();
      expect(allCheckIns, hasLength(2));
    });

    test('enforces UNIQUE(habit_id, covered_date) on shield_usages', () async {
      await insertHabit(id: 'habit-1');
      await insertHabit(id: 'habit-2', title: 'Meditate');

      await db.into(db.shieldUsages).insert(
            ShieldUsagesCompanion.insert(
              id: 'su-1',
              habitId: 'habit-1',
              coveredDate: '2026-01-06',
              reason: 'missed_day',
              createdAt: '2026-01-07T08:00:00Z',
            ),
          );

      // Duplicate (habit_id, covered_date) must be rejected.
      await expectLater(
        () => db.into(db.shieldUsages).insert(
              ShieldUsagesCompanion.insert(
                id: 'su-2',
                habitId: 'habit-1',
                coveredDate: '2026-01-06',
                reason: 'missed_day',
                createdAt: '2026-01-07T09:00:00Z',
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Same covered_date for a different habit succeeds.
      await db.into(db.shieldUsages).insert(
            ShieldUsagesCompanion.insert(
              id: 'su-3',
              habitId: 'habit-2',
              coveredDate: '2026-01-06',
              reason: 'missed_day',
              createdAt: '2026-01-07T09:00:00Z',
            ),
          );

      final allUsages = await db.select(db.shieldUsages).get();
      expect(allUsages, hasLength(2));
    });

    test('supports identity_profile singleton and nullable badge_unlocks.habit_id', () async {
      await db.into(db.identityProfiles).insert(
            IdentityProfilesCompanion.insert(
              id: 'local',
              anonymousId: 'anon_9f86d081884c7d65',
              publicKeyB64: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
              publicKeyFingerprint: '9F86-D081-884C-7D65',
              displayHandle: 'Swift-Falcon-4A9F',
              createdAt: '2026-01-01T08:00:00Z',
              updatedAt: '2026-01-01T08:00:00Z',
            ),
          );

      final profile = await (db.select(db.identityProfiles)
            ..where((p) => p.id.equals('local')))
          .getSingle();

      expect(profile.anonymousId, 'anon_9f86d081884c7d65');
      expect(profile.disclosureAcknowledgedAt, isNull);

      // Global badge unlock without a specific habit_id succeeds.
      await db.into(db.badgeUnlocks).insert(
            BadgeUnlocksCompanion.insert(
              badgeId: 'first_checkin',
              unlockedAt: '2026-01-01T08:05:00Z',
            ),
          );

      final badge = await (db.select(db.badgeUnlocks)
            ..where((b) => b.badgeId.equals('first_checkin')))
          .getSingle();

      expect(badge.habitId, isNull);
    });
  });
}
