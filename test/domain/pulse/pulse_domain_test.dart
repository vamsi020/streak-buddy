import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';

Map<String, Object?> _loadFixture(String relativePath) {
  final file = File(relativePath);
  final decoded = jsonDecode(file.readAsStringSync());
  return (decoded as Map).cast<String, Object?>();
}

void main() {
  group('pulse_quota_vectors.json parity', () {
    final fixture = _loadFixture('test/fixtures/pulse_quota_vectors.json');

    test('weekKeyForLocalDate matches all fixture cases', () {
      final cases = (fixture['week_key_cases'] as List).cast<Map>();
      for (final raw in cases) {
        final name = raw['name'] as String;
        final localDate = LocalDate.parse(raw['local_date'] as String);
        final expected = raw['expected_week_key'] as String;
        expect(
          weekKeyForLocalDate(localDate).toIsoString(),
          expected,
          reason: 'week_key_case "$name"',
        );
        expect(isValidMondayWeekKey(expected), isTrue, reason: name);
      }
    });

    test('isWeekKeyPlausibleForCreatedAt matches [-14h, +14h] cases', () {
      final cases = (fixture['plausibility_cases'] as List).cast<Map>();
      for (final raw in cases) {
        final name = raw['name'] as String;
        final weekKey = raw['week_key'] as String;
        final createdAtUtc = DateTime.parse(raw['created_at_utc'] as String);
        final expected = raw['expected_plausible'] as bool;
        expect(
          isWeekKeyPlausibleForCreatedAt(weekKey, createdAtUtc),
          expected,
          reason: 'plausibility_case "$name"',
        );
      }
    });

    test('evaluateWeeklyQuota matches all fixture cases', () {
      final cases = (fixture['quota_cases'] as List).cast<Map>();
      final ts = DateTime.utc(2026, 12, 30, 9);
      for (final raw in cases) {
        final name = raw['name'] as String;
        final currentDate = LocalDate.parse(raw['current_local_date'] as String);
        final writings = <PulseWritingMetadata>[
          for (final w in (raw['writings'] as List).cast<Map>())
            PulseWritingMetadata(
              id: w['id'] as String,
              authorId: 'anon_1234',
              weekKey: w['week_key'] as String,
              createdAt: ts,
              updatedAt: ts,
              deletedAt: w['deleted_at'] == null
                  ? null
                  : DateTime.parse(w['deleted_at'] as String),
              syncState: PulseSyncState.localOnly,
            ),
        ];
        final expected = (raw['expected'] as Map).cast<String, Object?>();
        final snapshot = evaluateWeeklyQuota(writings, currentDate);
        expect(snapshot.weekKey, expected['week_key'], reason: name);
        expect(snapshot.used, expected['used'], reason: name);
        expect(snapshot.limit, expected['limit'], reason: name);
        expect(snapshot.remaining, expected['remaining'], reason: name);
        expect(snapshot.canCreate, expected['can_create'], reason: name);
        expect(snapshot.canExtend, expected['can_extend'], reason: name);
        expect(
          snapshot.activeWritingIds,
          (expected['active_writing_ids'] as List).cast<String>(),
          reason: name,
        );
      }
    });
  });

  group('pulse_taxonomy_vectors.json parity', () {
    final fixture = _loadFixture('test/fixtures/pulse_taxonomy_vectors.json');
    final topics = [
      for (final raw in (fixture['topics'] as List).cast<Map>())
        PulseTopic.fromJson(raw.cast<String, Object?>()),
    ];

    test('resolveCanonicalTopicId matches all alias/cycle/dangling cases', () {
      for (final raw in (fixture['cases'] as List).cast<Map>()) {
        final name = raw['name'] as String;
        final topicId = raw['topic_id'] as String;
        final expected = raw['expected_canonical_id'] as String?;
        expect(
          resolveCanonicalTopicId(topicId, topics),
          expected,
          reason: 'taxonomy_case "$name"',
        );
      }
    });

    test('validateTaxonomy flags cycles, self-loops, and dangling aliases', () {
      final issues = validateTaxonomy(topics);
      expect(issues, isNotEmpty);
      expect(issues.any((i) => i.contains('self_loop')), isTrue);
      expect(issues.any((i) => i.contains('dangling')), isTrue);
      expect(issues.any((i) => i.contains('cycle_a')), isTrue);

      final validOnly = topics
          .where((t) => const {'work', 'job_stress', 'office_burnout'}.contains(t.id))
          .toList();
      expect(validateTaxonomy(validOnly), isEmpty);
    });
  });

  group('pulse_aad_vectors.json parity (ADR 012)', () {
    final fixture = _loadFixture('test/fixtures/pulse_aad_vectors.json');

    test('PulseAad encodes exact frozen base64url and hex bytes', () {
      for (final raw in (fixture['vectors'] as List).cast<Map>()) {
        final writingId = raw['writing_id'] as String;
        final cipherVersion = raw['cipher_version'] as int;
        expect(
          PulseAad.encodeString(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          raw['canonical_utf8'],
        );
        expect(
          PulseAad.encodeBase64Url(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          raw['aad_base64url'],
        );
        expect(
          PulseAad.encodeHex(
            writingId: writingId,
            cipherVersion: cipherVersion,
          ),
          raw['aad_hex'],
        );
      }
    });

    test('PulseAad rejects empty, delimiter-containing, or non-positive version', () {
      expect(
        () => PulseAad.encode(writingId: '', cipherVersion: 1),
        throwsA(isA<PulseException>()),
      );
      expect(
        () => PulseAad.encode(writingId: 'bad|id', cipherVersion: 1),
        throwsA(isA<PulseException>()),
      );
      expect(
        () => PulseAad.encode(writingId: 'valid-id', cipherVersion: 0),
        throwsA(isA<PulseException>()),
      );
    });
  });

  group('Pulse wire DTOs and error codes', () {
    test('PulseErrorCode.all contains all frozen spec error codes', () {
      expect(
        PulseErrorCode.all,
        equals(<String>{
          'weekly_quota_exceeded',
          'invalid_week_key',
          'invalid_payload',
          'writing_not_found',
          'stale_revision',
          'rate_limited',
          'submission_rejected',
        }),
      );
    });

    test('PulseOutboxEntityType reserves pulse_writing_upsert/delete', () {
      expect(
        PulseOutboxEntityType.all,
        equals(<String>{'pulse_writing_upsert', 'pulse_writing_delete'}),
      );
    });

    test('pulse_push, pulse_pull, pulse_catalog, and classify DTOs round-trip', () {
      final ts = DateTime.utc(2026, 12, 30, 12, 0, 0);
      final writing = PulseWritingWire(
        id: '11111111-1111-4111-8111-111111111111',
        questionId: 'q1',
        bodyCiphertext: 'Y2lwaGVy',
        bodyNonce: 'bm9uY2U',
        cipherVersion: 1,
        weekKey: '2026-12-28',
        revision: 1,
        createdAt: ts,
        updatedAt: ts,
      );
      final pushEvent = PulsePushEvent(
        eventId: 'evt-1',
        operation: PulsePushOperation.upsert,
        writing: writing,
      );
      expect(PulsePushEvent.fromJson(pushEvent.toJson()), pushEvent);

      final pushResponse = PulsePushResponse(
        results: [
          PulsePushEventResult(
            eventId: 'evt-1',
            status: 'applied',
            revision: 1,
          ),
          PulsePushEventResult(
            eventId: 'evt-2',
            status: 'rejected',
            errorCode: PulseErrorCode.weeklyQuotaExceeded,
            message: 'Quota exceeded',
          ),
        ],
      );
      final decodedPush = PulsePushResponse.fromJson(pushResponse.toJson());
      expect(decodedPush.results.first.isApplied, isTrue);
      expect(decodedPush.results.last.isRejected, isTrue);
      expect(
        decodedPush.results.last.errorCode,
        PulseErrorCode.weeklyQuotaExceeded,
      );

      final pullResponse = PulsePullResponse(
        writings: [writing],
        cursorRev: 7,
        hasMore: false,
      );
      final decodedPull = PulsePullResponse.fromJson(pullResponse.toJson());
      expect(decodedPull.writings, [writing]);
      expect(decodedPull.cursorRev, 7);
      expect(decodedPull.hasMore, isFalse);

      final question = PulseQuestion(
        id: 'q1',
        prompt: 'What gave you calm today?',
        family: PulseQuestionFamily.selfReflection,
        defaultTopicId: 'calm',
        active: true,
        sortOrder: 1,
        version: 1,
        syncedAt: ts,
      );
      final topic = PulseTopic(
        id: 'calm',
        label: 'Calm',
        active: true,
        version: 1,
        syncedAt: ts,
      );
      final catalog = PulseCatalogResponse(
        questions: [question],
        topics: [topic],
        questionsVersion: 1,
        topicsVersion: 1,
      );
      final decodedCatalog = PulseCatalogResponse.fromJson(catalog.toJson());
      expect(decodedCatalog.questions, [question]);
      expect(decodedCatalog.topics, [topic]);

      final classifyReq = ClassifyPulseWritingRequest(
        writingId: writing.id,
        revision: 1,
        isNew: true,
        questionId: 'q1',
        weekKey: '2026-12-28',
        createdAt: ts,
        bodyText: 'Feeling steady today.',
      );
      final decodedReq = ClassifyPulseWritingRequest.fromJson(
        classifyReq.toJson(),
      );
      expect(decodedReq.writingId, writing.id);
      expect(decodedReq.bodyText, 'Feeling steady today.');

      final classifyRes = PulseClassificationResult(
        writingId: writing.id,
        revision: 1,
        topicIds: const ['calm'],
        confidence: 0.91,
        safetyStatus: PulseSafetyStatus.ok,
        classifiedAt: ts,
      );
      expect(
        PulseClassificationResult.fromJson(classifyRes.toJson()),
        classifyRes,
      );

      final crisisRes = PulseClassificationResult(
        writingId: writing.id,
        revision: 1,
        topicIds: const [],
        confidence: 1.0,
        safetyStatus: PulseSafetyStatus.crisisSupport,
        helplines: const [
          PulseHelplineResource(
            country: 'US',
            name: '988 Lifeline',
            contact: '988',
            url: 'https://988lifeline.org',
          ),
        ],
        classifiedAt: ts,
      );
      expect(PulseClassificationResult.fromJson(crisisRes.toJson()), crisisRes);
    });

    test('PulseWritingWire.fromJson rejects non-Monday week_key', () {
      final ts = DateTime.utc(2026, 12, 30, 12, 0, 0).toIso8601String();
      expect(
        () => PulseWritingWire.fromJson(<String, Object?>{
          'id': '11111111-1111-4111-8111-111111111111',
          'body_ciphertext': 'Y2lwaGVy',
          'body_nonce': 'bm9uY2U',
          'week_key': '2026-12-29', // Tuesday, not Monday
          'created_at': ts,
          'updated_at': ts,
        }),
        throwsA(
          isA<PulseException>().having(
            (e) => e.code,
            'code',
            PulseErrorCode.invalidWeekKey,
          ),
        ),
      );
    });

    test(
      'PulseQuestion.fromJson validates nullable strings and integer active',
      () {
        final ts = DateTime.utc(2026, 12, 30, 12, 0, 0).toIso8601String();
        Map<String, Object?> base() => <String, Object?>{
          'id': 'q1',
          'prompt': 'Prompt',
          'family': 'self_reflection',
          'default_topic_id': null,
          'locale': 'en',
          'active': 1,
          'sort_order': 1,
          'version': 1,
          'synced_at': ts,
        };

        expect(
          () => PulseQuestion.fromJson(base()..['default_topic_id'] = 123),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseQuestion.fromJson(base()..['locale'] = 42),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseQuestion.fromJson(base()..['active'] = 2),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseQuestion.fromJson(base()..['active'] = -1),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
      },
    );

    test(
      'PulseTopic.fromJson validates nullable strings and integer active',
      () {
        final ts = DateTime.utc(2026, 12, 30, 12, 0, 0).toIso8601String();
        Map<String, Object?> base() => <String, Object?>{
          'id': 't1',
          'label': 'Topic',
          'description': null,
          'active': 1,
          'alias_of': null,
          'version': 1,
          'synced_at': ts,
        };

        expect(
          () => PulseTopic.fromJson(base()..['description'] = true),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseTopic.fromJson(base()..['alias_of'] = 99),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
        expect(
          () => PulseTopic.fromJson(base()..['active'] = 3),
          throwsA(
            isA<PulseException>().having(
              (e) => e.code,
              'code',
              PulseErrorCode.invalidPayload,
            ),
          ),
        );
      },
    );
  });
}
