import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/clock/local_date_clock.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/pulse/data/pulse_encryption_service.dart';
import 'package:streak_buddy/features/pulse/data/pulse_key_store.dart';
import 'package:streak_buddy/features/pulse/data/pulse_writing_repository.dart';

void main() {
  late AppDatabase db;
  late InMemoryPulseKeyStore keyStore;
  late PulseEncryptionService encryption;
  late FakeLocalDateClock clock;
  late PulseWritingRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryption = PulseEncryptionService();
    // Wednesday 2026-12-30 (ISO week Monday = 2026-12-28).
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
    repo = PulseWritingRepository(
      database: db,
      keyStore: keyStore,
      encryptionService: encryption,
      clock: clock,
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('offline create, read, and decrypt round-trip for question and free write', () async {
    const qSecret = 'SECRET_QUESTION_REFLECTION_ALPHA';
    const fSecret = 'SECRET_FREE_WRITE_OMEGA';

    final qWriting = await repo.createWriting(
      authorId: 'anon-local-1',
      questionId: 'q-sr-01',
      bodyText: qSecret,
      syncState: PulseSyncState.localOnly,
    );
    final fWriting = await repo.createWriting(
      authorId: 'anon-local-1',
      bodyText: fSecret,
    );

    expect(qWriting.metadata.questionId, 'q-sr-01');
    expect(qWriting.metadata.weekKey, '2026-12-28');
    expect(qWriting.metadata.syncState, PulseSyncState.localOnly);
    expect(qWriting.plaintext, qSecret);
    expect(qWriting.isLocked, isFalse);

    expect(fWriting.metadata.questionId, isNull);
    expect(fWriting.metadata.syncState, PulseSyncState.pending);
    expect(fWriting.plaintext, fSecret);

    final loadedQ = await repo.getDecryptedWriting(qWriting.metadata.id);
    final loadedF = await repo.getDecryptedWriting(fWriting.metadata.id);
    expect(loadedQ?.plaintext, qSecret);
    expect(loadedF?.plaintext, fSecret);

    // Privacy negative assertions: raw SQLite rows and outbox contain zero plaintext.
    final rawWritings = await db.select(db.pulseWritings).get();
    final rawOutbox = await db.select(db.syncOutbox).get();
    for (final row in rawWritings) {
      expect(row.bodyCiphertext, isNot(contains(qSecret)));
      expect(row.bodyCiphertext, isNot(contains(fSecret)));
      expect(row.bodyNonce, isNot(contains(qSecret)));
      expect(row.bodyNonce, isNot(contains(fSecret)));
    }
    expect(rawOutbox.length, 2);
    for (final row in rawOutbox) {
      expect(row.entityType, PulseOutboxEntityType.writingUpsert);
      expect(row.payloadJson, isNot(contains(qSecret)));
      expect(row.payloadJson, isNot(contains(fSecret)));
      expect(row.payloadJson, isNot(contains(keyStore.rawStoredDek!)));
    }
  });

  test('enforces 3-per-week cap across question answers and free writes', () async {
    await repo.createWriting(
      authorId: 'anon-1',
      questionId: 'q-sr-01',
      bodyText: 'Entry one',
    );
    await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Entry two',
    );
    await repo.createWriting(
      authorId: 'anon-1',
      questionId: 'q-soc-01',
      bodyText: 'Entry three',
    );

    final quota = await repo.getQuotaSnapshot();
    expect(quota.used, 3);
    expect(quota.remaining, 0);
    expect(quota.canCreate, isFalse);
    expect(quota.canExtend, isTrue);

    await expectLater(
      () => repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Entry four must fail',
      ),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.weeklyQuotaExceeded,
        ),
      ),
    );

    expect((await db.select(db.pulseWritings).get()).length, 3);
    expect((await db.select(db.syncOutbox).get()).length, 3);
  });

  test('extend succeeds at 3/3 with fresh nonce and immutable metadata', () async {
    final first = await repo.createWriting(
      authorId: 'anon-1',
      questionId: 'q-sr-01',
      bodyText: 'Original text',
    );
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Second');
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Third');

    final beforeRow = await (db.select(
      db.pulseWritings,
    )..where((t) => t.id.equals(first.metadata.id))).getSingle();

    clock.setNowUtc(DateTime.utc(2026, 12, 30, 14, 30));

    final extended = await repo.extendWriting(
      writingId: first.metadata.id,
      bodyText: 'Extended private text',
    );

    final afterRow = await (db.select(
      db.pulseWritings,
    )..where((t) => t.id.equals(first.metadata.id))).getSingle();

    expect(afterRow.bodyNonce, isNot(beforeRow.bodyNonce));
    expect(afterRow.bodyCiphertext, isNot(beforeRow.bodyCiphertext));
    expect(afterRow.weekKey, beforeRow.weekKey);
    expect(afterRow.createdAt, beforeRow.createdAt);
    expect(afterRow.questionId, beforeRow.questionId);
    expect(afterRow.authorId, beforeRow.authorId);
    expect(afterRow.updatedAt, isNot(beforeRow.updatedAt));
    expect(extended.plaintext, 'Extended private text');

    final quota = await repo.getQuotaSnapshot();
    expect(quota.used, 3);
    expect(quota.canCreate, isFalse);

    final outboxRows = await db.select(db.syncOutbox).get();
    expect(outboxRows.length, 4);
    expect(outboxRows.last.payloadJson, isNot(contains('Extended private text')));
  });

  test('soft-delete refills quota immediately and enqueues ciphertext-only tombstone', () async {
    const secret = 'DELETE_ME_NEVER_IN_OUTBOX';
    final w1 = await repo.createWriting(authorId: 'anon-1', bodyText: secret);
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Entry two');
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Entry three');

    expect((await repo.getQuotaSnapshot()).used, 3);

    clock.setNowUtc(DateTime.utc(2026, 12, 30, 15, 0));
    await repo.deleteWriting(writingId: w1.metadata.id);

    final afterDeleteQuota = await repo.getQuotaSnapshot();
    expect(afterDeleteQuota.used, 2);
    expect(afterDeleteQuota.remaining, 1);
    expect(afterDeleteQuota.canCreate, isTrue);

    final outboxRows = await db.select(db.syncOutbox).get();
    final deleteEvent = outboxRows.last;
    expect(deleteEvent.entityType, PulseOutboxEntityType.writingDelete);
    expect(deleteEvent.operation, PulsePushOperation.delete.wireValue);
    expect(deleteEvent.payloadJson, isNot(contains(secret)));
    expect(deleteEvent.payloadJson, contains('deleted_at'));

    // 4th creation now succeeds.
    final w4 = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Replacement entry',
    );
    expect(w4.plaintext, 'Replacement entry');
    expect((await repo.getQuotaSnapshot()).used, 3);
  });

  test('timezone shift keeps stored week_key immutable', () async {
    // Monday 00:15 local time (2026-12-28).
    clock.setToday(
      LocalDate(2026, 12, 28),
      nowUtc: DateTime.utc(2026, 12, 27, 23, 15),
    );
    final created = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Early Monday thought',
    );
    expect(created.metadata.weekKey, '2026-12-28');

    // Shift clock back into previous Sunday UTC/local and extend.
    clock.setToday(
      LocalDate(2026, 12, 27),
      nowUtc: DateTime.utc(2026, 12, 27, 23, 45),
    );
    final extended = await repo.extendWriting(
      writingId: created.metadata.id,
      bodyText: 'Early Monday thought extended',
    );
    expect(extended.metadata.weekKey, '2026-12-28');
  });

  test('encrypted drafts stay local-only, avoid outbox/quota, and clear on save', () async {
    const draftSecret = 'DRAFT_SECRET_ONLY_LOCAL';
    await repo.saveDraft(draftKey: 'draft-q-sr-01', bodyText: draftSecret);

    // Raw draft row contains no plaintext.
    final rawDrafts = await db.select(db.pulseDrafts).get();
    expect(rawDrafts.length, 1);
    expect(rawDrafts.single.bodyCiphertext, isNot(contains(draftSecret)));

    // Never enters sync_outbox or quota.
    expect(await db.select(db.syncOutbox).get(), isEmpty);
    expect((await repo.getQuotaSnapshot()).used, 0);

    final loaded = await repo.readDraft('draft-q-sr-01');
    expect(loaded?.plaintext, draftSecret);
    expect(loaded?.isLocked, isFalse);

    // Creating a writing with draftKey atomically clears the draft.
    await repo.createWriting(
      authorId: 'anon-1',
      questionId: 'q-sr-01',
      bodyText: 'Finalized reflection',
      draftKey: 'draft-q-sr-01',
    );
    expect(await repo.readDraft('draft-q-sr-01'), isNull);
  });

  test('wrong or missing DEK surfaces locked state without wiping ciphertext', () async {
    final created = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Protected body',
    );
    final originalRow = await (db.select(
      db.pulseWritings,
    )..where((t) => t.id.equals(created.metadata.id))).getSingle();

    // Rotate to a different DEK (simulates new device before recovery unlock).
    final otherDek = encryption.generateDek();
    await keyStore.writeDekBytes(otherDek);

    final locked = await repo.getDecryptedWriting(created.metadata.id);
    expect(locked, isNotNull);
    expect(locked!.isLocked, isTrue);
    expect(locked.plaintext, isNull);
    expect(locked.decryptErrorMessage, isNotNull);

    final activeList = await repo.getActiveWritings();
    expect(activeList.single.isLocked, isTrue);

    // Ciphertext in SQLite remains completely untouched.
    final intactRow = await (db.select(
      db.pulseWritings,
    )..where((t) => t.id.equals(created.metadata.id))).getSingle();
    expect(intactRow.bodyCiphertext, originalRow.bodyCiphertext);
    expect(intactRow.bodyNonce, originalRow.bodyNonce);
  });

  test(
    'watchAnsweredQuestionIds reactively projects answered question IDs '
    'including soft-deleted rows and excluding drafts',
    () async {
      final emissions = <Set<String>>[];
      final subscription = repo.watchAnsweredQuestionIds().listen(emissions.add);
      addTearDown(subscription.cancel);

      Future<void> waitForEmission(int count) async {
        final deadline = DateTime.now().add(const Duration(seconds: 3));
        while (emissions.length < count) {
          if (DateTime.now().isAfter(deadline)) {
            fail(
              'Timed out waiting for emission $count '
              '(received ${emissions.length})',
            );
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }

      await waitForEmission(1);
      expect(emissions.last, isEmpty);

      // Drafts live in a different table and never mark a question answered
      // nor trigger a `pulse_writings` emission.
      await repo.saveDraft(draftKey: 'q-sr-01', bodyText: 'Draft body');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(emissions, hasLength(1));
      expect(emissions.last, isEmpty);

      final answered = await repo.createWriting(
        authorId: 'anon-1',
        questionId: 'q-sr-01',
        bodyText: 'Answered entry',
      );
      await waitForEmission(2);
      expect(emissions.last, {'q-sr-01'});

      // Free writes (null question_id) and empty question_id rows add nothing.
      await repo.createWriting(authorId: 'anon-1', bodyText: 'Free write');
      final nowIso = clock.nowUtc().toUtc().toIso8601String();
      await db
          .into(db.pulseWritings)
          .insert(
            PulseWritingsCompanion.insert(
              id: 'empty-question-id',
              authorId: 'anon-1',
              questionId: const Value(''),
              bodyCiphertext: 'ciphertext',
              bodyNonce: 'nonce',
              weekKey: '2026-12-28',
              createdAt: nowIso,
              updatedAt: nowIso,
              syncState: 'pending',
            ),
          );
      await waitForEmission(4);
      expect(emissions.last, {'q-sr-01'});

      // Extending and soft-deleting keep the question answered.
      await repo.extendWriting(
        writingId: answered.metadata.id,
        bodyText: 'Updated entry',
      );
      await waitForEmission(5);
      expect(emissions.last, {'q-sr-01'});

      await repo.deleteWriting(writingId: answered.metadata.id);
      await waitForEmission(6);
      expect(emissions.last, {'q-sr-01'});
    },
  );

  test('rejects empty/whitespace and >10,000 char bodies', () async {
    await expectLater(
      () => repo.createWriting(authorId: 'anon-1', bodyText: '   \n\t  '),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.invalidPayload,
        ),
      ),
    );
    await expectLater(
      () => repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'a' * (kPulseMaxBodyChars + 1),
      ),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.invalidPayload,
        ),
      ),
    );
  });
}
