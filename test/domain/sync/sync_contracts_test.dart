import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/habit_models.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 27, 10, 0, 0);
  final t1 = DateTime.utc(2026, 12, 27, 11, 30, 0);
  final t2 = DateTime.utc(2026, 12, 27, 12, 45, 0);

  group('Sync enums', () {
    test('SyncEntityType wire values and parsing round-trip', () {
      const expected = <SyncEntityType, String>{
        SyncEntityType.habit: 'habit',
        SyncEntityType.habitPausePeriod: 'habit_pause_period',
        SyncEntityType.checkIn: 'check_in',
        SyncEntityType.shieldUsage: 'shield_usage',
        SyncEntityType.badgeUnlock: 'badge_unlock',
        SyncEntityType.profile: 'profile',
      };
      for (final entry in expected.entries) {
        expect(entry.key.wireValue, entry.value);
        expect(SyncEntityType.parse(entry.value), entry.key);
      }
      expect(
        () => SyncEntityType.parse('photo_proof'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.unsupportedEntity,
          ),
        ),
      );
    });

    test('SyncOperation, AccountState, and VisibilityTier round-trip', () {
      expect(SyncOperation.parse('upsert'), SyncOperation.upsert);
      expect(SyncOperation.parse('delete'), SyncOperation.delete);
      expect(
        () => SyncOperation.parse('patch'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidOperation,
          ),
        ),
      );

      expect(AccountState.parse('local_only'), AccountState.localOnly);
      expect(
        AccountState.parse('anonymous_cloud'),
        AccountState.anonymousCloud,
      );
      expect(AccountState.parse('claimed'), AccountState.claimed);
      expect(
        () => AccountState.parse('unknown'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );

      expect(VisibilityTier.parse('anonymous'), VisibilityTier.anonymous);
      expect(VisibilityTier.parse('public'), VisibilityTier.public);
      expect(
        () => VisibilityTier.parse('friends'),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('Outbox wire codecs', () {
    test('round-trips all 6 entity payloads with exact snake_case keys', () {
      final events = <OutboxWireEvent>[
        OutboxWireEvent(
          eventId: 'evt-habit',
          entityType: SyncEntityType.habit,
          entityId: 'habit-1',
          operation: SyncOperation.upsert,
          createdAt: t0,
          payload: HabitWirePayload(
            id: 'habit-1',
            title: 'Morning Run',
            description: '5km easy pace',
            iconKey: 'run',
            colorKey: 'ember',
            frequencyType: 'weekly',
            targetDaysPerWeek: 4,
            restDaysPerWeek: 3,
            initialShields: 1,
            shieldsRemaining: 2,
            createdAt: t0,
            updatedAt: t1,
            archivedAt: null,
            deletedAt: null,
          ),
        ),
        OutboxWireEvent(
          eventId: 'evt-pause',
          entityType: SyncEntityType.habitPausePeriod,
          entityId: 'pause-1',
          operation: SyncOperation.upsert,
          createdAt: t0,
          payload: HabitPausePeriodWirePayload(
            id: 'pause-1',
            habitId: 'habit-1',
            startDate: LocalDate(2026, 12, 20),
            endDate: LocalDate(2026, 12, 25),
            startedAt: t0,
            endedAt: t1,
            createdAt: t0,
          ),
        ),
        OutboxWireEvent(
          eventId: 'evt-checkin',
          entityType: SyncEntityType.checkIn,
          entityId: 'ci-1',
          operation: SyncOperation.upsert,
          createdAt: t1,
          payload: CheckInWirePayload(
            id: 'ci-1',
            habitId: 'habit-1',
            localDate: LocalDate(2026, 12, 27),
            note: 'Felt great',
            createdAt: t0,
            updatedAt: t1,
            deletedAt: null,
          ),
        ),
        OutboxWireEvent(
          eventId: 'evt-shield',
          entityType: SyncEntityType.shieldUsage,
          entityId: 'su-1',
          operation: SyncOperation.upsert,
          createdAt: t1,
          payload: ShieldUsageWirePayload(
            id: 'su-1',
            habitId: 'habit-1',
            coveredDate: LocalDate(2026, 12, 26),
            reason: 'missed_day',
            createdAt: t1,
          ),
        ),
        OutboxWireEvent(
          eventId: 'evt-badge',
          entityType: SyncEntityType.badgeUnlock,
          entityId: 'first_checkin',
          operation: SyncOperation.upsert,
          createdAt: t1,
          payload: BadgeUnlockWirePayload(
            badgeId: 'first_checkin',
            habitId: 'habit-1',
            unlockedAt: t1,
          ),
        ),
        OutboxWireEvent(
          eventId: 'evt-profile',
          entityType: SyncEntityType.profile,
          entityId: 'user-1',
          operation: SyncOperation.upsert,
          createdAt: t2,
          payload: ProfileWirePayload(
            visibilityTier: VisibilityTier.public,
            updatedAt: t2,
          ),
        ),
      ];

      for (final event in events) {
        final json = event.toJson();
        final decoded = parseOutboxEvent(json);
        expect(decoded, event);
      }

      // Check Slice 1 snapshot key sets explicitly.
      expect(events[0].toJson()['payload'], isA<Map<String, Object?>>());
      expect(
        (events[0].toJson()['payload'] as Map<String, Object?>).keys.toSet(),
        <String>{
          'id',
          'title',
          'description',
          'icon_key',
          'color_key',
          'frequency_type',
          'target_days_per_week',
          'rest_days_per_week',
          'initial_shields',
          'shields_remaining',
          'created_at',
          'updated_at',
          'archived_at',
          'deleted_at',
          'habit_kind',
        },
      );
      expect(
        (events[1].toJson()['payload'] as Map<String, Object?>).keys.toSet(),
        <String>{
          'id',
          'habit_id',
          'start_date',
          'end_date',
          'started_at',
          'ended_at',
          'created_at',
        },
      );
      expect(
        (events[3].toJson()['payload'] as Map<String, Object?>).keys.toSet(),
        <String>{
          'id',
          'habit_id',
          'covered_date',
          'reason',
          'created_at',
        },
      );
      expect(
        (events[5].toJson()['payload'] as Map<String, Object?>).keys.toSet(),
        <String>{'visibility_tier', 'updated_at'},
      );
    });

    test('habit_kind defaults to standard and round-trips reflection', () {
      final baseJson = <String, Object?>{
        'id': 'habit-kind-1',
        'title': 'Reflect',
        'description': null,
        'icon_key': 'journal',
        'color_key': 'violet',
        'frequency_type': 'daily',
        'target_days_per_week': 7,
        'rest_days_per_week': 0,
        'initial_shields': 1,
        'shields_remaining': 1,
        'created_at': t0.toIso8601String(),
        'updated_at': t1.toIso8601String(),
        'archived_at': null,
        'deleted_at': null,
      };

      final absent =
          decodeOutboxPayload(SyncEntityType.habit, baseJson)
              as HabitWirePayload;
      expect(absent.habitKind, HabitKind.standard);
      expect(absent.toJson()['habit_kind'], 'standard');

      final standard =
          decodeOutboxPayload(SyncEntityType.habit, <String, Object?>{
                ...baseJson,
                'habit_kind': 'standard',
              })
              as HabitWirePayload;
      expect(standard.habitKind, HabitKind.standard);

      final reflection =
          decodeOutboxPayload(SyncEntityType.habit, <String, Object?>{
                ...baseJson,
                'habit_kind': 'reflection',
              })
              as HabitWirePayload;
      expect(reflection.habitKind, HabitKind.reflection);
      expect(reflection.toJson()['habit_kind'], 'reflection');

      final roundTrip =
          decodeOutboxPayload(SyncEntityType.habit, reflection.toJson())
              as HabitWirePayload;
      expect(roundTrip, reflection);
    });

    test('habit_kind rejects invalid values and non-string types safely', () {
      final baseJson = <String, Object?>{
        'id': 'habit-kind-bad',
        'title': 'Reflect',
        'description': null,
        'icon_key': 'journal',
        'color_key': 'violet',
        'frequency_type': 'daily',
        'target_days_per_week': 7,
        'rest_days_per_week': 0,
        'initial_shields': 1,
        'shields_remaining': 1,
        'created_at': t0.toIso8601String(),
        'updated_at': t1.toIso8601String(),
        'archived_at': null,
        'deleted_at': null,
      };

      for (final invalid in <Object?>['mindfulness', '', 1, true]) {
        expect(
          () => decodeOutboxPayload(SyncEntityType.habit, <String, Object?>{
            ...baseJson,
            'habit_kind': invalid,
          }),
          throwsA(
            isA<SyncException>().having(
              (e) => e.code,
              'code',
              SyncErrorCode.invalidPayload,
            ),
          ),
          reason: 'habit_kind=$invalid',
        );
      }
    });

    test('reads optional deleted_at on pause and shield server snapshots', () {
      final pause = decodeOutboxPayload(
        SyncEntityType.habitPausePeriod,
        <String, Object?>{
          'id': 'pause-1',
          'habit_id': 'habit-1',
          'start_date': '2026-12-20',
          'end_date': null,
          'started_at': t0.toIso8601String(),
          'ended_at': null,
          'created_at': t0.toIso8601String(),
          'deleted_at': t2.toIso8601String(),
        },
      ) as HabitPausePeriodWirePayload;
      expect(pause.deletedAt, t2);
      expect(pause.toJson()['deleted_at'], t2.toIso8601String());

      final shield = decodeOutboxPayload(
        SyncEntityType.shieldUsage,
        <String, Object?>{
          'id': 'su-1',
          'habit_id': 'habit-1',
          'covered_date': '2026-12-26',
          'reason': 'missed_day',
          'created_at': t1.toIso8601String(),
          'deleted_at': t2.toIso8601String(),
        },
      ) as ShieldUsageWirePayload;
      expect(shield.deletedAt, t2);
      expect(shield.toJson()['deleted_at'], t2.toIso8601String());
    });

    test('ignores unknown fields for forward compatibility', () {
      final decoded = parseOutboxEvent(<String, Object?>{
        'event_id': 'evt-1',
        'entity_type': 'profile',
        'entity_id': 'user-1',
        'operation': 'upsert',
        'created_at': t0.toIso8601String(),
        'future_envelope_field': 'ignored',
        'payload': <String, Object?>{
          'visibility_tier': 'public',
          'updated_at': t1.toIso8601String(),
          'future_payload_field': <String, Object?>{'nested': true},
        },
      });
      expect(decoded.entityType, SyncEntityType.profile);
      final payload = decoded.payload as ProfileWirePayload;
      expect(payload.visibilityTier, VisibilityTier.public);
      expect(payload.updatedAt, t1);
    });

    test('rejects unknown entity_type with unsupported_entity', () {
      expect(
        () => parseOutboxEvent(<String, Object?>{
          'event_id': 'evt-bad',
          'entity_type': 'unknown_future_table',
          'entity_id': 'x',
          'operation': 'upsert',
          'created_at': t0.toIso8601String(),
          'payload': <String, Object?>{},
        }),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.unsupportedEntity,
          ),
        ),
      );
    });

    test('rejects missing or non-UTC timestamps with invalid_payload', () {
      expect(
        () => decodeOutboxPayload(SyncEntityType.profile, <String, Object?>{
          'visibility_tier': 'anonymous',
          'updated_at': '2026-12-27 10:00:00',
        }),
        throwsA(
          isA<SyncException>().having(
            (e) => e.code,
            'code',
            SyncErrorCode.invalidPayload,
          ),
        ),
      );
    });
  });

  group('Error model and sanitization', () {
    test('exposes all 25 frozen machine error codes', () {
      expect(SyncErrorCode.all, hasLength(25));
      expect(
        SyncErrorCode.all,
        containsAll(<String>{
          'cloud_unavailable',
          'network_unavailable',
          'auth_required',
          'session_expired',
          'device_key_not_bound',
          'account_merged',
          'invalid_payload',
          'unsupported_entity',
          'ownership_violation',
          'idempotency_key_conflict',
          'signature_invalid',
          'signature_expired',
          'confirmation_required',
          'sync_paused',
          'invalid_operation',
          'batch_too_large',
          'invalid_batch',
          'device_key_already_bound',
          'identity_derivation_mismatch',
          'noncanonical_payload',
          'source_proof_invalid',
          'token_missing',
          'invalid_token',
          'invalid_scope',
          'internal_error',
        }),
      );
    });

    test('toString redacts JWTs, Bearer tokens, emails, and long secrets', () {
      const fakeJwt = 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjMifQ.signaturePart';
      const fakeSeed = 'AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8';
      final err = AuthException(
        SyncErrorCode.invalidToken,
        'Failed for user@example.com with Bearer secretToken123 and $fakeJwt '
        'seed=$fakeSeed',
      );
      final text = err.toString();
      expect(text, isNot(contains('user@example.com')));
      expect(text, isNot(contains('secretToken123')));
      expect(text, isNot(contains(fakeJwt)));
      expect(text, isNot(contains(fakeSeed)));
      expect(text, contains(SyncErrorCode.invalidToken));

      const unavailable = CloudUnavailableException();
      expect(unavailable.code, SyncErrorCode.cloudUnavailable);
      expect(unavailable.toString(), contains('CloudUnavailableException'));
    });
  });

  group('SyncMergeRules contract stub', () {
    test('all frozen signatures exist and return MergeResult', () {
      final habit = HabitWirePayload(
        id: 'h1',
        title: 'Run',
        iconKey: 'run',
        colorKey: 'ember',
        frequencyType: 'daily',
        targetDaysPerWeek: 7,
        restDaysPerWeek: 0,
        initialShields: 1,
        shieldsRemaining: 1,
        createdAt: t0,
        updatedAt: t0,
      );
      final pause = HabitPausePeriodWirePayload(
        id: 'p1',
        habitId: 'h1',
        startDate: LocalDate(2026, 12, 20),
        startedAt: t0,
        createdAt: t0,
      );
      final checkIn = CheckInWirePayload(
        id: 'c1',
        habitId: 'h1',
        localDate: LocalDate(2026, 12, 27),
        createdAt: t0,
        updatedAt: t0,
      );
      final shield = ShieldUsageWirePayload(
        id: 's1',
        habitId: 'h1',
        coveredDate: LocalDate(2026, 12, 26),
        reason: 'missed_day',
        createdAt: t0,
      );
      final badge = BadgeUnlockWirePayload(
        badgeId: 'first_checkin',
        unlockedAt: t0,
      );
      final profile = ProfileWirePayload(
        visibilityTier: VisibilityTier.anonymous,
        updatedAt: t0,
      );

      expect(
        SyncMergeRules.mergeHabit(
          local: null,
          incoming: habit,
          operation: SyncOperation.upsert,
          eventCreatedAt: t0,
        ).canonical,
        habit,
      );
      expect(
        SyncMergeRules.mergePausePeriod(local: null, incoming: pause).canonical,
        pause,
      );
      expect(
        SyncMergeRules.mergeCheckIn(
          local: null,
          incoming: checkIn,
          operation: SyncOperation.upsert,
          eventCreatedAt: t0,
        ).canonical,
        checkIn,
      );
      expect(
        SyncMergeRules.mergeShieldUsage(
          local: null,
          incoming: shield,
          operation: SyncOperation.upsert,
          eventCreatedAt: t0,
        ).canonical,
        shield,
      );
      expect(
        SyncMergeRules.mergeBadgeUnlock(local: null, incoming: badge).canonical,
        badge,
      );
      expect(
        SyncMergeRules.applyProfileTier(
          local: null,
          incoming: profile,
        ).canonical,
        profile,
      );
    });
  });
}
