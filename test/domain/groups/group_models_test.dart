import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/groups/group_models.dart';
import 'package:streak_buddy/domain/groups/group_streak_engine.dart';
import 'package:streak_buddy/domain/groups/group_wire.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_errors.dart';

Map<String, Object?> _jsonFixture(String name) {
  final content = File('test/fixtures/$name').readAsStringSync();
  return jsonDecode(content) as Map<String, Object?>;
}

/// Replays only the *expected period statuses* in a shared vector to verify
/// canonical shield/streak accounting without duplicating G2's engine (which
/// derives required members, completion, period boundaries and judgment gates
/// from raw membership/check-in history).
void _assertCanonicalAccounting(
  Map<String, Object?> vector, {
  required int expectedStreak,
  required int expectedShields,
  required int expectedEarning,
}) {
  final expected = vector['expected'] as Map<String, Object?>;
  final periods = expected['periods'] as List<Object?>;
  final frequency = GroupFrequency.parse(
    (vector['group'] as Map<String, Object?>)['frequency'] as String,
  );
  final earnInterval = frequency == GroupFrequency.daily
      ? GroupLimits.dailyPeriodsPerShield
      : GroupLimits.weeklyPeriodsPerShield;

  var streak = 0;
  var shields = GroupLimits.startShields;
  var earningRun = 0;
  var shieldEarnedCount = 0;
  var shieldUsedCount = 0;
  var judgedCompletedOrShielded = 0;

  for (final raw in periods) {
    final period = raw as Map<String, Object?>;
    final label = '${vector['id']} ${period['start']}';
    final status = period['status'] as String;
    final shieldUsed = period['shield_used'] as bool;
    final shieldEarned = period['shield_earned'] as bool;
    if (shieldEarned) shieldEarnedCount++;
    if (shieldUsed) shieldUsedCount++;
    if (shieldEarned) expect(status, 'completed', reason: label);
    if (shieldUsed) expect(status, 'missed_shielded', reason: label);

    switch (status) {
      case 'completed':
        judgedCompletedOrShielded++;
        streak++;
        earningRun++;
        if (earningRun == earnInterval) {
          earningRun = 0;
          if (shields < GroupLimits.maxShields) shields++;
          expect(shieldEarned, isTrue, reason: 'earn interval at $label');
        } else {
          expect(shieldEarned, isFalse, reason: label);
        }
      case 'missed_shielded':
        judgedCompletedOrShielded++;
        // Shielded miss NEVER advances the streak and only consumes a shield
        // when streak > 0 and a shield is available.
        expect(streak, greaterThan(0), reason: label);
        expect(shields, greaterThan(0), reason: label);
        expect(shieldUsed, isTrue, reason: label);
        shields--;
        earningRun = 0;
      case 'missed_reset':
        expect(shieldUsed, isFalse, reason: label);
        expect(shields == 0 || streak == 0, isTrue, reason: label);
        streak = 0;
        earningRun = 0;
      case 'skipped':
      case 'open':
        expect(shieldUsed, isFalse, reason: label);
        expect(shieldEarned, isFalse, reason: label);
    }
    expect(shields, inInclusiveRange(0, GroupLimits.maxShields), reason: label);
  }

  expect(
    expected['shields_remaining'],
    math.min(
      GroupLimits.maxShields,
      GroupLimits.startShields + shieldEarnedCount - shieldUsedCount,
    ),
    reason: '${vector['id']} shield conservation',
  );
  expect(
    expected['current_streak_periods'] as int,
    lessThanOrEqualTo(judgedCompletedOrShielded),
    reason: '${vector['id']} streak cannot exceed judged positive periods',
  );
  expect(expected['current_streak_periods'], streak, reason: '${vector['id']} streak replay');
  expect(expected['earning_run_periods'], earningRun, reason: '${vector['id']} earning run');
  expect(expected['current_streak_periods'], expectedStreak, reason: '${vector['id']} canonical streak');
  expect(expected['shields_remaining'], expectedShields, reason: '${vector['id']} canonical shields');
  expect(expected['earning_run_periods'], expectedEarning, reason: '${vector['id']} canonical earning');
}

void main() {
  final wireFixture = _jsonFixture('group_rpc_wire_vectors.json');
  final streakFixture = _jsonFixture('group_streak_vectors.json');

  group('Group limits, error codes, and validation', () {
    test('constants and error codes match the frozen wire fixture', () {
      final limits = wireFixture['limits'] as Map<String, Object?>;
      expect(GroupLimits.suggestedMinMembers, limits['suggested_min_members']);
      expect(GroupLimits.maxMembers, limits['max_members']);
      expect(GroupLimits.inviteCodeLength, limits['invite_code_length']);
      expect(GroupLimits.inviteValidDays, limits['invite_valid_days']);
      expect(GroupLimits.startShields, limits['start_shields']);
      expect(GroupLimits.maxShields, limits['max_shields']);
      expect(GroupLimits.dailyPeriodsPerShield, limits['daily_periods_per_shield']);
      expect(GroupLimits.weeklyPeriodsPerShield, limits['weekly_periods_per_shield']);
      expect(
        GroupLimits.maxJoinAttemptsPerWindow,
        limits['max_join_attempts_per_window'],
      );
      expect(
        GroupLimits.joinAttemptWindowMinutes,
        limits['join_attempt_window_minutes'],
      );

      expect(
        GroupErrorCode.all,
        (wireFixture['error_codes'] as List<Object?>).toSet(),
      );
      expect(
        (wireFixture['shared_error_codes'] as List<Object?>).toSet(),
        containsAll(<String>[
          SyncErrorCode.authRequired,
          SyncErrorCode.accountMerged,
          SyncErrorCode.deviceKeyNotBound,
          SyncErrorCode.invalidPayload,
          SyncErrorCode.internalError,
        ]),
      );
      expect(GroupLimits.crockfordBase32, hasLength(32));
    });

    test('invite code vectors enforce Crockford Base32 exactly', () {
      for (final raw in wireFixture['invite_code_vectors'] as List<Object?>) {
        final vector = raw as Map<String, Object?>;
        expect(
          isValidGroupInviteCode(vector['code'] as String),
          vector['valid'],
          reason: '${vector['code']}: ${vector['reason']}',
        );
      }
    });

    test('name, shared title and weekly target bounds match SQL CHECKs', () {
      expect(isValidGroupName('Morning Crew'), isTrue);
      expect(isValidGroupName(''), isFalse);
      expect(isValidGroupName('  '), isFalse);
      expect(isValidGroupName(' padded'), isFalse);
      expect(isValidGroupName('x' * 48), isTrue);
      expect(isValidGroupName('x' * 49), isFalse);

      expect(isValidSharedHabitTitle('Morning Run'), isTrue);
      expect(isValidSharedHabitTitle('x' * 60), isTrue);
      expect(isValidSharedHabitTitle('x' * 61), isFalse);
      expect(isValidSharedHabitTitle(' padded'), isFalse);

      expect(isValidGroupWeeklyTarget(GroupFrequency.daily, 7), isTrue);
      expect(isValidGroupWeeklyTarget(GroupFrequency.daily, 6), isFalse);
      for (var target = 1; target <= 6; target++) {
        expect(isValidGroupWeeklyTarget(GroupFrequency.weekly, target), isTrue);
      }
      expect(isValidGroupWeeklyTarget(GroupFrequency.weekly, 0), isFalse);
      expect(isValidGroupWeeklyTarget(GroupFrequency.weekly, 7), isFalse);
      expect(() => GroupFrequency.parse('monthly'), throwsArgumentError);
      expect(() => GroupRole.parse('admin'), throwsArgumentError);
    });

    test('validators match PostgreSQL btrim()/char_length() parity exactly', () {
      // SQL btrim() strips only ASCII space U+0020; char_length() counts Unicode
      // code points. Every server-valid value must parse cleanly on Dart.
      expect(isValidGroupName('Morning Crew\n'), isTrue);
      expect(isValidGroupName('\u00A0Crew'), isTrue);
      expect(isValidGroupName(' Crew '), isFalse);
      expect(isValidGroupName('\tCrew'), isTrue);
      expect(isValidGroupName('🏃' * 48), isTrue);
      expect(isValidGroupName('🏃' * 49), isFalse);
      expect(isValidGroupName('x' * 47 + '\n'), isTrue);
      expect(isValidGroupName('x' * 48 + '\n'), isFalse);

      expect(isValidSharedHabitTitle('Morning Run\n'), isTrue);
      expect(isValidSharedHabitTitle(' Run '), isFalse);
      expect(isValidSharedHabitTitle('🏃' * 60), isTrue);
      expect(isValidSharedHabitTitle('🏃' * 61), isFalse);
      expect(isValidSharedHabitTitle('x' * 59 + '\n'), isTrue);
      expect(isValidSharedHabitTitle('x' * 60 + '\n'), isFalse);

      final date = LocalDate.parse('2026-12-30');
      const key = 'device-key-b64';
      final request = CreateHabitGroupRequest(
        key: key,
        name: 'Morning Crew\n',
        title: '🏃' * 60,
        frequency: GroupFrequency.daily,
        target: 7,
        habitId: 'habit-1',
        localDate: date,
      );
      expect(request.toJson()['name'], 'Morning Crew\n');
      expect(request.toJson()['title'], '🏃' * 60);

      final groupJson = HabitGroup(
        id: 'group-1',
        name: 'Morning Crew\n',
        sharedHabitTitle: '🏃' * 60,
        frequency: GroupFrequency.daily,
        weeklyTarget: 7,
        createdAtUtc: DateTime.utc(2026, 12, 20),
        updatedAtUtc: DateTime.utc(2026, 12, 20),
      ).toJson();
      expect(HabitGroupJson.fromJson(groupJson).name, 'Morning Crew\n');
      expect(HabitGroupJson.fromJson(groupJson).sharedHabitTitle, '🏃' * 60);

      expect(
        () => CreateHabitGroupRequest(
          key: key,
          name: '🏃' * 49,
          title: 'Run',
          frequency: GroupFrequency.daily,
          target: 7,
          habitId: 'habit-1',
          localDate: date,
        ),
        throwsA(isA<GroupException>()),
      );
    });
  });

  group('RPC wire contracts', () {
    test('all 8 RPCs and their parameter lists match the frozen fixture', () {
      final rpcs = wireFixture['rpcs'] as Map<String, Object?>;
      expect(GroupRpcName.all, rpcs.keys.toSet());
      expect(
        (wireFixture['isolation'] as Map<String, Object?>)['pulse_table_references'],
        0,
      );
      expect(
        (wireFixture['isolation'] as Map<String, Object?>)['sync_outbox_entity_types_added'],
        0,
      );
      expect(
        (wireFixture['isolation'] as Map<String, Object?>)['rpc_requirements'],
        isA<Map<String, Object?>>(),
      );

      final date = LocalDate.parse('2026-12-30');
      const key = 'device-key-b64';
      final requests = <GroupRpcRequest>[
        CreateHabitGroupRequest(
          key: key,
          name: 'Morning Crew',
          title: 'Morning Run',
          frequency: GroupFrequency.daily,
          target: 7,
          habitId: 'habit-1',
          localDate: date,
        ),
        JoinHabitGroupRequest(
          key: key,
          code: 'ABCD2345',
          habitId: 'habit-1',
          localDate: date,
        ),
        SetHabitGroupLinkRequest(
          key: key,
          groupId: 'group-1',
          habitId: 'habit-1',
        ),
        LeaveHabitGroupRequest(
          key: key,
          groupId: 'group-1',
          localDate: date,
        ),
        UpdateHabitGroupRequest(
          key: key,
          groupId: 'group-1',
          name: 'Morning Crew',
          title: 'Morning Run',
        ),
        CreateHabitGroupInviteRequest(key: key, groupId: 'group-1'),
        RevokeHabitGroupInviteRequest(key: key, code: 'ABCD2345'),
        GroupsPullRequest(key: key),
      ];

      expect(requests.map((r) => r.rpcName).toSet(), GroupRpcName.all);
      for (final request in requests) {
        final expectedParams =
            ((rpcs[request.rpcName] as Map<String, Object?>)['params'] as List<Object?>)
                .cast<String>();
        expect(
          request.toJson().keys.toList(),
          expectedParams,
          reason: 'Parameter mismatch for ${request.rpcName}',
        );
        expect(request.toJson()['key'], key);
      }
    });

    test('invalid RPC request payloads throw invalid_payload', () {
      const key = 'device-key-b64';
      final date = LocalDate.parse('2026-12-30');
      expect(
        () => CreateHabitGroupRequest(
          key: key,
          name: ' x',
          title: 'Run',
          frequency: GroupFrequency.daily,
          target: 7,
          habitId: 'habit-1',
          localDate: date,
        ),
        throwsA(
          isA<GroupException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
      expect(
        () => JoinHabitGroupRequest(
          key: key,
          code: 'ABCD123I',
          habitId: 'habit-1',
          localDate: date,
        ),
        throwsA(isA<GroupException>()),
      );
    });

    test('sample groups_pull snapshot round-trips strictly', () {
      final raw = wireFixture['sample_snapshot'];
      final decoded = parseGroupsPullResponse(jsonEncode(raw));
      expect(decoded.groups, hasLength(1));
      expect(decoded.toJson(), raw);

      final snapshot = decoded.groups.single;
      expect(snapshot.group.sharedHabitTitle, 'Morning Run');
      expect(snapshot.members.single.displayHandle, 'Swift-Fox-A1B2');
      expect(snapshot.members.single.isActive, isTrue);
      expect(snapshot.checkIns.single.isActive, isTrue);
      expect(snapshot.links.single.habitId, 'habit-alice-private');
      expect(snapshot.invites.single.isRevoked, isFalse);
      expect(parseGroupsPullResponse(decoded.toJson()), decoded);
    });

    test('strict codecs reject malformed dates, timestamps, and paired left fields', () {
      final raw = wireFixture['sample_snapshot'] as Map<String, Object?>;
      final groupSnapshot =
          ((raw['groups'] as List<Object?>).single as Map<String, Object?>);

      Map<String, Object?> mutateSnapshot(
        String section,
        String key,
        Object? value,
      ) {
        final current = groupSnapshot[section];
        Object? updated;
        if (current is Map<String, Object?>) {
          updated = <String, Object?>{...current, key: value};
        } else {
          final first = (current as List<Object?>).single as Map<String, Object?>;
          updated = <Object?>[<String, Object?>{...first, key: value}];
        }
        return <String, Object?>{'groups': [
          <String, Object?>{...groupSnapshot, section: updated},
        ]};
      }

      for (final bad in [
        mutateSnapshot('group', 'created_at', '2026-12-20 10:00:00'),
        mutateSnapshot('group', 'weekly_target', 9),
        mutateSnapshot('members', 'joined_date', '2026-02-30'),
        mutateSnapshot('check_ins', 'local_date', '12/24/2026'),
        mutateSnapshot('invites', 'code', 'BADCODE'),
      ]) {
        expect(
          () => GroupsPullResponse.fromJson(bad),
          throwsA(
            isA<GroupException>().having(
              (e) => e.code,
              'code',
              SyncErrorCode.invalidPayload,
            ),
          ),
        );
      }

      final member = (groupSnapshot['members'] as List<Object?>).single
          as Map<String, Object?>;
      final unpairedLeft = <String, Object?>{'groups': [
        <String, Object?>{
          ...groupSnapshot,
          'members': <String, Object?>{
            ...member,
            'left_at': '2026-12-25T10:00:00.000Z',
            'left_date': null,
          },
        },
      ]};
      expect(
        () => GroupsPullResponse.fromJson(unpairedLeft),
        throwsA(isA<GroupException>()),
      );
    });

    test('GroupException sanitizes tokens and emails in toString', () {
      const exception = GroupException(
        'rate_limited',
        'Caller eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.sig '
            'a@b.example.com exceeded 10 attempts',
      );
      expect(exception.toString(), isNot(contains('eyJhbGci')));
      expect(exception.toString(), isNot(contains('a@b.example.com')));
      expect(exception.toString(), contains('rate_limited'));
    });
  });

  group('Shared streak vectors and engine extension point', () {
    test('streak vector fixture is structurally valid and frozen for G2', () {
      final vectors = streakFixture['vectors'] as List<Object?>;
      expect(vectors, hasLength(greaterThanOrEqualTo(6)));
      final ids = <String>{};
      final allowedStatuses =
          GroupPeriodStatus.values.map((s) => s.wireValue).toSet();

      for (final raw in vectors) {
        final vector = raw as Map<String, Object?>;
        expect(ids.add(vector['id'] as String), isTrue);
        final today = LocalDate.parse(vector['today_local_date'] as String);
        final nowUtc = DateTime.parse(vector['now_utc'] as String);
        expect(nowUtc.isUtc, isTrue);

        for (final rawMember in vector['members'] as List<Object?>) {
          final member = rawMember as Map<String, Object?>;
          final joined = LocalDate.parse(member['joined_date'] as String);
          final left = member['left_date'] == null
              ? null
              : LocalDate.parse(member['left_date'] as String);
          expect(left == null || !(left < joined), isTrue);
        }
        for (final rawCheckIn in vector['check_ins'] as List<Object?>) {
          final checkIn = rawCheckIn as Map<String, Object?>;
          for (final date in checkIn['dates'] as List<Object?>) {
            expect(LocalDate.parse(date as String) > today, isFalse);
          }
        }

        final expected = vector['expected'] as Map<String, Object?>;
        expect(expected['shields_remaining'] as int, inInclusiveRange(0, 3));
        expect(expected['current_streak_periods'] as int, greaterThanOrEqualTo(0));
        expect(expected['earning_run_periods'] as int, greaterThanOrEqualTo(0));

        final periods = expected['periods'] as List<Object?>;
        expect(periods, isNotEmpty);
        LocalDate? previousEnd;
        for (final rawPeriod in periods) {
          final period = rawPeriod as Map<String, Object?>;
          final start = LocalDate.parse(period['start'] as String);
          final end = LocalDate.parse(period['end'] as String);
          expect(!(end < start), isTrue);
          expect(allowedStatuses.contains(period['status']), isTrue);
          expect(previousEnd == null || !(start < previousEnd.addDays(1)), isTrue);
          previousEnd = end;
        }
        expect((periods.last as Map<String, Object?>)['status'], 'open');
      }
    });

    test('canonical fixture expectations satisfy shield/streak accounting invariants', () {
      // Pinned (current_streak_periods, shields_remaining, earning_run_periods)
      // per vector under the canonical shield rule.
      const canonical = <String, (int, int, int)>{
        'daily_all_complete_and_shield_earn_run': (9, 2, 2),
        'daily_shield_then_reset': (1, 0, 1),
        'joiner_mid_period_not_required_until_next_period': (9, 2, 2),
        'weekly_target_and_open_current_week': (1, 0, 0),
        'open_period_not_judged_before_utc_noon': (8, 2, 1),
        'late_sync_after_noon_corrects_streak': (8, 1, 0),
        'skipped_period_when_no_required_members_and_leaver': (3, 1, 3),
      };
      final vectors = streakFixture['vectors'] as List<Object?>;
      expect(
        (vectors.map((v) => (v as Map<String, Object?>)['id'] as String).toSet()),
        canonical.keys.toSet(),
      );
      for (final raw in vectors) {
        final vector = raw as Map<String, Object?>;
        final values = canonical[vector['id'] as String]!;
        _assertCanonicalAccounting(
          vector,
          expectedStreak: values.$1,
          expectedShields: values.$2,
          expectedEarning: values.$3,
        );
      }
    });

    test('GroupStreakEngine.evaluate signature stays frozen from G1', () {
      final group = HabitGroup(
        id: 'group-1',
        name: 'Crew',
        sharedHabitTitle: 'Run',
        frequency: GroupFrequency.daily,
        weeklyTarget: 7,
        createdAtUtc: DateTime.utc(2026, 12, 20),
        updatedAtUtc: DateTime.utc(2026, 12, 20),
      );
      final input = GroupStreakInput(
        group: group,
        members: const [],
        checkIns: const [],
        todayLocalDate: LocalDate.parse('2026-12-30'),
        nowUtc: DateTime.utc(2026, 12, 30, 13),
      );
      final snapshot = GroupStreakEngine.evaluate(input);
      expect(snapshot.currentStreakPeriods, 0);
      expect(snapshot.shieldsRemaining, GroupLimits.startShields);
      expect(snapshot.earningRunPeriods, 0);
      expect(snapshot.periods, isEmpty);
    });
  });
}
