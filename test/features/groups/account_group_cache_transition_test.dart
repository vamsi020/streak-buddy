import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';

void main() {
  test(
    'account transition clears group cache without clearing local habits',
    () async {
      final db = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(db.close);
      final now = DateTime.utc(2026, 12, 30, 12);
      final nowIso = now.toIso8601String();
      await db
          .into(db.habitGroups)
          .insert(
            HabitGroupsCompanion.insert(
              id: 'group-1',
              name: 'Crew',
              sharedHabitTitle: 'Walk',
              frequency: 'daily',
              weeklyTarget: 7,
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      await db
          .into(db.habitGroupMembers)
          .insert(
            HabitGroupMembersCompanion.insert(
              id: 'member-1',
              groupId: 'group-1',
              userId: 'user-a',
              displayHandle: 'Quiet-Fox-A1B2',
              role: 'owner',
              joinedAt: nowIso,
              joinedDate: '2026-12-30',
            ),
          );
      await db
          .into(db.habitGroupCheckins)
          .insert(
            HabitGroupCheckinsCompanion.insert(
              groupId: 'group-1',
              userId: 'user-a',
              localDate: '2026-12-30',
              updatedAt: nowIso,
            ),
          );
      await db
          .into(db.habitGroupLinks)
          .insert(
            HabitGroupLinksCompanion.insert(
              groupId: 'group-1',
              userId: 'user-a',
              habitId: 'habit-1',
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      await db
          .into(db.habitGroupInvites)
          .insert(
            HabitGroupInvitesCompanion.insert(
              code: 'ABCD2345',
              groupId: 'group-1',
              createdBy: 'user-a',
              expiresAt: '2027-01-06T12:00:00.000Z',
              createdAt: nowIso,
            ),
          );
      await db
          .into(db.habits)
          .insert(
            HabitsCompanion.insert(
              id: 'habit-1',
              title: 'Private Walk',
              iconKey: 'activity',
              colorKey: 'slate',
              frequencyType: 'daily',
              targetDaysPerWeek: 7,
              restDaysPerWeek: 0,
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      await db
          .into(db.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'checkin-1',
              habitId: 'habit-1',
              localDate: '2026-12-30',
              createdAt: nowIso,
              updatedAt: nowIso,
            ),
          );
      await db
          .into(db.shieldUsages)
          .insert(
            ShieldUsagesCompanion.insert(
              id: 'shield-1',
              habitId: 'habit-1',
              coveredDate: '2026-12-29',
              reason: 'missed_day',
              createdAt: nowIso,
            ),
          );
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              id: 'outbox-1',
              entityType: 'check_in',
              entityId: 'checkin-1',
              operation: 'upsert',
              payloadJson: '{}',
              createdAt: nowIso,
            ),
          );
      final repository = CloudAccountRepository(
        database: db,
        outboxStore: OutboxStore(database: db),
        cloudMode: CloudMode.available,
      );
      await repository.commitAccountTransition(
        accountState: AccountState.localOnly,
        userId: null,
        nowUtc: now,
        clearGroupCache: true,
      );
      expect(await db.select(db.habitGroups).get(), isEmpty);
      expect(await db.select(db.habitGroupMembers).get(), isEmpty);
      expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
      expect(await db.select(db.habitGroupLinks).get(), isEmpty);
      expect(await db.select(db.habitGroupInvites).get(), isEmpty);
      expect(await db.select(db.habits).get(), hasLength(1));
      expect(await db.select(db.checkIns).get(), hasLength(1));
      expect(await db.select(db.shieldUsages).get(), hasLength(1));
      expect(await db.select(db.syncOutbox).get(), hasLength(1));
    },
  );
}
