import 'dart:convert';
import 'dart:io';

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

    test('G1 freezes the GroupStreakEngine.evaluate signature for G2', () {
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
      expect(
        () => GroupStreakEngine.evaluate(input),
        throwsA(isA<UnimplementedError>().having(
          (e) => e.toString(),
          'message',
          contains('G2'),
        )),
      );
    });
  });
}
