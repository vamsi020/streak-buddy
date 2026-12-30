import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/sync/sync_contracts.dart';
import 'package:streak_buddy/features/sync/data/outbox_store.dart';

void main() {
  late AppDatabase db;
  late OutboxStore store;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = OutboxStore(database: db);
  });

  tearDown(() => db.close());

  Map<String, Object?> habitPayload(String id, {String? description}) =>
      <String, Object?>{
        'id': id,
        'title': 'Habit $id',
        'description': description,
        'icon_key': 'flame',
        'color_key': 'ember',
        'frequency_type': 'daily',
        'target_days_per_week': 7,
        'rest_days_per_week': 0,
        'initial_shields': 1,
        'shields_remaining': 1,
        'created_at': '2026-12-01T10:00:00.000Z',
        'updated_at': '2026-12-01T10:00:00.000Z',
        'archived_at': null,
        'deleted_at': null,
      };

  Future<void> insertOutbox({
    required String id,
    String entityType = 'habit',
    required String entityId,
    String operation = 'upsert',
    String? payloadJson,
    required String createdAt,
    int attempts = 0,
    String? lastError,
    String? nextAttemptAt,
    String? deadAt,
  }) {
    return db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: id,
            entityType: entityType,
            entityId: entityId,
            operation: operation,
            payloadJson: payloadJson ?? jsonEncode(habitPayload(entityId)),
            createdAt: createdAt,
            attempts: Value(attempts),
            lastError: Value(lastError),
            nextAttemptAt: Value(nextAttemptAt),
            deadAt: Value(deadAt),
          ),
        );
  }

  test('selectEligibleBatch returns FIFO order and filters dead/backoff rows', () async {
    final now = DateTime.utc(2026, 12, 28, 12, 0, 0);

    await insertOutbox(
      id: 'e-3',
      entityId: 'h-3',
      createdAt: '2026-12-28T10:00:02.000Z',
    );
    await insertOutbox(
      id: 'e-1b',
      entityId: 'h-1b',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'e-1a',
      entityId: 'h-1a',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'e-backoff-ready',
      entityId: 'h-br',
      createdAt: '2026-12-28T10:00:01.000Z',
      nextAttemptAt: '2026-12-28T12:00:00.000Z',
    );
    await insertOutbox(
      id: 'e-backoff-future',
      entityId: 'h-bf',
      createdAt: '2026-12-28T09:00:00.000Z',
      nextAttemptAt: '2026-12-28T12:00:01.000Z',
    );
    await insertOutbox(
      id: 'e-dead',
      entityId: 'h-dead',
      createdAt: '2026-12-28T08:00:00.000Z',
      deadAt: '2026-12-28T09:00:00.000Z',
    );

    final batch = await store.selectEligibleBatch(now);
    expect(batch.map((i) => i.row.id).toList(), [
      'e-1a',
      'e-1b',
      'e-backoff-ready',
      'e-3',
    ]);
    expect(batch.every((i) => i.isValid), isTrue);
  });

  test('selectEligibleBatch caps at 100 events', () async {
    final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
    for (var i = 0; i < 120; i++) {
      final padded = i.toString().padLeft(3, '0');
      await insertOutbox(
        id: 'e-$padded',
        entityId: 'h-$padded',
        createdAt: '2026-12-28T10:00:00.000Z',
      );
    }

    final batch = await store.selectEligibleBatch(now);
    expect(batch.length, OutboxStore.maxBatchSize);
    expect(batch.first.row.id, 'e-000');
    expect(batch.last.row.id, 'e-099');
  });

  test('selectEligibleBatch enforces 1 MB byte budget and always returns at least 1 oversized event', () async {
    final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
    final bigDesc = 'x' * (600 * 1024);

    // Two 600 KB events should split into one per batch.
    await insertOutbox(
      id: 'big-1',
      entityId: 'h-1',
      payloadJson: jsonEncode(habitPayload('h-1', description: bigDesc)),
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'big-2',
      entityId: 'h-2',
      payloadJson: jsonEncode(habitPayload('h-2', description: bigDesc)),
      createdAt: '2026-12-28T10:00:01.000Z',
    );

    final firstBatch = await store.selectEligibleBatch(now);
    expect(firstBatch.map((i) => i.row.id).toList(), ['big-1']);

    await store.deleteByIds(['big-1']);

    // Replace big-2 with a single >1 MB event to ensure it is still returned.
    final hugeDesc = 'y' * (1100 * 1024);
    await insertOutbox(
      id: 'huge-1',
      entityId: 'h-huge',
      payloadJson: jsonEncode(habitPayload('h-huge', description: hugeDesc)),
      createdAt: '2026-12-28T09:59:59.000Z',
    );

    final oversizedBatch = await store.selectEligibleBatch(now);
    expect(oversizedBatch.map((i) => i.row.id).toList(), ['huge-1']);
    expect(oversizedBatch.single.serializedBytes, greaterThan(OutboxStore.maxBatchBytes));
  });

  test('markDeadLetter, markTransientFailure, retryDeadLetters, and key/count queries', () async {
    final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
    await insertOutbox(
      id: 'e-1',
      entityId: 'h-1',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'e-2',
      entityId: 'h-2',
      createdAt: '2026-12-28T10:00:01.000Z',
    );

    await store.markDeadLetter('e-1', SyncErrorCode.invalidPayload, now);
    await store.markTransientFailure(
      ['e-2'],
      SyncErrorCode.networkUnavailable,
      now,
      backoff: (attempts) => Duration(minutes: 5 * attempts),
    );

    expect(await store.countDeadLetter(), 1);
    expect(await store.countPending(), 1);
    expect(await store.deadLetterEntityKeys(), {('habit', 'h-1')});
    expect(await store.pendingEntityKeys(), {('habit', 'h-2')});

    final rows = await db.select(db.syncOutbox).get();
    final deadRow = rows.firstWhere((r) => r.id == 'e-1');
    final transientRow = rows.firstWhere((r) => r.id == 'e-2');

    expect(deadRow.attempts, 1);
    expect(deadRow.lastError, SyncErrorCode.invalidPayload);
    expect(deadRow.deadAt, now.toIso8601String());
    expect(deadRow.nextAttemptAt, isNull);

    expect(transientRow.attempts, 1);
    expect(transientRow.lastError, SyncErrorCode.networkUnavailable);
    expect(transientRow.deadAt, isNull);
    expect(
      transientRow.nextAttemptAt,
      now.add(const Duration(minutes: 5)).toIso8601String(),
    );

    final resetCount = await store.retryDeadLetters();
    expect(resetCount, 1);
    expect(await store.countDeadLetter(), 0);
    expect(await store.countPending(), 2);

    final retried = await (db.select(db.syncOutbox)..where((t) => t.id.equals('e-1'))).getSingle();
    expect(retried.deadAt, isNull);
    expect(retried.nextAttemptAt, isNull);
    expect(retried.attempts, 0);
    expect(retried.lastError, isNull);
  });

  test('selectEligibleBatch flags corrupt JSON and unsupported entity types', () async {
    final now = DateTime.utc(2026, 12, 28, 12, 0, 0);
    await insertOutbox(
      id: 'bad-json',
      entityId: 'h-1',
      payloadJson: '{not json',
      createdAt: '2026-12-28T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'bad-type',
      entityType: 'unknown_table',
      entityId: 'x-1',
      payloadJson: '{}',
      createdAt: '2026-12-28T10:00:01.000Z',
    );

    final batch = await store.selectEligibleBatch(now);
    expect(batch.length, 2);
    expect(batch[0].isValid, isFalse);
    expect(batch[0].parseErrorCode, SyncErrorCode.invalidPayload);
    expect(batch[1].isValid, isFalse);
    expect(batch[1].parseErrorCode, SyncErrorCode.unsupportedEntity);
  });

  test('skips pulse_writing_upsert and pulse_writing_delete without modifying or dead-lettering them', () async {
    final now = DateTime.utc(2026, 12, 30, 12, 0, 0);
    await insertOutbox(
      id: 'pulse-up-1',
      entityType: 'pulse_writing_upsert',
      entityId: 'w-1',
      payloadJson: '{"id":"w-1","body_ciphertext":"abc"}',
      createdAt: '2026-12-30T10:00:00.000Z',
    );
    await insertOutbox(
      id: 'pulse-del-1',
      entityType: 'pulse_writing_delete',
      entityId: 'w-2',
      operation: 'delete',
      payloadJson: '{"id":"w-2"}',
      createdAt: '2026-12-30T10:00:01.000Z',
    );
    await insertOutbox(
      id: 'slice2-habit-1',
      entityType: 'habit',
      entityId: 'h-1',
      payloadJson: jsonEncode(habitPayload('h-1')),
      createdAt: '2026-12-30T10:00:02.000Z',
    );

    // Dead-lettered pulse row must also stay excluded from Slice 2 dead-letter queries/reset.
    await db.into(db.syncOutbox).insert(
          SyncOutboxCompanion.insert(
            id: 'pulse-dead-1',
            entityType: 'pulse_writing_upsert',
            entityId: 'w-dead',
            operation: 'upsert',
            payloadJson: '{"id":"w-dead"}',
            createdAt: '2026-12-30T09:00:00.000Z',
            attempts: const Value(3),
            lastError: const Value('weekly_quota_exceeded'),
            deadAt: Value(now.toIso8601String()),
          ),
        );

    final batch = await store.selectEligibleBatch(now);
    expect(batch.map((item) => item.row.id).toList(), ['slice2-habit-1']);
    expect(batch.single.isValid, isTrue);

    final batchIgnoreBackoff = await store.selectEligibleBatch(
      now,
      ignoreBackoff: true,
    );
    expect(batchIgnoreBackoff.map((item) => item.row.id).toList(), [
      'slice2-habit-1',
    ]);

    expect(await store.countPending(), 1);
    expect(await store.countDeadLetter(), 0);
    expect(await store.watchPendingCount().first, 1);
    expect(await store.watchDeadLetterCount().first, 0);
    expect(await store.pendingEntityKeys(), {('habit', 'h-1')});
    expect(await store.deadLetterEntityKeys(), isEmpty);

    expect(await store.retryDeadLetters(), 0);

    final pulseRows = await (db.select(db.syncOutbox)
          ..where((t) => t.entityType.isIn(const [
                'pulse_writing_upsert',
                'pulse_writing_delete',
              ])))
        .get();
    expect(pulseRows, hasLength(3));
    final deadPulse = pulseRows.singleWhere((r) => r.id == 'pulse-dead-1');
    expect(deadPulse.deadAt, isNotNull);
    expect(deadPulse.attempts, 3);
    expect(deadPulse.lastError, 'weekly_quota_exceeded');
  });
}
