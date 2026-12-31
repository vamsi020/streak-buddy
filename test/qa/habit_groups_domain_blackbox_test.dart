import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_streak_engine.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/local_date.dart';

void main() {
  test('frozen streak vectors preserve finality, shields, joiners and late sync', () async {
    final fixture = jsonDecode(
      await File('test/fixtures/group_streak_vectors.json').readAsString(),
    ) as Map<String, Object?>;

    for (final raw in fixture['vectors']! as List<Object?>) {
      final vector = raw! as Map<String, Object?>;
      final groupJson = vector['group']! as Map<String, Object?>;
      final group = _group(groupJson);
      final members = (vector['members']! as List<Object?>).map((raw) {
        final value = raw! as Map<String, Object?>;
        return GroupMember(
          id: value['id']! as String,
          groupId: group.id,
          userId: 'user-${value['id']}',
          displayHandle: value['id']! as String,
          role: GroupRole.member,
          joinedAtUtc: DateTime.utc(2026, 1, 1),
          joinedDate: LocalDate.parse(value['joined_date']! as String),
          leftDate: value['left_date'] == null
              ? null
              : LocalDate.parse(value['left_date']! as String),
          leftAtUtc: value['left_date'] == null
              ? null
              : DateTime.utc(2026, 12, 1),
        );
      }).toList();
      final checkIns = <GroupCheckIn>[];
      for (final raw in vector['check_ins']! as List<Object?>) {
        final value = raw! as Map<String, Object?>;
        for (final date in value['dates']! as List<Object?>) {
          checkIns.add(GroupCheckIn(
            groupId: group.id,
            userId: 'user-${value['user_id']}',
            localDate: LocalDate.parse(date! as String),
            updatedAtUtc: DateTime.utc(2026, 1, 1),
          ));
        }
      }
      final snapshot = GroupStreakEngine.evaluate(GroupStreakInput(
        group: group,
        members: members,
        checkIns: checkIns,
        todayLocalDate: LocalDate.parse(vector['today_local_date']! as String),
        nowUtc: DateTime.parse(vector['now_utc']! as String),
      ));
      final expected = vector['expected']! as Map<String, Object?>;

      expect(snapshot.currentStreakPeriods, expected['current_streak_periods'],
          reason: vector['id'] as String);
      expect(snapshot.shieldsRemaining, expected['shields_remaining'],
          reason: vector['id'] as String);
      expect(snapshot.earningRunPeriods, expected['earning_run_periods'],
          reason: vector['id'] as String);
      final periods = expected['periods']! as List<Object?>;
      expect(snapshot.periods.length, periods.length, reason: vector['id'] as String);
      for (var i = 0; i < periods.length; i++) {
        final period = periods[i]! as Map<String, Object?>;
        final actual = snapshot.periods[i];
        expect(actual.periodStart.toIsoString(), period['start'], reason: '${vector['id']}[$i]');
        expect(actual.periodEnd.toIsoString(), period['end'], reason: '${vector['id']}[$i]');
        expect(actual.status.wireValue, period['status'], reason: '${vector['id']}[$i]');
        expect(actual.shieldUsed, period['shield_used'], reason: '${vector['id']}[$i]');
        expect(actual.shieldEarned, period['shield_earned'], reason: '${vector['id']}[$i]');
      }
    }
  });

  test('derived check-ins appear on link and disappear on undo tombstone', () {
    final group = _group(const {'frequency': 'daily', 'weekly_target': 7});
    final date = LocalDate(2026, 12, 30);
    final member = GroupMember(
      id: 'm1', groupId: group.id, userId: 'u1', displayHandle: 'Quiet-Fox',
      role: GroupRole.member, joinedAtUtc: DateTime.utc(2026, 12, 1),
      joinedDate: LocalDate(2026, 12, 1),
    );
    final active = GroupCheckIn(
      groupId: group.id, userId: 'u1', localDate: date,
      updatedAtUtc: DateTime.utc(2026, 12, 30),
    );
    final tombstone = GroupCheckIn(
      groupId: group.id, userId: 'u1', localDate: date,
      updatedAtUtc: DateTime.utc(2026, 12, 30, 1),
      deletedAtUtc: DateTime.utc(2026, 12, 30, 1),
    );
    final base = GroupStreakInput(
      group: group, members: [member], checkIns: [active],
      todayLocalDate: date, nowUtc: DateTime.utc(2026, 12, 31, 12),
    );
    expect(GroupStreakEngine.evaluate(base).periods.last.completedMemberIds, ['m1']);
    final undone = GroupStreakEngine.evaluate(GroupStreakInput(
      group: base.group, members: base.members, checkIns: [tombstone],
      todayLocalDate: base.todayLocalDate, nowUtc: base.nowUtc,
    ));
    expect(undone.periods.last.completedMemberIds, isEmpty);
  });

  test('public wire contracts enforce limits, codes and privacy shape', () async {
    final fixture = jsonDecode(
      await File('test/fixtures/group_rpc_wire_vectors.json').readAsString(),
    ) as Map<String, Object?>;
    expect(GroupLimits.maxMembers, 8);
    expect(GroupErrorCode.all, containsAll([
      GroupErrorCode.inviteNotFound, GroupErrorCode.inviteExpired,
      GroupErrorCode.groupFull, GroupErrorCode.habitNotLinkable,
      GroupErrorCode.notMember, GroupErrorCode.notOwner, GroupErrorCode.rateLimited,
    ]));

    for (final raw in fixture['invite_code_vectors']! as List<Object?>) {
      final vector = raw! as Map<String, Object?>;
      expect(isValidGroupInviteCode(vector['code']! as String), vector['valid'],
          reason: vector.toString());
    }
    final sample = GroupsPullResponse.fromJson(fixture['sample_snapshot']);
    final snapshot = sample.groups.single;
    expect(snapshot.links.map((e) => e.userId), everyElement(snapshot.links.single.userId));
    expect(snapshot.invites, hasLength(1));
    final publicJson = jsonEncode(snapshot.toJson()['members']);
    expect(publicJson, isNot(contains('habit_id')));
    expect(publicJson, isNot(contains('habitId')));
    expect(publicJson, isNot(contains('pulse')));
    expect(publicJson, isNot(contains('writing')));
  });

  test('single-step join emits one authoritative RPC with code and habit', () {
    final request = JoinHabitGroupRequest(
      key: 'key', code: 'ABCD2345', habitId: 'habit-private',
      localDate: LocalDate(2026, 12, 30),
    );
    expect(request.rpcName, GroupRpcName.joinHabitGroup);
    expect(request.toJson(), {
      'key': 'key', 'code': 'ABCD2345', 'habit_id': 'habit-private',
      'local_date': '2026-12-30',
    });
    expect(request.rpcName, isNot(contains('preview')));
  });

  test('personal/group isolation is explicit in response models', () {
    final group = _group(const {'frequency': 'daily', 'weekly_target': 7});
    final snapshot = GroupSnapshot(
      group: group,
      members: [GroupMember(
        id: 'm1', groupId: group.id, userId: 'u1', displayHandle: 'Calm-Owl',
        role: GroupRole.member, joinedAtUtc: DateTime.utc(2026, 12, 1),
        joinedDate: LocalDate(2026, 12, 1),
      )],
      checkIns: const [],
      links: const [],
      invites: const [],
    );
    final evaluated = GroupStreakEngine.evaluate(GroupStreakInput(
      group: group, members: snapshot.members, checkIns: snapshot.checkIns,
      todayLocalDate: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 31, 12),
    ));
    expect(evaluated.currentStreakPeriods, 0);
    expect(snapshot.toJson(), isNot(contains('habit_title')));
    expect(snapshot.toJson().toString(), isNot(contains('pulse_writings')));
  });
}

HabitGroup _group(Map<String, Object?> value) => HabitGroup(
  id: 'group-1',
  name: 'QA Crew',
  sharedHabitTitle: 'Move together',
  frequency: GroupFrequency.parse(value['frequency']! as String),
  weeklyTarget: value['weekly_target']! as int,
  createdAtUtc: DateTime.utc(2026, 1, 1),
  updatedAtUtc: DateTime.utc(2026, 1, 1),
);
