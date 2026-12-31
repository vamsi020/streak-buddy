import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/check_ins/data/check_in_repository.dart';
import 'package:streak_buddy/features/groups/application/group_controller.dart';
import 'package:streak_buddy/features/groups/data/group_cache_repository.dart';
import 'package:streak_buddy/features/groups/data/group_remote_gateway.dart';
import 'package:streak_buddy/features/habits/data/habit_repository.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';

import 'group_test_support.dart';

void main() {
  late AppDatabase db;
  late FakeGroupRemoteGateway gateway;
  late FakeLocalDateClock clock;
  late GroupCacheRepository cache;
  late HabitRepository habits;
  late CheckInRepository checkIns;
  late CloudAccountRepository accounts;
  late IdentityService identity;
  late GroupsPullResponse sample;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 16),
    );
    gateway = FakeGroupRemoteGateway();
    cache = GroupCacheRepository(database: db, gateway: gateway, clock: clock);
    habits = HabitRepository(database: db, clock: clock);
    checkIns = CheckInRepository(database: db, clock: clock);
    accounts = CloudAccountRepository(
      database: db,
      outboxStore: OutboxStore(database: db),
      cloudMode: CloudMode.available,
    );
    identity = IdentityService(
      database: db,
      keyStore: InMemorySecureKeyStore(),
      clock: clock,
    );
    final fixture = jsonDecode(
      await File('test/fixtures/group_rpc_wire_vectors.json').readAsString(),
    ) as Map<String, Object?>;
    sample = GroupsPullResponse.fromJson(fixture['sample_snapshot']);
    await accounts.commitAccountTransition(
      accountState: AccountState.anonymousCloud,
      userId: sample.groups.single.links.single.userId,
      nowUtc: clock.nowUtc(),
    );
    await cache.replaceSnapshot(sample, updatedAtUtc: clock.nowUtc());
    await _insertLinkedHabit(
      db,
      habitId: sample.groups.single.links.single.habitId,
      now: clock.nowUtc(),
    );
  });

  tearDown(() async => db.close());

  GroupController controller({
    CloudMode cloudMode = CloudMode.available,
    GroupRemoteGateway? remote,
    String? groupId,
  }) => GroupController(
    gateway: remote ?? gateway,
    cache: cache,
    identityService: identity,
    clock: clock,
    habitRepository: habits,
    checkInRepository: checkIns,
    accountRepository: accounts,
    cloudMode: cloudMode,
    focusGroupId: groupId,
  );

  test(
    'list/overview derive shared streak and caller own status locally',
    () async {
      final groups = controller();
      addTearDown(groups.dispose);
      await _waitFor(
        () =>
            groups.state.status == GroupControllerStatus.ready &&
            groups.state.groups.length == 1,
      );
      final overview = groups.state.groups.single;
      expect(overview.isOwner, isTrue);
      expect(overview.needsRelink, isFalse);
      expect(overview.ownCompletedToday, isFalse);
      expect(overview.activeInvite, isNull);
      expect(overview.isInviteActive, isFalse);

      await checkIns.checkInToday(habitId: overview.ownLink!.habitId);
      await _waitFor(() => groups.state.groups.single.ownCompletedToday);
      expect(
        groups.state.groups.single.activeMembers.single.completedToday,
        isTrue,
      );

      await checkIns.undoCheckInToday(habitId: overview.ownLink!.habitId);
      await _waitFor(() => !groups.state.groups.single.ownCompletedToday);
      expect(
        groups.state.groups.single.activeMembers.single.completedToday,
        isFalse,
      );
    },
  );

  test(
    'local override starts at joined_date and preserves older server history',
    () async {
      final earlier = LocalDate(2026, 12, 19);
      await db
          .into(db.checkIns)
          .insert(
            CheckInsCompanion.insert(
              id: 'pre-join-check-in',
              habitId: sample.groups.single.links.single.habitId,
              localDate: earlier.toIsoString(),
              createdAt: clock.nowUtc().toIso8601String(),
              updatedAt: clock.nowUtc().toIso8601String(),
            ),
          );
      final groups = controller();
      addTearDown(groups.dispose);
      await _waitFor(() => groups.state.groups.isNotEmpty);

      final ownId = sample.groups.single.links.single.userId;
      expect(
        groups.state.groups.single.snapshot.checkIns.where(
          (checkIn) => checkIn.userId == ownId && checkIn.localDate == earlier,
        ),
        isEmpty,
      );
      expect(groups.state.groups.single.ownCompletedToday, isFalse);

      await checkIns.checkInToday(
        habitId: sample.groups.single.links.single.habitId,
      );
      await _waitFor(() => groups.state.groups.single.ownCompletedToday);
      await checkIns.undoCheckInToday(
        habitId: sample.groups.single.links.single.habitId,
      );
      await _waitFor(() => !groups.state.groups.single.ownCompletedToday);
    },
  );

  test('controller disposal invalidates a pending pull', () async {
    gateway.pullGate = Completer<void>();
    gateway.pullResponse = sample;
    final groups = controller();
    await _waitFor(() => groups.state.groups.isNotEmpty);
    await cache.clearAllGroupCache();
    await db
        .update(db.cloudAccount)
        .write(const CloudAccountCompanion(lastGroupsPulledAt: Value(null)));
    final refresh = groups.refresh();
    await Future<void>.delayed(Duration.zero);
    await groups.dispose();
    gateway.pullGate!.complete();
    await refresh;

    expect(await db.select(db.habitGroups).get(), isEmpty);
    expect(await db.select(db.habitGroupMembers).get(), isEmpty);
    expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
    expect(await db.select(db.habitGroupLinks).get(), isEmpty);
    expect(await db.select(db.habitGroupInvites).get(), isEmpty);
    expect((await accounts.readAccount())!.lastGroupsPulledAt, isNull);
  });

  test('refresh generation tracks account identity and disposal', () async {
    final sameUser = controller();
    await _waitFor(() => sameUser.state.status == GroupControllerStatus.ready);
    gateway.pullGate = Completer<void>();
    gateway.pullResponse = sample;
    final sameUserRefresh = sameUser.refresh();
    await Future<void>.delayed(Duration.zero);
    await db
        .update(db.cloudAccount)
        .write(
          CloudAccountCompanion(
            lastSyncError: const Value('network_unavailable'),
            updatedAt: Value(
              clock.nowUtc().add(const Duration(seconds: 1)).toIso8601String(),
            ),
          ),
        );
    gateway.pullGate!.complete();
    await sameUserRefresh;
    expect(sameUser.state.isRefreshing, isFalse);
    await sameUser.dispose();
    await db
        .update(db.cloudAccount)
        .write(const CloudAccountCompanion(lastSyncError: Value(null)));

    gateway.pullGate = Completer<void>();
    final changedUser = controller();
    await _waitFor(
      () => changedUser.state.status == GroupControllerStatus.ready,
    );
    final userRefresh = changedUser.refresh();
    await Future<void>.delayed(Duration.zero);
    await accounts.commitAccountTransition(
      accountState: AccountState.claimed,
      userId: 'different-user',
      nowUtc: clock.nowUtc(),
    );
    gateway.pullGate!.complete();
    await userRefresh;
    expect(changedUser.state.isRefreshing, isTrue);
    await changedUser.dispose();

    await accounts.commitAccountTransition(
      accountState: AccountState.claimed,
      userId: sample.groups.single.links.single.userId,
      nowUtc: clock.nowUtc().add(const Duration(seconds: 1)),
    );
    gateway.pullGate = Completer<void>();
    final disposed = controller();
    await _waitFor(() => disposed.state.status == GroupControllerStatus.ready);
    final disposalRefresh = disposed.refresh();
    await Future<void>.delayed(Duration.zero);
    await disposed.dispose();
    gateway.pullGate!.complete();
    await disposalRefresh;
    expect(disposed.state.isRefreshing, isTrue);
  });

  test('archived/deleted or missing linked habit requires relink', () async {
    await habits.archiveHabit(sample.groups.single.links.single.habitId);
    final groups = controller();
    addTearDown(groups.dispose);
    await _waitFor(() => groups.state.groups.isNotEmpty);
    expect(groups.state.groups.single.needsRelink, isTrue);
    expect(groups.state.groups.single.activeMembers, hasLength(1));
  });

  test('cloud-off stays readable and mutations perform zero network', () async {
    final unavailable = const UnavailableGroupRemoteGateway();
    final groups = controller(
      cloudMode: CloudMode.unavailable,
      remote: unavailable,
    );
    addTearDown(groups.dispose);
    await _waitFor(() => groups.state.status == GroupControllerStatus.cloudOff);
    expect(groups.state.groups, hasLength(1));
    final calls = gateway.requests.length;
    await expectLater(groups.refresh(), completes);
    await expectLater(
      groups.createInvite(sample.groups.single.group.id),
      throwsA(isA<GroupException>()),
    );
    expect(gateway.requests, hasLength(calls));
  });

  test('offline refresh preserves cache and surfaces stable error', () async {
    final groups = controller();
    addTearDown(groups.dispose);
    await _waitFor(() => groups.state.status == GroupControllerStatus.ready);
    gateway.nextError = const SocketException('secret address');
    await groups.refresh();
    expect(groups.state.status, GroupControllerStatus.offline);
    expect(groups.state.groups, hasLength(1));
    expect(groups.state.errorCode, SyncErrorCode.networkUnavailable);
  });

  test('all mutations call frozen gateway and pull fresh cache', () async {
    final groups = controller();
    addTearDown(groups.dispose);
    await _waitFor(() => groups.state.status == GroupControllerStatus.ready);
    final habitId = sample.groups.single.links.single.habitId;
    final groupId = sample.groups.single.group.id;

    await groups.create(
      name: 'New Crew',
      title: 'Daily Walk',
      frequency: GroupFrequency.daily,
      target: 7,
      habitId: habitId,
    );
    await groups.join(code: 'ABCD2345', habitId: habitId);
    await groups.link(groupId: groupId, habitId: habitId);
    await groups.updateGroup(
      groupId: groupId,
      name: 'Morning Crew',
      title: 'Morning Run',
    );
    await groups.createInvite(groupId);
    await groups.revokeInvite('ABCD2345');
    await groups.leave(groupId);

    expect(
      gateway.requests.map((request) => request.rpcName),
      containsAll(GroupRpcName.all),
    );
  });

  test(
    'mutation error exposes calm code without losing cached overview',
    () async {
      final groups = controller();
      addTearDown(groups.dispose);
      await _waitFor(() => groups.state.status == GroupControllerStatus.ready);
      gateway.nextError = const GroupException(
        'not_owner',
        'token and private habit leaked by server',
      );
      await expectLater(
        groups.createInvite(sample.groups.single.group.id),
        throwsA(
          isA<GroupException>().having(
            (error) => error.code,
            'code',
            'not_owner',
          ),
        ),
      );
      expect(groups.state.status, GroupControllerStatus.ready);
      expect(groups.state.groups, hasLength(1));
      expect(groups.state.errorCode, isNull);
      expect(groups.state.errorMessage, isNull);
    },
  );
}

Future<void> _insertLinkedHabit(
  AppDatabase db, {
  required String habitId,
  required DateTime now,
}) async {
  await db
      .into(db.habits)
      .insert(
        HabitsCompanion.insert(
          id: habitId,
          title: 'Private Walk',
          description: const Value(null),
          iconKey: 'activity',
          colorKey: 'slate',
          frequencyType: FrequencyType.daily.wireValue,
          targetDaysPerWeek: 7,
          restDaysPerWeek: 0,
          createdAt: now.toIso8601String(),
          updatedAt: now.toIso8601String(),
        ),
      );
}

Future<void> _waitFor(bool Function() predicate) async {
  for (var i = 0; i < 100; i++) {
    if (predicate()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('state condition was not reached');
}
