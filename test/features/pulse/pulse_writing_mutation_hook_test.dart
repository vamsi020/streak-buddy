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

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    keyStore = InMemoryPulseKeyStore();
    encryption = PulseEncryptionService();
    clock = FakeLocalDateClock(
      today: LocalDate(2026, 12, 30),
      nowUtc: DateTime.utc(2026, 12, 30, 10, 0),
    );
  });

  tearDown(() async {
    await db.close();
  });

  PulseWritingRepository repoWith(void Function() onMutation) {
    return PulseWritingRepository(
      database: db,
      keyStore: keyStore,
      encryptionService: encryption,
      clock: clock,
      onMutation: onMutation,
    );
  }

  test('create, extend, and delete invoke onMutation once after commit; '
      'already-deleted delete does not', () async {
    var calls = 0;
    final repo = repoWith(() => calls++);

    final created = await repo.createWriting(
      authorId: 'anon-1',
      bodyText: 'Created reflection',
    );
    expect(calls, 1);
    expect(
      await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(created.metadata.id))).getSingleOrNull(),
      isNotNull,
    );
    expect(await db.select(db.syncOutbox).get(), hasLength(1));

    clock.setNowUtc(DateTime.utc(2026, 12, 30, 10, 5));
    await repo.extendWriting(
      writingId: created.metadata.id,
      bodyText: 'Extended reflection',
    );
    expect(calls, 2);
    expect(await db.select(db.syncOutbox).get(), hasLength(2));

    await repo.deleteWriting(writingId: created.metadata.id);
    expect(calls, 3);
    expect(await db.select(db.syncOutbox).get(), hasLength(3));

    // Idempotent repeat delete on an already-deleted row must not notify.
    await repo.deleteWriting(writingId: created.metadata.id);
    expect(calls, 3);
    expect(await db.select(db.syncOutbox).get(), hasLength(3));
  });

  test('drafts, validation, quota, missing-row, and locked-key failures do not '
      'invoke onMutation', () async {
    var calls = 0;
    final repo = repoWith(() => calls++);

    await repo.saveDraft(draftKey: 'draft-q-sr-01', bodyText: 'Draft');
    expect(calls, 0);

    await expectLater(
      () => repo.createWriting(authorId: 'anon-1', bodyText: '   '),
      throwsA(isA<PulseException>()),
    );
    expect(calls, 0);

    await expectLater(
      () => repo.extendWriting(writingId: 'missing', bodyText: 'Text'),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.writingNotFound,
        ),
      ),
    );
    expect(calls, 0);

    await expectLater(
      () => repo.deleteWriting(writingId: 'missing'),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.writingNotFound,
        ),
      ),
    );
    expect(calls, 0);

    // Fill the 3/week quota; only successful creates notify.
    final w1 = await repo.createWriting(authorId: 'anon-1', bodyText: 'One');
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Two');
    await repo.createWriting(authorId: 'anon-1', bodyText: 'Three');
    expect(calls, 3);

    calls = 0;
    await expectLater(
      () => repo.createWriting(authorId: 'anon-1', bodyText: 'Four'),
      throwsA(
        isA<PulseException>().having(
          (e) => e.code,
          'code',
          PulseErrorCode.weeklyQuotaExceeded,
        ),
      ),
    );
    expect(calls, 0);

    // Locked/missing DEK on extend fails before notifying.
    await keyStore.deleteDek();
    await expectLater(
      () => repo.extendWriting(
        writingId: w1.metadata.id,
        bodyText: 'Locked extension',
      ),
      throwsA(isA<PulseCryptoException>()),
    );
    expect(calls, 0);
  });

  test(
    'a throwing onMutation hook never fails create, extend, or delete',
    () async {
      var calls = 0;
      final repo = repoWith(() {
        calls++;
        throw StateError('sync scheduling hook failed');
      });

      final created = await repo.createWriting(
        authorId: 'anon-1',
        bodyText: 'Created despite hook failure',
      );
      expect(calls, 1);
      expect(
        await (db.select(
          db.pulseWritings,
        )..where((t) => t.id.equals(created.metadata.id))).getSingleOrNull(),
        isNotNull,
      );

      await repo.extendWriting(
        writingId: created.metadata.id,
        bodyText: 'Extended despite hook failure',
      );
      expect(calls, 2);

      await repo.deleteWriting(writingId: created.metadata.id);
      expect(calls, 3);
      final deletedRow = await (db.select(
        db.pulseWritings,
      )..where((t) => t.id.equals(created.metadata.id))).getSingle();
      expect(deletedRow.deletedAt, isNotNull);
      expect(await db.select(db.syncOutbox).get(), hasLength(3));
    },
  );
}
