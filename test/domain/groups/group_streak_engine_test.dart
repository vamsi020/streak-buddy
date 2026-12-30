import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_streak_engine.dart';
import 'package:streak_buddy/domain/models/local_date.dart';

LocalDate _d(String iso) => LocalDate.parse(iso);

HabitGroup _group({
  GroupFrequency frequency = GroupFrequency.daily,
  int? weeklyTarget,
  String id = 'group-1',
}) {
  return HabitGroup(
    id: id,
    name: 'Crew',
    sharedHabitTitle: 'Run',
    frequency: frequency,
    weeklyTarget: weeklyTarget ?? (frequency == GroupFrequency.daily ? 7 : 3),
    createdAtUtc: DateTime.utc(2026, 12, 1),
    updatedAtUtc: DateTime.utc(2026, 12, 1),
  );
}

GroupMember _member({
  required String id,
  String? userId,
  required String joinedDate,
  String? leftDate,
  GroupRole role = GroupRole.member,
  String groupId = 'group-1',
}) {
  final joined = _d(joinedDate);
  final left = leftDate == null ? null : _d(leftDate);
  return GroupMember(
    id: id,
    groupId: groupId,
    userId: userId ?? id,
    displayHandle: 'Handle-$id',
    role: role,
    joinedAtUtc: DateTime.utc(joined.year, joined.month, joined.day),
    joinedDate: joined,
    leftAtUtc: left == null
        ? null
        : DateTime.utc(left.year, left.month, left.day),
    leftDate: left,
  );
}

GroupCheckIn _checkIn(
  String userId,
  String date, {
  String groupId = 'group-1',
  DateTime? deletedAtUtc,
}) {
  final localDate = _d(date);
  return GroupCheckIn(
    groupId: groupId,
    userId: userId,
    localDate: localDate,
    updatedAtUtc: DateTime.utc(
      localDate.year,
      localDate.month,
      localDate.day,
      8,
    ),
    deletedAtUtc: deletedAtUtc,
  );
}

GroupStreakSnapshot _evaluate({
  required HabitGroup group,
  required List<GroupMember> members,
  required List<GroupCheckIn> checkIns,
  required String today,
  required String nowUtc,
}) {
  return GroupStreakEngine.evaluate(
    GroupStreakInput(
      group: group,
      members: members,
      checkIns: checkIns,
      todayLocalDate: _d(today),
      nowUtc: DateTime.parse(nowUtc).toUtc(),
    ),
  );
}

Map<String, Object?> _loadStreakFixture() {
  final content = File('test/fixtures/group_streak_vectors.json')
      .readAsStringSync();
  return jsonDecode(content) as Map<String, Object?>;
}

void main() {
  group('group_streak_vectors.json shared vectors', () {
    final fixture = _loadStreakFixture();
    final vectors = (fixture['vectors'] as List<Object?>)
        .map((raw) => raw as Map<String, Object?>)
        .toList(growable: false);

    test('fixture contains the frozen vector set', () {
      expect(vectors, isNotEmpty);
      expect(
        vectors.map((v) => v['id'] as String).toSet(),
        containsAll(<String>{
          'daily_all_complete_and_shield_earn_run',
          'daily_shield_then_reset',
          'joiner_mid_period_not_required_until_next_period',
          'weekly_target_and_open_current_week',
          'open_period_not_judged_before_utc_noon',
          'late_sync_after_noon_corrects_streak',
          'skipped_period_when_no_required_members_and_leaver',
        }),
      );
    });

    for (final vector in vectors) {
      test('vector: ${vector['id']}', () {
        final rawGroup = vector['group'] as Map<String, Object?>;
        final vectorId = vector['id'] as String;
        final groupId = 'group-$vectorId';
        final group = _group(
          id: groupId,
          frequency: GroupFrequency.parse(rawGroup['frequency'] as String),
          weeklyTarget: rawGroup['weekly_target'] as int,
        );

        final members = <GroupMember>[];
        for (final rawMember in vector['members'] as List<Object?>) {
          final map = rawMember as Map<String, Object?>;
          final id = map['id'] as String;
          members.add(
            _member(
              id: id,
              userId: id,
              joinedDate: map['joined_date'] as String,
              leftDate: map['left_date'] as String?,
              groupId: groupId,
            ),
          );
        }

        final checkIns = <GroupCheckIn>[];
        for (final rawCheckIn in vector['check_ins'] as List<Object?>) {
          final map = rawCheckIn as Map<String, Object?>;
          final userId = map['user_id'] as String;
          for (final rawDate in map['dates'] as List<Object?>) {
            checkIns.add(_checkIn(userId, rawDate as String, groupId: groupId));
          }
        }

        final snapshot = _evaluate(
          group: group,
          members: members,
          checkIns: checkIns,
          today: vector['today_local_date'] as String,
          nowUtc: vector['now_utc'] as String,
        );

        final expected = vector['expected'] as Map<String, Object?>;
        expect(
          snapshot.currentStreakPeriods,
          expected['current_streak_periods'],
          reason: '$vectorId currentStreakPeriods',
        );
        expect(
          snapshot.shieldsRemaining,
          expected['shields_remaining'],
          reason: '$vectorId shieldsRemaining',
        );
        expect(
          snapshot.earningRunPeriods,
          expected['earning_run_periods'],
          reason: '$vectorId earningRunPeriods',
        );

        final expectedPeriods = expected['periods'] as List<Object?>;
        expect(
          snapshot.periods.length,
          expectedPeriods.length,
          reason: '$vectorId period count',
        );

        for (var i = 0; i < expectedPeriods.length; i++) {
          final rawExpected = expectedPeriods[i] as Map<String, Object?>;
          final period = snapshot.periods[i];
          final label = '$vectorId period $i (${rawExpected['start']})';

          expect(
            period.periodStart,
            _d(rawExpected['start'] as String),
            reason: label,
          );
          expect(
            period.periodEnd,
            _d(rawExpected['end'] as String),
            reason: label,
          );
          expect(
            period.status.wireValue,
            rawExpected['status'],
            reason: '$label status',
          );
          expect(
            period.requiredMemberIds,
            (rawExpected['required'] as List<Object?>).cast<String>(),
            reason: '$label required',
          );
          expect(
            period.completedMemberIds,
            (rawExpected['completed'] as List<Object?>).cast<String>(),
            reason: '$label completed',
          );
          expect(
            period.shieldUsed,
            rawExpected['shield_used'],
            reason: '$label shieldUsed',
          );
          expect(
            period.shieldEarned,
            rawExpected['shield_earned'],
            reason: '$label shieldEarned',
          );
          expect(
            period.isJudged,
            rawExpected['status'] != 'open',
            reason: '$label isJudged',
          );
        }
      });
    }
  });

  group('judgment gate (12:00 UTC day after last date)', () {
    test('daily period stays open before noon, judged at noon and after', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-28')];
      final checkIns = [_checkIn('alice', '2026-12-29')];

      final before = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-30',
        nowUtc: '2026-12-30T11:59:59Z',
      );
      expect(before.periods.first.periodStart, _d('2026-12-29'));
      expect(before.periods.first.status, GroupPeriodStatus.open);
      expect(before.periods.first.requiredMemberIds, ['alice']);
      expect(before.periods.first.completedMemberIds, isEmpty);
      expect(before.currentStreakPeriods, 0);
      expect(before.shieldsRemaining, GroupLimits.startShields);
      expect(before.earningRunPeriods, 0);

      final at = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-30',
        nowUtc: '2026-12-30T12:00:00Z',
      );
      expect(at.periods.first.status, GroupPeriodStatus.completed);
      expect(at.periods.first.completedMemberIds, ['alice']);
      expect(at.currentStreakPeriods, 1);
      expect(at.earningRunPeriods, 1);

      final after = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-30',
        nowUtc: '2026-12-30T12:00:01Z',
      );
      expect(after.periods.first.status, GroupPeriodStatus.completed);
      expect(after.currentStreakPeriods, 1);
    });

    test(
      'weekly current week stays open even with check-ins meeting target',
      () {
        final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 2);
        final members = [_member(id: 'alice', joinedDate: '2026-12-20')];
        final checkIns = [
          _checkIn('alice', '2026-12-28'),
          _checkIn('alice', '2026-12-29'),
          _checkIn('alice', '2026-12-30'),
        ];

        final snapshot = _evaluate(
          group: group,
          members: members,
          checkIns: checkIns,
          today: '2026-12-30',
          nowUtc: '2026-12-30T13:00:00Z',
        );

        expect(snapshot.periods, hasLength(2));
        final priorWeek = snapshot.periods[0];
        expect(priorWeek.periodStart, _d('2026-12-21'));
        expect(priorWeek.periodEnd, _d('2026-12-27'));
        expect(priorWeek.status, GroupPeriodStatus.missedReset);
        expect(priorWeek.shieldUsed, isFalse);
        expect(snapshot.shieldsRemaining, GroupLimits.startShields);

        final currentWeek = snapshot.periods[1];
        expect(currentWeek.periodStart, _d('2026-12-28'));
        expect(currentWeek.periodEnd, _d('2027-01-03'));
        expect(currentWeek.status, GroupPeriodStatus.open);
        expect(currentWeek.requiredMemberIds, ['alice']);
        expect(currentWeek.completedMemberIds, isEmpty);
        expect(snapshot.currentStreakPeriods, 0);
        expect(snapshot.earningRunPeriods, 0);
      },
    );

    test('late sync can correct a period after it was judged', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-28')];

      final openBeforeSync = _evaluate(
        group: group,
        members: members,
        checkIns: const [],
        today: '2026-12-30',
        nowUtc: '2026-12-30T11:59:59Z',
      );
      expect(openBeforeSync.periods.first.status, GroupPeriodStatus.open);

      final judgedWithoutCheckIn = _evaluate(
        group: group,
        members: members,
        checkIns: const [],
        today: '2026-12-30',
        nowUtc: '2026-12-30T12:00:00Z',
      );
      expect(
        judgedWithoutCheckIn.periods.first.status,
        GroupPeriodStatus.missedReset,
      );
      expect(judgedWithoutCheckIn.currentStreakPeriods, 0);

      final correctedAfterLateSync = _evaluate(
        group: group,
        members: members,
        checkIns: [_checkIn('alice', '2026-12-29')],
        today: '2026-12-30',
        nowUtc: '2026-12-30T12:00:00Z',
      );
      expect(
        correctedAfterLateSync.periods.first.status,
        GroupPeriodStatus.completed,
      );
      expect(correctedAfterLateSync.currentStreakPeriods, 1);
    });
  });

  group('membership boundaries', () {
    test('leaving mid-period stops required membership after left_date', () {
      final group = _group();
      final members = [
        _member(id: 'alice', joinedDate: '2026-12-20', leftDate: '2026-12-24'),
        _member(id: 'bob', joinedDate: '2026-12-20'),
      ];
      final checkIns = [
        _checkIn('alice', '2026-12-21'),
        _checkIn('alice', '2026-12-22'),
        _checkIn('alice', '2026-12-23'),
        for (final date in [
          '2026-12-21',
          '2026-12-22',
          '2026-12-23',
          '2026-12-24',
          '2026-12-25',
        ])
          _checkIn('bob', date),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-26',
        nowUtc: '2026-12-26T13:00:00Z',
      );

      final byStart = {
        for (final period in snapshot.periods)
          period.periodStart.toIsoString(): period,
      };
      for (final date in ['2026-12-21', '2026-12-22', '2026-12-23']) {
        expect(
          byStart[date]!.status,
          GroupPeriodStatus.completed,
          reason: date,
        );
        expect(byStart[date]!.requiredMemberIds, [
          'alice',
          'bob',
        ], reason: date);
      }
      expect(
        byStart['2026-12-24']!.status,
        GroupPeriodStatus.missedShielded,
        reason: 'alice left mid-period and missed her last required day',
      );
      expect(byStart['2026-12-24']!.requiredMemberIds, ['alice', 'bob']);
      expect(byStart['2026-12-24']!.completedMemberIds, ['bob']);
      expect(byStart['2026-12-24']!.shieldUsed, isTrue);

      expect(byStart['2026-12-25']!.requiredMemberIds, [
        'bob',
      ], reason: 'alice is no longer required after left_date');
      expect(byStart['2026-12-25']!.status, GroupPeriodStatus.completed);

      expect(byStart['2026-12-26']!.status, GroupPeriodStatus.open);
      expect(byStart['2026-12-26']!.requiredMemberIds, ['bob']);
      expect(snapshot.currentStreakPeriods, 4);
      expect(snapshot.shieldsRemaining, 0);
      expect(snapshot.earningRunPeriods, 1);
    });

    test('weekly member who leaves mid-week is not required for that week', () {
      final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 1);
      final members = [
        _member(id: 'alice', joinedDate: '2026-12-13', leftDate: '2026-12-16'),
        _member(id: 'bob', joinedDate: '2026-12-13'),
      ];
      final checkIns = [
        _checkIn('alice', '2026-12-15'),
        _checkIn('bob', '2026-12-15'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      final firstWeek = snapshot.periods[0];
      expect(firstWeek.periodStart, _d('2026-12-14'));
      expect(firstWeek.periodEnd, _d('2026-12-20'));
      expect(firstWeek.requiredMemberIds, ['bob']);
      expect(firstWeek.completedMemberIds, ['bob']);
      expect(firstWeek.status, GroupPeriodStatus.completed);
      expect(snapshot.periods[1].status, GroupPeriodStatus.open);
      expect(snapshot.periods[1].requiredMemberIds, ['bob']);
    });

    test('weekly mid-week joiner is required starting the next week', () {
      final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 1);
      final members = [
        _member(id: 'alice', joinedDate: '2026-12-13'),
        _member(id: 'bob', joinedDate: '2026-12-16'),
      ];
      final checkIns = [
        _checkIn('alice', '2026-12-15'),
        _checkIn('bob', '2026-12-16'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods[0].requiredMemberIds, ['alice']);
      expect(snapshot.periods[0].completedMemberIds, ['alice']);
      expect(snapshot.periods[1].status, GroupPeriodStatus.open);
      expect(snapshot.periods[1].requiredMemberIds, ['alice', 'bob']);
    });

    test(
      'weekly member joining on first Monday is required only next week',
      () {
        final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 1);
        final members = [
          _member(id: 'alice', joinedDate: '2026-12-13'),
          _member(id: 'bob', joinedDate: '2026-12-14'),
        ];
        final checkIns = [
          _checkIn('alice', '2026-12-15'),
          _checkIn('bob', '2026-12-15'),
        ];

        final snapshot = _evaluate(
          group: group,
          members: members,
          checkIns: checkIns,
          today: '2026-12-22',
          nowUtc: '2026-12-22T13:00:00Z',
        );

        final joinWeek = snapshot.periods[0];
        expect(joinWeek.periodStart, _d('2026-12-14'));
        expect(joinWeek.periodEnd, _d('2026-12-20'));
        expect(
          joinWeek.requiredMemberIds,
          ['alice'],
          reason:
              'bob joined on the first Monday and counts from the next period',
        );
        expect(joinWeek.completedMemberIds, ['alice']);
        expect(joinWeek.status, GroupPeriodStatus.completed);

        final nextWeek = snapshot.periods[1];
        expect(nextWeek.periodStart, _d('2026-12-21'));
        expect(nextWeek.status, GroupPeriodStatus.open);
        expect(nextWeek.requiredMemberIds, ['alice', 'bob']);
      },
    );

    test('sole member joining on first Monday starts history next week', () {
      final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 1);
      final members = [_member(id: 'alice', joinedDate: '2026-12-14')];
      final checkIns = [_checkIn('alice', '2026-12-15')];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods, hasLength(1));
      expect(snapshot.periods.single.periodStart, _d('2026-12-21'));
      expect(snapshot.periods.single.periodEnd, _d('2026-12-27'));
      expect(snapshot.periods.single.status, GroupPeriodStatus.open);
      expect(snapshot.periods.single.requiredMemberIds, ['alice']);
      expect(snapshot.currentStreakPeriods, 0);
    });

    test('rejoining member adds a new required interval and keeps history', () {
      final group = _group();
      final members = [
        _member(
          id: 'alice-1',
          userId: 'alice',
          joinedDate: '2026-12-20',
          leftDate: '2026-12-22',
        ),
        _member(id: 'alice-2', userId: 'alice', joinedDate: '2026-12-23'),
      ];
      final checkIns = [
        _checkIn('alice', '2026-12-21'),
        _checkIn('alice', '2026-12-24'),
        _checkIn('alice', '2026-12-25'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-26',
        nowUtc: '2026-12-26T13:00:00Z',
      );

      final byStart = {
        for (final period in snapshot.periods)
          period.periodStart.toIsoString(): period,
      };
      expect(byStart['2026-12-21']!.requiredMemberIds, ['alice-1']);
      expect(byStart['2026-12-21']!.status, GroupPeriodStatus.completed);
      expect(byStart['2026-12-22']!.requiredMemberIds, ['alice-1']);
      expect(byStart['2026-12-22']!.status, GroupPeriodStatus.missedShielded);
      expect(byStart['2026-12-22']!.shieldUsed, isTrue);

      expect(byStart['2026-12-23']!.status, GroupPeriodStatus.skipped);
      expect(byStart['2026-12-23']!.requiredMemberIds, isEmpty);
      expect(byStart['2026-12-23']!.completedMemberIds, isEmpty);

      expect(byStart['2026-12-24']!.requiredMemberIds, ['alice-2']);
      expect(byStart['2026-12-24']!.completedMemberIds, ['alice-2']);
      expect(byStart['2026-12-24']!.status, GroupPeriodStatus.completed);
      expect(byStart['2026-12-25']!.status, GroupPeriodStatus.completed);
      expect(byStart['2026-12-26']!.status, GroupPeriodStatus.open);
      expect(byStart['2026-12-26']!.requiredMemberIds, ['alice-2']);

      expect(snapshot.currentStreakPeriods, 3);
      expect(snapshot.shieldsRemaining, 0);
      expect(snapshot.earningRunPeriods, 2);
    });

    test('empty members produces an empty snapshot with starting shields', () {
      for (final frequency in GroupFrequency.values) {
        final snapshot = _evaluate(
          group: _group(frequency: frequency),
          members: const [],
          checkIns: [_checkIn('ghost', '2026-12-21')],
          today: '2026-12-30',
          nowUtc: '2026-12-30T13:00:00Z',
        );
        expect(snapshot.currentStreakPeriods, 0);
        expect(snapshot.shieldsRemaining, GroupLimits.startShields);
        expect(snapshot.earningRunPeriods, 0);
        expect(snapshot.periods, isEmpty);
      }
    });

    test('required and completed ids are sorted ascending', () {
      final group = _group();
      final members = [
        _member(id: 'carol', joinedDate: '2026-12-20'),
        _member(id: 'alice', joinedDate: '2026-12-20'),
        _member(id: 'bob', joinedDate: '2026-12-20'),
      ];
      final checkIns = [
        _checkIn('carol', '2026-12-21'),
        _checkIn('alice', '2026-12-21'),
        _checkIn('bob', '2026-12-21'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods.first.requiredMemberIds, [
        'alice',
        'bob',
        'carol',
      ]);
      expect(snapshot.periods.first.completedMemberIds, [
        'alice',
        'bob',
        'carol',
      ]);
    });
  });

  group('shields', () {
    test(
      'shield pool caps at 3 while earn intervals still mark shield_earned',
      () {
        final group = _group();
        final members = [_member(id: 'alice', joinedDate: '2026-12-01')];
        final checkIns = <GroupCheckIn>[];
        for (
          var date = _d('2026-12-02');
          date <= _d('2026-12-29');
          date = date.addDays(1)
        ) {
          checkIns.add(_checkIn('alice', date.toIsoString()));
        }

        final snapshot = _evaluate(
          group: group,
          members: members,
          checkIns: checkIns,
          today: '2026-12-30',
          nowUtc: '2026-12-30T13:00:00Z',
        );

        expect(snapshot.currentStreakPeriods, 28);
        expect(snapshot.shieldsRemaining, GroupLimits.maxShields);
        expect(snapshot.earningRunPeriods, 0);

        final earnedPeriods = snapshot.periods
            .where((period) => period.shieldEarned)
            .map((period) => period.periodStart.toIsoString())
            .toList(growable: false);
        expect(earnedPeriods, [
          '2026-12-08',
          '2026-12-15',
          '2026-12-22',
          '2026-12-29',
        ]);
        for (final period in snapshot.periods) {
          expect(
            period.shieldEarned,
            period.status == GroupPeriodStatus.completed &&
                earnedPeriods.contains(period.periodStart.toIsoString()),
          );
        }
      },
    );

    test('misses at streak 0 never consume a shield', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-20')];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: const [],
        today: '2026-12-24',
        nowUtc: '2026-12-24T13:00:00Z',
      );

      expect(snapshot.periods, hasLength(4));
      for (final period in snapshot.periods.take(3)) {
        expect(period.status, GroupPeriodStatus.missedReset);
        expect(period.shieldUsed, isFalse);
      }
      expect(snapshot.periods.last.status, GroupPeriodStatus.open);
      expect(snapshot.currentStreakPeriods, 0);
      expect(snapshot.shieldsRemaining, GroupLimits.startShields);
      expect(snapshot.earningRunPeriods, 0);
    });

    test('shield is consumed only when streak > 0 and one is available', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-20')];
      final checkIns = [
        _checkIn('alice', '2026-12-21'),
        // Dec 22 missed with streak 1 and shield 1 -> shielded, shields 0.
        _checkIn('alice', '2026-12-23'),
        // Dec 24 missed with shields 0 -> reset without consuming.
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-25',
        nowUtc: '2026-12-25T13:00:00Z',
      );

      final byStart = {
        for (final period in snapshot.periods)
          period.periodStart.toIsoString(): period,
      };
      expect(byStart['2026-12-21']!.status, GroupPeriodStatus.completed);
      expect(byStart['2026-12-22']!.status, GroupPeriodStatus.missedShielded);
      expect(byStart['2026-12-22']!.shieldUsed, isTrue);
      expect(byStart['2026-12-23']!.status, GroupPeriodStatus.completed);
      expect(byStart['2026-12-24']!.status, GroupPeriodStatus.missedReset);
      expect(byStart['2026-12-24']!.shieldUsed, isFalse);
      expect(byStart['2026-12-25']!.status, GroupPeriodStatus.open);
      expect(snapshot.currentStreakPeriods, 0);
      expect(snapshot.shieldsRemaining, 0);
      expect(snapshot.earningRunPeriods, 0);
    });
  });

  group('weekly targets and check-in edge cases', () {
    test('weekly_target 1 is satisfied by a single check-in date', () {
      final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 1);
      final members = [_member(id: 'alice', joinedDate: '2026-12-13')];
      final checkIns = [
        _checkIn('alice', '2026-12-16'),
        _checkIn('alice', '2026-12-21'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods[0].status, GroupPeriodStatus.completed);
      expect(snapshot.periods[0].completedMemberIds, ['alice']);
      expect(snapshot.currentStreakPeriods, 1);
    });

    test('weekly_target 6 requires six distinct active dates', () {
      final group = _group(frequency: GroupFrequency.weekly, weeklyTarget: 6);
      final members = [_member(id: 'alice', joinedDate: '2026-12-13')];

      final fiveDistinctPlusNoise = [
        for (final date in [
          '2026-12-14',
          '2026-12-15',
          '2026-12-16',
          '2026-12-17',
          '2026-12-18',
          '2026-12-14', // duplicate does not add a distinct date
        ])
          _checkIn('alice', date),
        _checkIn(
          'alice',
          '2026-12-19',
          deletedAtUtc: DateTime.utc(2026, 12, 20),
        ), // tombstone does not count
      ];

      final missed = _evaluate(
        group: group,
        members: members,
        checkIns: fiveDistinctPlusNoise,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );
      expect(missed.periods[0].status, GroupPeriodStatus.missedReset);
      expect(missed.periods[0].completedMemberIds, isEmpty);

      final sixDistinct = [
        ...fiveDistinctPlusNoise,
        _checkIn('alice', '2026-12-19'),
      ];
      final completed = _evaluate(
        group: group,
        members: members,
        checkIns: sixDistinct,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );
      expect(completed.periods[0].status, GroupPeriodStatus.completed);
      expect(completed.periods[0].completedMemberIds, ['alice']);
    });

    test('daily duplicate active dates complete and joined-day check-in does not leak', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-20')];
      final checkIns = [
        _checkIn('alice', '2026-12-20'), // joined day is not a required period
        _checkIn('alice', '2026-12-21'),
        _checkIn('alice', '2026-12-21'),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods, hasLength(2));
      expect(snapshot.periods[0].periodStart, _d('2026-12-21'));
      expect(snapshot.periods[0].status, GroupPeriodStatus.completed);
      expect(snapshot.periods[0].completedMemberIds, ['alice']);
      expect(snapshot.periods[1].status, GroupPeriodStatus.open);
    });

    test('tombstoned check-in does not complete a period', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-20')];
      final checkIns = [
        _checkIn(
          'alice',
          '2026-12-21',
          deletedAtUtc: DateTime.utc(2026, 12, 21, 9),
        ),
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-22',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods[0].status, GroupPeriodStatus.missedReset);
      expect(snapshot.periods[0].completedMemberIds, isEmpty);
      expect(snapshot.shieldsRemaining, GroupLimits.startShields);
    });

    test('check-in dates after todayLocalDate are ignored', () {
      final group = _group();
      final members = [_member(id: 'alice', joinedDate: '2026-12-20')];
      final checkIns = [
        _checkIn('alice', '2026-12-22'), // after todayLocalDate below
      ];

      final snapshot = _evaluate(
        group: group,
        members: members,
        checkIns: checkIns,
        today: '2026-12-21',
        nowUtc: '2026-12-22T13:00:00Z',
      );

      expect(snapshot.periods, hasLength(1));
      expect(snapshot.periods.single.periodStart, _d('2026-12-21'));
      expect(snapshot.periods.single.status, GroupPeriodStatus.missedReset);
      expect(snapshot.periods.single.completedMemberIds, isEmpty);
    });
  });
}
