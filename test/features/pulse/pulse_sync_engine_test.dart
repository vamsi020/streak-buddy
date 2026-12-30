import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/config/supabase_config.dart';
import 'package:streak_buddy/core/crypto/identity_service.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_remote_gateway.dart';
import 'package:streak_buddy/features/pulse/data/pulse_sync_engine.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

void main() {
  late AppDatabase db;
  late InMemoryPulseKeyStore pulseKeyStore;
  late InMemorySecureKeyStore identityKeyStore;
  late PulseEncryptionService encryption;
  late IdentityService identityService;
  late FakeLocalDateClock clock;
  late PulseWritingRepository writingRepo;
  late PulseCatalogRepository catalogRepo;
  late FakePulseRemoteGateway gateway;
  late List<PulseClassificationResult> crisisEvents;
  late bool holdPushes;

  PulseSyncEngine createEngine({CloudMode cloudMode = CloudMode.available}) {
    return PulseSyncEngine(
      database: db,
      gateway: gateway,
      catalogRepository: catalogRepo,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      identityService: identityService,
      clock: clock,
      cloudMode: cloudMode,
      shouldHoldPushes: () => holdPushes,
      onCrisisSupport: crisisEvents.add,
      random: Random(0),
    );
  }

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    pulseKeyStore = InMemoryPulseKeyStore();
    identityKeyStore = InMemorySecureKeyStore();
    encryption = PulseEncryptionService();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    identityService = IdentityService(
      database: db,
      keyStore: identityKeyStore,
      clock: clock,
    );
    // Active cloud account: _runSyncCycle is zero-network for absent/local_only
    // accounts, so engine tests seed an active claimed account.
    await db
        .into(db.cloudAccount)
        .insert(
          CloudAccountCompanion.insert(
            id: const Value('local'),
            userId: const Value('user-cloud'),
            accountState: const Value('claimed'),
            createdAt: clock.nowUtc().toIso8601String(),
            updatedAt: clock.nowUtc().toIso8601String(),
          ),
        );
    writingRepo = PulseWritingRepository(
      database: db,
      keyStore: pulseKeyStore,
      encryptionService: encryption,
      clock: clock,
    );
    catalogRepo = PulseCatalogRepository(
      database: db,
      assetLoader: (_) async => jsonEncode(<String, Object?>{
        'questions': <Object?>[],
        'topics': <Object?>[],
        'questions_version': 0,
        'topics_version': 0,
      }),
    );
    gateway = FakePulseRemoteGateway();
    crisisEvents = <PulseClassificationResult>[];
    holdPushes = false;
  });

  tearDown(() async {
    await db.close();
  });

  test(
    'drains pulse outbox in created_at order and leaves Slice 2 rows untouched',
    () async {
      // Insert a Slice 2 habit outbox row that must never be touched.
      await db
          .into(db.syncOutbox)
          .insert(
            SyncOutboxCompanion.insert(
              id: 'slice2-event-1',
              entityType: 'habit',
              entityId: 'habit-1',
              operation: 'upsert',
              payloadJson: jsonEncode(<String, Object?>{'id': 'habit-1'}),
              createdAt: DateTime.utc(2026, 12, 30, 9, 0).toIso8601String(),
            ),
          );

      final w1 = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'First writing',
      );
      clock.setNowUtc(DateTime.utc(2026, 12, 30, 10, 5));
      final w2 = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Second writing',
      );

      final pushedIds = <String>[];
      gateway.onPush = (deviceKey, events) {
        for (final event in events) {
          pushedIds.add(event.writing.id);
        }
        return PulsePushResponse(
          results: [
            for (final event in events)
              PulsePushEventResult(
                eventId: event.eventId,
                status: 'applied',
                revision: 1,
              ),
          ],
        );
      };

      final engine = createEngine();
      final result = await engine.syncNow();

      expect(result.succeeded, isTrue);
      expect(result.pushed, 2);
      expect(pushedIds, [w1.metadata.id, w2.metadata.id]);

      // Local writings updated to revision 1 and synced.
      final row1 = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      final row2 = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w2.metadata.id))).getSingle();
      expect(row1.revision, 1);
      expect(row1.syncState, PulseSyncState.synced.wireValue);
      expect(row2.revision, 1);
      expect(row2.syncState, PulseSyncState.synced.wireValue);

      // Slice 2 outbox row untouched; pulse outbox rows cleared.
      final remainingOutbox = await db.select(db.syncOutbox).get();
      expect(remainingOutbox.map((r) => r.id), ['slice2-event-1']);
    },
  );

  test(
    'weekly_quota_exceeded keeps writing as local_only and removes outbox event',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Fourth writing on another device',
      );

      gateway.onPush = (deviceKey, events) => PulsePushResponse(
        results: [
          PulsePushEventResult(
            eventId: events.single.eventId,
            status: 'rejected',
            errorCode: PulseErrorCode.weeklyQuotaExceeded,
            message: 'Weekly quota exceeded.',
          ),
        ],
      );

      final engine = createEngine();
      final result = await engine.syncNow();

      expect(result.succeeded, isTrue);
      expect(result.pushed, 0);
      expect(result.quotaRejected, 1);

      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.syncState, PulseSyncState.localOnly.wireValue);
      expect(row.revision, 0);

      // No infinite retry loop: outbox event is removed.
      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, isEmpty);

      // Writing plaintext is still recoverable on device.
      final decrypted = await writingRepo.getDecryptedWriting(w.metadata.id);
      expect(decrypted?.plaintext, 'Fourth writing on another device');
    },
  );

  test(
    'invalid_week_key dead-letters outbox row and marks local writing error',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Bad week key test',
      );

      gateway.onPush = (deviceKey, events) => PulsePushResponse(
        results: [
          PulsePushEventResult(
            eventId: events.single.eventId,
            status: 'rejected',
            errorCode: PulseErrorCode.invalidWeekKey,
            message: 'Invalid week_key.',
          ),
        ],
      );

      final engine = createEngine();
      final result = await engine.syncNow();

      expect(result.deadLettered, 1);
      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.syncState, PulseSyncState.error.wireValue);

      final outboxRow = await db.select(db.syncOutbox).getSingle();
      expect(outboxRow.deadAt, isNotNull);
      expect(outboxRow.lastError, PulseErrorCode.invalidWeekKey);
    },
  );

  test(
    'shouldHoldPushes skips push cleanly without touching outbox or sync_state',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Held during key conflict',
      );
      holdPushes = true;

      final engine = createEngine();
      final result = await engine.syncNow();

      expect(result.succeeded, isTrue);
      expect(result.pushHeld, isTrue);
      expect(gateway.calls.where((c) => c.method == 'pulsePush'), isEmpty);

      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.syncState, PulseSyncState.pending.wireValue);

      final outboxRows = await db.select(db.syncOutbox).get();
      expect(outboxRows, hasLength(1));
      expect(outboxRows.single.deadAt, isNull);
      expect(outboxRows.single.attempts, 0);
    },
  );

  test(
    'transient network failure schedules exponential backoff and retries later',
    () async {
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Retry me after network recovers',
      );

      gateway.nextPushError = const SocketException('offline');
      final engine = createEngine();
      final failed = await engine.syncNow();

      expect(failed.succeeded, isFalse);
      expect(failed.errorCode, SyncErrorCode.networkUnavailable);

      final backedOff = await db.select(db.syncOutbox).getSingle();
      expect(backedOff.deadAt, isNull);
      expect(backedOff.attempts, 1);
      expect(backedOff.nextAttemptAt, isNotNull);

      // Immediate retry before backoff expires skips the row.
      final skipped = await engine.syncNow();
      expect(skipped.pushed, 0);
      expect(gateway.calls.where((c) => c.method == 'pulsePush'), hasLength(1));

      // After backoff elapses, row drains cleanly.
      clock.setNowUtc(DateTime.parse(backedOff.nextAttemptAt!).toUtc());
      final recovered = await engine.syncNow();
      expect(recovered.succeeded, isTrue);
      expect(recovered.pushed, 1);
      expect(await db.select(db.syncOutbox).get(), isEmpty);
    },
  );

  test(
    'pulse_pull applies remote writings and tombstones, protects pending local rows, advances cursor, and resetPulseCursor resets to 0',
    () async {
      final pendingLocal = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Local pending edit',
      );
      holdPushes = true;

      final remoteCreatedAt = DateTime.utc(2026, 12, 29, 12, 0);
      final remoteUpdatedAt = DateTime.utc(2026, 12, 30, 12, 0);
      final dek = (await pulseKeyStore.readDekBytes())!;
      final remoteEnc = await encryption.encryptWritingBody(
        dekBytes: dek,
        writingId: 'remote-writing-1',
        plaintext: 'Remote synced body',
      );

      gateway.onPull = (deviceKey, sinceRev, limit) {
        expect(sinceRev, 0);
        return PulsePullResponse(
          writings: [
            // Attempt to overwrite pending local row -> must be skipped!
            PulseWritingWire(
              id: pendingLocal.metadata.id,
              authorId: 'user-cloud',
              bodyCiphertext: remoteEnc.bodyCiphertext,
              bodyNonce: remoteEnc.bodyNonce,
              cipherVersion: 1,
              weekKey: '2026-12-28',
              revision: 5,
              createdAt: remoteCreatedAt,
              updatedAt: remoteUpdatedAt,
              serverRev: 10,
            ),
            // New remote writing -> must be inserted.
            PulseWritingWire(
              id: 'remote-writing-1',
              authorId: 'user-cloud',
              bodyCiphertext: remoteEnc.bodyCiphertext,
              bodyNonce: remoteEnc.bodyNonce,
              cipherVersion: 1,
              weekKey: '2026-12-28',
              revision: 2,
              createdAt: remoteCreatedAt,
              updatedAt: remoteUpdatedAt,
              serverRev: 11,
            ),
            // Remote tombstone -> must be inserted with deleted_at.
            PulseWritingWire(
              id: 'remote-tombstone-1',
              authorId: 'user-cloud',
              bodyCiphertext: remoteEnc.bodyCiphertext,
              bodyNonce: remoteEnc.bodyNonce,
              cipherVersion: 1,
              weekKey: '2026-12-28',
              revision: 3,
              createdAt: remoteCreatedAt,
              updatedAt: remoteUpdatedAt,
              deletedAt: remoteUpdatedAt,
              serverRev: 12,
            ),
          ],
          cursorRev: 12,
          hasMore: false,
        );
      };

      // Pulling remote rows must never record a local reflection activity date.
      expect(
        await writingRepo.getReflectionActivityDates(),
        [LocalDate(2026, 12, 30)],
      );
      clock.setToday(
        LocalDate(2026, 12, 31),
        nowUtc: DateTime.utc(2026, 12, 31, 12, 0),
      );

      final engine = createEngine();
      final result = await engine.syncNow();
      expect(result.succeeded, isTrue);
      expect(result.pulled, 2);
      expect(
        await writingRepo.getReflectionActivityDates(),
        [LocalDate(2026, 12, 30)],
      );

      // Pending local row untouched.
      final localRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(pendingLocal.metadata.id))).getSingle();
      expect(localRow.syncState, PulseSyncState.pending.wireValue);
      expect(localRow.revision, 0);

      // Remote writing inserted and decryptable.
      final pulledRow = await writingRepo.getDecryptedWriting(
        'remote-writing-1',
      );
      expect(pulledRow?.plaintext, 'Remote synced body');
      expect(pulledRow?.metadata.revision, 2);
      expect(pulledRow?.metadata.syncState, PulseSyncState.synced);

      // Remote tombstone preserved.
      final tombstoneRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals('remote-tombstone-1'))).getSingle();
      expect(tombstoneRow.deletedAt, isNotNull);

      // Cursor advanced to 12.
      final accountAfterPull = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountAfterPull.lastPulseRev, 12);

      // resetPulseCursor resets to 0.
      await engine.resetPulseCursor();
      final accountAfterReset = await (db.select(
        db.cloudAccount,
      )..where((t) => t.id.equals('local'))).getSingle();
      expect(accountAfterReset.lastPulseRev, 0);
    },
  );

  test(
    'catalog refresh upserts pulse_questions and pulse_topics incrementally',
    () async {
      final syncedAt = DateTime.utc(2026, 12, 30, 10, 0);
      gateway.onCatalog = (qSince, tSince) {
        expect(qSince, 0);
        expect(tSince, 0);
        return PulseCatalogResponse(
          topics: [
            PulseTopic(
              id: 'topic-focus',
              label: 'Focus & Rest',
              active: true,
              version: 2,
              syncedAt: syncedAt,
            ),
          ],
          questions: [
            PulseQuestion(
              id: 'q-focus-1',
              prompt: 'What gave you calm today?',
              family: PulseQuestionFamily.selfReflection,
              defaultTopicId: 'topic-focus',
              active: true,
              sortOrder: 1,
              version: 3,
              syncedAt: syncedAt,
            ),
          ],
          questionsVersion: 3,
          topicsVersion: 2,
        );
      };

      final engine = createEngine();
      final result = await engine.syncNow();
      expect(result.succeeded, isTrue);
      expect(result.catalogUpdated, isTrue);

      expect(await catalogRepo.maxQuestionsVersion(), 3);
      expect(await catalogRepo.maxTopicsVersion(), 2);
      expect((await catalogRepo.getActiveTopics()).single.id, 'topic-focus');
      expect((await catalogRepo.getActiveQuestions()).single.id, 'q-focus-1');
    },
  );

  test(
    'classification ok saves topic_ids and sets classified_revision (no reclassify loop)',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Deep focus on work and meaningful rest.',
      );

      var classifyCalls = 0;
      gateway.onClassify = (envelope) async {
        classifyCalls++;
        final verified = await identityService.verifyCanonicalPayload(envelope);
        expect(verified, isTrue);
        final decoded = jsonDecode(envelope.payloadUtf8) as Map;
        expect(decoded['purpose'], 'pulse_classify');
        expect(decoded['writing_id'], w.metadata.id);
        expect(decoded['revision'], 1);
        expect(decoded['is_new'], isTrue);
        expect(decoded['body_text'], 'Deep focus on work and meaningful rest.');
        return PulseClassificationResult(
          writingId: w.metadata.id,
          revision: 1,
          topicIds: const <String>['work-purpose', 'rest'],
          confidence: 0.92,
          safetyStatus: PulseSafetyStatus.ok,
          classifiedAt: DateTime.utc(2026, 12, 30, 10, 1),
        );
      };

      final engine = createEngine();
      final first = await engine.syncNow();
      expect(first.classified, 1);
      expect(classifyCalls, 1);

      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.classifiedRevision, 1);
      expect(jsonDecode(row.topicIdsJson!), ['work-purpose', 'rest']);

      // Second sync MUST NOT reclassify the same revision.
      final second = await engine.syncNow();
      expect(second.classified, 0);
      expect(classifyCalls, 1);
    },
  );

  test(
    'classification crisis_support invokes callback, sets classified_revision, and stores zero plaintext',
    () async {
      const secretText = 'CRISIS_PRIVATE_SENTINEL_9911';
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: secretText,
      );

      gateway.onClassify = (_) => PulseClassificationResult(
        writingId: w.metadata.id,
        revision: 1,
        topicIds: const <String>[],
        confidence: 1.0,
        safetyStatus: PulseSafetyStatus.crisisSupport,
        helplines: const <PulseHelplineResource>[
          PulseHelplineResource(
            country: 'US',
            name: '988 Lifeline',
            contact: '988',
            url: 'https://988lifeline.org',
          ),
        ],
        classifiedAt: DateTime.utc(2026, 12, 30, 10, 1),
      );

      final engine = createEngine();
      final result = await engine.syncNow();

      expect(result.crisisCount, 1);
      expect(crisisEvents, hasLength(1));
      expect(crisisEvents.single.helplines.single.contact, '988');

      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.classifiedRevision, 1);
      expect(row.topicIdsJson, isNull);
      expect(row.bodyCiphertext, isNot(contains(secretText)));
    },
  );

  test(
    'classification submission_rejected marks classified_revision to prevent loops',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Rejected test payload',
      );

      var calls = 0;
      gateway.onClassify = (_) {
        calls++;
        throw const supabase.FunctionException(
          status: 422,
          details: <String, Object?>{
            'error': <String, Object?>{
              'code': 'submission_rejected',
              'message': 'Rejected by safety policy.',
            },
          },
        );
      };

      final engine = createEngine();
      await engine.syncNow();
      expect(calls, 1);

      final row = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(row.classifiedRevision, 1);

      // Second sync does NOT retry permanently rejected revision.
      await engine.syncNow();
      expect(calls, 1);
    },
  );

  test(
    'classification 429 rate_limited leaves classified_revision untouched for retry',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Rate limited test',
      );

      gateway.nextClassifyError = const supabase.FunctionException(
        status: 429,
        details: <String, Object?>{
          'error': <String, Object?>{
            'code': 'rate_limited',
            'message': 'Too many requests.',
          },
        },
      );

      final engine = createEngine();
      final first = await engine.syncNow();
      expect(first.classified, 0);

      final rowAfter429 = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(rowAfter429.classifiedRevision, isNull);

      // Retry succeeds once rate limit clears.
      final second = await engine.syncNow();
      expect(second.classified, 1);
      final rowAfterRetry = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(rowAfterRetry.classifiedRevision, 1);
    },
  );

  test('single-flight coalescing prevents duplicate concurrent pulse_push', () async {
    await writingRepo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Concurrent sync check',
    );

    final gate = Completer<PulsePushResponse>();
    var pushCalls = 0;
    gateway.onPush = (deviceKey, events) {
      pushCalls++;
      return gate.future;
    };

    final engine = createEngine();
    final f1 = engine.syncNow();
    final f2 = engine.syncNow();
    expect(identical(f1, f2), isTrue);
    expect(engine.isSyncing, isTrue);

    final outboxId = (await db.select(db.syncOutbox).getSingle()).id;
    gate.complete(
      PulsePushResponse(
        results: [
          PulsePushEventResult(
            eventId: outboxId,
            status: 'applied',
            revision: 1,
          ),
        ],
      ),
    );

    final results = await Future.wait([f1, f2]);
    expect(pushCalls, 1);
    expect(results[0].pushed, 1);
    expect(results[1].pushed, 1);
    // The concurrent trigger queues one follow-up cycle; wait for it to
    // settle and confirm it emits no duplicate push when the outbox is empty.
    final deadline = DateTime.now().add(const Duration(seconds: 2));
    while (engine.isSyncing && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(pushCalls, 1);
    expect(engine.isSyncing, isFalse);
  });

  test('CloudMode.unavailable is a zero-network no-op', () async {
    await writingRepo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Offline only mode',
    );

    final engine = createEngine(cloudMode: CloudMode.unavailable);
    final result = await engine.syncNow();

    expect(result.succeeded, isTrue);
    expect(result.pushed, 0);
    expect(gateway.calls, isEmpty);
  });

  test(
    'concurrent local edit arriving while pulse_push is in flight keeps sync_state pending',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Original text',
      );
      final gate = Completer<PulsePushResponse>();
      var pushCalls = 0;

      gateway.onPush = (deviceKey, events) {
        pushCalls++;
        if (pushCalls == 1) {
          return gate.future;
        }
        return PulsePushResponse(
          results: [
            for (final e in events)
              PulsePushEventResult(
                eventId: e.eventId,
                status: 'applied',
                revision: 2,
              ),
          ],
        );
      };

      final engine = createEngine();
      final syncFuture = engine.syncNow();

      // Wait until the first outbox row is fetched and sent in flight.
      await Future<void>.delayed(Duration.zero);
      final firstOutbox = await db.select(db.syncOutbox).getSingle();

      // User edits the same writing while the first push is in flight.
      clock.setNowUtc(DateTime.utc(2026, 12, 30, 10, 5));
      await writingRepo.extendWriting(
        writingId: w.metadata.id,
        bodyText: 'Edited while pushing',
      );

      // Pause second batch via holdPushes? No — let's check after the first
      // batch resolves by completing with the first event applied and checking
      // inside a push hook on the second call!
      String? syncStateAfterFirstApplied;
      int? revisionAfterFirstApplied;
      gateway.onPush = (deviceKey, events) async {
        final row = await (db.select(
          db.pulseWritings,
        )..where((t) => t.id.equals(w.metadata.id))).getSingle();
        syncStateAfterFirstApplied = row.syncState;
        revisionAfterFirstApplied = row.revision;
        return PulsePushResponse(
          results: [
            for (final e in events)
              PulsePushEventResult(
                eventId: e.eventId,
                status: 'applied',
                revision: 2,
              ),
          ],
        );
      };

      gate.complete(
        PulsePushResponse(
          results: [
            PulsePushEventResult(
              eventId: firstOutbox.id,
              status: 'applied',
              revision: 1,
            ),
          ],
        ),
      );

      await syncFuture;
      expect(syncStateAfterFirstApplied, PulseSyncState.pending.wireValue);
      expect(revisionAfterFirstApplied, 1);

      final finalRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(finalRow.syncState, PulseSyncState.synced.wireValue);
      expect(finalRow.revision, 2);
    },
  );

  test(
    'pulse_pull protects dead-lettered and error local writings from overwrite',
    () async {
      final deadWriting = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Dead letter protected',
      );
      final errorWriting = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Error state protected',
      );

      // Dead-letter deadWriting via permanent rejection; force errorWriting into
      // sync_state='error' with no outbox row.
      final outboxRows = await db.select(db.syncOutbox).get();
      final deadOutboxId = outboxRows
          .firstWhere((r) => r.entityId == deadWriting.metadata.id)
          .id;
      final errorOutboxId = outboxRows
          .firstWhere((r) => r.entityId == errorWriting.metadata.id)
          .id;

      await (db.delete(
        db.syncOutbox,
      )..where((t) => t.id.equals(errorOutboxId))).go();
      await (db.update(
        db.pulseWritings,
      )..where((t) => t.id.equals(errorWriting.metadata.id))).write(
        const PulseWritingsCompanion(syncState: Value('error')),
      );

      gateway.onPush = (deviceKey, events) => PulsePushResponse(
        results: [
          PulsePushEventResult(
            eventId: deadOutboxId,
            status: 'rejected',
            errorCode: PulseErrorCode.invalidWeekKey,
          ),
        ],
      );

      final remoteUpdatedAt = DateTime.utc(2026, 12, 31, 12, 0);
      final dek = (await pulseKeyStore.readDekBytes())!;
      final remoteEnc = await encryption.encryptWritingBody(
        dekBytes: dek,
        writingId: deadWriting.metadata.id,
        plaintext: 'Remote overwrite attempt',
      );

      gateway.onPull = (deviceKey, sinceRev, limit) => PulsePullResponse(
        writings: [
          PulseWritingWire(
            id: deadWriting.metadata.id,
            authorId: 'user-cloud',
            bodyCiphertext: remoteEnc.bodyCiphertext,
            bodyNonce: remoteEnc.bodyNonce,
            cipherVersion: 1,
            weekKey: '2026-12-28',
            revision: 9,
            createdAt: DateTime.utc(2026, 12, 30, 10, 0),
            updatedAt: remoteUpdatedAt,
            serverRev: 20,
          ),
          PulseWritingWire(
            id: errorWriting.metadata.id,
            authorId: 'user-cloud',
            bodyCiphertext: remoteEnc.bodyCiphertext,
            bodyNonce: remoteEnc.bodyNonce,
            cipherVersion: 1,
            weekKey: '2026-12-28',
            revision: 9,
            createdAt: DateTime.utc(2026, 12, 30, 10, 0),
            updatedAt: remoteUpdatedAt,
            serverRev: 21,
          ),
        ],
        cursorRev: 21,
        hasMore: false,
      );

      final engine = createEngine();
      final result = await engine.syncNow();
      expect(result.deadLettered, 1);
      expect(result.pulled, 0);

      final deadRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(deadWriting.metadata.id))).getSingle();
      final errRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(errorWriting.metadata.id))).getSingle();
      expect(deadRow.syncState, PulseSyncState.error.wireValue);
      expect(deadRow.revision, 0);
      expect(errRow.syncState, PulseSyncState.error.wireValue);
      expect(errRow.revision, 0);
    },
  );

  test(
    'pulse_pull preserves immutable week_key and created_at and applies tombstone-wins-tie',
    () async {
      final w = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Local synced writing',
      );
      final engine = createEngine();
      await engine.syncNow();

      final localBefore = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      final sameUpdatedAt = DateTime.parse(localBefore.updatedAt).toUtc();

      gateway.onPull = (deviceKey, sinceRev, limit) => PulsePullResponse(
        writings: [
          PulseWritingWire(
            id: w.metadata.id,
            authorId: 'user-cloud',
            bodyCiphertext: localBefore.bodyCiphertext,
            bodyNonce: localBefore.bodyNonce,
            cipherVersion: 1,
            // Attempt to mutate week_key and created_at on tie with tombstone.
            weekKey: '2026-12-21',
            revision: 2,
            createdAt: DateTime.utc(2026, 12, 21, 0, 0),
            updatedAt: sameUpdatedAt,
            deletedAt: sameUpdatedAt,
            serverRev: 5,
          ),
        ],
        cursorRev: 5,
        hasMore: false,
      );

      final result = await engine.syncNow();
      expect(result.pulled, 1);

      final localAfter = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w.metadata.id))).getSingle();
      expect(localAfter.weekKey, localBefore.weekKey);
      expect(localAfter.createdAt, localBefore.createdAt);
      expect(localAfter.deletedAt, isNotNull);
      expect(localAfter.revision, 2);
    },
  );

  test(
    'classify leaves classified_revision unchanged on 409 stale_revision and 404 writing_not_found, and breaks on 429',
    () async {
      final w1 = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'First classify candidate',
      );
      clock.setNowUtc(DateTime.utc(2026, 12, 30, 10, 1));
      final w2 = await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Second classify candidate',
      );

      var calls = 0;
      gateway.onClassify = (envelope) {
        calls++;
        if (calls == 1) {
          throw const supabase.FunctionException(
            status: 409,
            details: <String, Object?>{
              'error': <String, Object?>{
                'code': 'stale_revision',
                'message': 'Revision mismatch',
              },
            },
          );
        }
        throw const supabase.FunctionException(
          status: 404,
          details: <String, Object?>{
            'error': <String, Object?>{
              'code': 'writing_not_found',
              'message': 'Missing writing',
            },
          },
        );
      };

      final engine = createEngine();
      await engine.syncNow();
      expect(calls, 2);

      final r1 = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w1.metadata.id))).getSingle();
      final r2 = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(w2.metadata.id))).getSingle();
      expect(r1.classifiedRevision, isNull);
      expect(r2.classifiedRevision, isNull);

      // On 429 rate_limited, engine MUST break immediately after the first
      // candidate instead of decrypting/signing/sending the second.
      calls = 0;
      gateway.onClassify = (_) {
        calls++;
        throw const supabase.FunctionException(
          status: 429,
          details: <String, Object?>{
            'error': <String, Object?>{
              'code': 'rate_limited',
              'message': 'Slow down',
            },
          },
        );
      };
      await engine.syncNow();
      expect(calls, 1);
    },
  );

  test(
    'mapSupabasePulseError preserves typed codes and uses static redacted messages',
    () {
      const sentinel = 'SECRET_PLAINTEXT_LEAK_777';

      final quotaErr = mapSupabasePulseError(
        const supabase.PostgrestException(
          message: 'weekly_quota_exceeded: $sentinel',
        ),
      );
      expect(quotaErr.code, PulseErrorCode.weeklyQuotaExceeded);
      expect(quotaErr.message, isNot(contains(sentinel)));

      final fnErr = mapSupabasePulseError(
        const supabase.FunctionException(
          status: 422,
          reasonPhrase: 'Rejected: $sentinel',
          details: <String, Object?>{
            'error': <String, Object?>{
              'code': 'submission_rejected',
              'message': 'Contains $sentinel and dGhpcy1pcy1iYXNlNjQ=',
            },
          },
        ),
      );
      expect(fnErr.code, PulseErrorCode.submissionRejected);
      expect(fnErr.message, isNot(contains(sentinel)));
      expect(fnErr.message, isNot(contains('dGhpcy1pcy1iYXNlNjQ=')));

      final unknownStatusErr = mapSupabasePulseError(
        const supabase.FunctionException(
          status: 418,
          reasonPhrase: 'Teapot $sentinel',
        ),
      );
      expect(unknownStatusErr.code, SyncErrorCode.internalError);
      expect(unknownStatusErr.message, isNot(contains(sentinel)));

      final authErr = mapSupabasePulseError(
        const supabase.AuthException('Token leaked: $sentinel'),
      );
      expect(authErr.code, SyncErrorCode.sessionExpired);
      expect(authErr.message, isNot(contains(sentinel)));

      final netErr = mapSupabasePulseError(
        const SocketException('Host unreachable: $sentinel'),
      );
      expect(netErr.code, SyncErrorCode.networkUnavailable);
      expect(netErr.message, isNot(contains(sentinel)));
    },
  );

  test(
    'error paths never persist plaintext in sync_outbox.last_error or thrown PulseException messages',
    () async {
      const sentinel = 'ULTRA_PRIVATE_JOURNAL_SENTINEL_8842';
      await writingRepo.createWriting(
        authorId: 'anon-1',
        bodyText: sentinel,
      );

      gateway.nextPushError = const supabase.FunctionException(
        status: 500,
        reasonPhrase: 'Crash echoing $sentinel',
        details: <String, Object?>{
          'error': <String, Object?>{
            'code': 'network_unavailable',
            'message': 'Echoed $sentinel',
          },
        },
      );

      final engine = createEngine();
      final result = await engine.syncNow();
      expect(result.errorCode, SyncErrorCode.networkUnavailable);

      final outboxRow = await db.select(db.syncOutbox).getSingle();
      expect(outboxRow.lastError, isNotNull);
      expect(outboxRow.lastError, isNot(contains(sentinel)));
      expect(outboxRow.payloadJson, isNot(contains(sentinel)));
    },
  );
}
