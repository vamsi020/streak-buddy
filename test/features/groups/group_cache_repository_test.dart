import 'dart:convert';
import 'dart:io';

import 'dart:async';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/account/data/cloud_account_repository.dart';
import 'package:streak_buddy/features/groups/data/group_cache_repository.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';

import 'group_test_support.dart';

void main() {
  late AppDatabase db;
  late FakeGroupRemoteGateway gateway;
  late FakeLocalDateClock clock;
  late GroupCacheRepository repository;
  late GroupsPullResponse sample;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    gateway = FakeGroupRemoteGateway();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 16),
    );
    repository = GroupCacheRepository(
      database: db,
      gateway: gateway,
      clock: clock,
    );
    final fixture = jsonDecode(
      await File('test/fixtures/group_rpc_wire_vectors.json').readAsString(),
    ) as Map<String, Object?>;
    sample = GroupsPullResponse.fromJson(fixture['sample_snapshot']);
    await db
        .into(db.cloudAccount)
        .insert(
          CloudAccountCompanion.insert(
            id: const Value('local'),
            createdAt: clock.nowUtc().toIso8601String(),
            updatedAt: clock.nowUtc().toIso8601String(),
            accountState: const Value('anonymous_cloud'),
            userId: const Value('a1111111-1111-1111-1111-111111111111'),
          ),
        );
  });

  tearDown(() async => db.close());

  test(
    'snapshot replace removes stale rows and preserves full frozen shape',
    () async {
      await repository.replaceSnapshot(
        sample,
        updatedAtUtc: DateTime.utc(2026, 12, 30, 15),
      );
      expect(await db.select(db.habitGroups).get(), hasLength(1));
      expect(await db.select(db.habitGroupMembers).get(), hasLength(1));
      expect(await db.select(db.habitGroupCheckins).get(), hasLength(1));
      expect(await db.select(db.habitGroupLinks).get(), hasLength(1));
      expect(await db.select(db.habitGroupInvites).get(), hasLength(1));

      await repository.replaceSnapshot(
        const GroupsPullResponse([]),
        updatedAtUtc: DateTime.utc(2026, 12, 30, 16),
      );
      expect(await db.select(db.habitGroups).get(), isEmpty);
      expect(await db.select(db.habitGroupMembers).get(), isEmpty);
      expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
      expect(await db.select(db.habitGroupLinks).get(), isEmpty);
      expect(await db.select(db.habitGroupInvites).get(), isEmpty);
    },
  );

  test(
    'pull calls gateway and exposes last-updated while cache remains offline',
    () async {
      gateway.pullResponse = sample;
      final response = await repository.pullGroups(
        devicePublicKey: 'device-key',
      );
      expect(response, sample);
      expect(gateway.requests.single.toJson(), {'key': 'device-key'});
      expect(
        await repository.getGroupById(sample.groups.single.group.id),
        isNotNull,
      );
      expect(
        await repository.watchLastUpdated().first,
        DateTime.utc(2026, 12, 30, 16),
      );

      gateway.nextError = const GroupException(
        'network_unavailable',
        'offline',
      );
      expect(
        () => repository.pullGroups(devicePublicKey: 'device-key'),
        throwsA(isA<GroupException>()),
      );
      expect(
        await repository.getGroupById(sample.groups.single.group.id),
        isNotNull,
      );
    },
  );

  test(
    'account transition can clear group cache atomically on user switch',
    () async {
      await repository.replaceSnapshot(sample, updatedAtUtc: clock.nowUtc());
      final accountRepo = CloudAccountRepository(
        database: db,
        outboxStore: OutboxStore(database: db),
        cloudMode: CloudMode.available,
      );
      await accountRepo.commitAccountTransition(
        accountState: AccountState.claimed,
        userId: 'different-user',
        nowUtc: clock.nowUtc(),
        clearGroupCache: true,
      );
      expect(await db.select(db.habitGroups).get(), isEmpty);
      expect(await db.select(db.habitGroupMembers).get(), isEmpty);
      expect((await accountRepo.readAccount())!.userId, 'different-user');
    },
  );

  test('stale pull cannot cross an account transition', () async {
    gateway.pullResponse = sample;
    gateway.pullGate = Completer<void>();
    final pull = repository.pullGroups(devicePublicKey: 'device-key');
    await Future<void>.delayed(Duration.zero);

    final accountRepo = CloudAccountRepository(
      database: db,
      outboxStore: OutboxStore(database: db),
      cloudMode: CloudMode.available,
    );
    await accountRepo.commitAccountTransition(
      accountState: AccountState.claimed,
      userId: 'different-user',
      nowUtc: clock.nowUtc(),
      clearGroupCache: true,
    );
    gateway.pullGate!.complete();
    await pull;

    expect(await db.select(db.habitGroups).get(), isEmpty);
    expect(await db.select(db.habitGroupMembers).get(), isEmpty);
    expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
    expect(await db.select(db.habitGroupLinks).get(), isEmpty);
    expect(await db.select(db.habitGroupInvites).get(), isEmpty);
    expect((await accountRepo.readAccount())!.lastGroupsPulledAt, isNull);
  });

  test('group freshness is independent from Slice 2 freshness', () async {
    await db
        .update(db.cloudAccount)
        .write(
          CloudAccountCompanion(
            lastSyncedAt: Value(clock.nowUtc().toIso8601String()),
          ),
        );
    expect(await repository.watchLastUpdated().first, isNull);

    gateway.pullResponse = sample;
    final sliceTwoFreshness =
        (await db.select(db.cloudAccount).getSingle()).lastSyncedAt;
    await repository.pullGroups(devicePublicKey: 'device-key');
    expect(await repository.watchLastUpdated().first, clock.nowUtc());
    expect(
      (await db.select(db.cloudAccount).getSingle()).lastSyncedAt,
      sliceTwoFreshness,
    );
  });

  test(
    'clear is confined to group cache and cascades all dependents',
    () async {
      await repository.replaceSnapshot(sample, updatedAtUtc: clock.nowUtc());
      await db.delete(db.habitGroups).go();
      expect(await db.select(db.habitGroupMembers).get(), isEmpty);
      expect(await db.select(db.habitGroupCheckins).get(), isEmpty);
      expect(await db.select(db.habitGroupLinks).get(), isEmpty);
      expect(await db.select(db.habitGroupInvites).get(), isEmpty);
      expect(await db.select(db.cloudAccount).get(), hasLength(1));
    },
  );
}
