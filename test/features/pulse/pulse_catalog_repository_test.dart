import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/pulse/pulse_contracts.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';

void main() {
  late AppDatabase db;
  late PulseCatalogRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = PulseCatalogRepository(
      database: db,
      assetLoader: (path) => File(path).readAsString(),
    );
  });

  tearDown(() async {
    await db.close();
  });

  test('seeds bundled assets/pulse/catalog.json idempotently', () async {
    expect(await repo.maxQuestionsVersion(), 0);
    expect(await repo.maxTopicsVersion(), 0);

    await repo.ensureBundledCatalogSeeded();
    final firstTopics = await repo.getActiveTopics();
    final firstQuestions = await repo.getActiveQuestions();

    expect(firstTopics.length, 12);
    expect(firstQuestions.length, 12);
    expect(await repo.maxQuestionsVersion(), 1);
    expect(await repo.maxTopicsVersion(), 1);

    // Re-seeding is a no-op with identical counts and versions.
    await repo.ensureBundledCatalogSeeded();
    expect((await repo.getActiveTopics()).length, 12);
    expect((await repo.getActiveQuestions()).length, 12);
    expect(await repo.maxQuestionsVersion(), 1);
    expect(await repo.maxTopicsVersion(), 1);

    // Catalog tables are pull-only and never enqueue outbox events.
    final outboxRows = await db.select(db.syncOutbox).get();
    expect(outboxRows, isEmpty);
  });

  test('filters active questions by family and topic', () async {
    await repo.ensureBundledCatalogSeeded();

    final selfReflection = await repo.getActiveQuestions(
      family: PulseQuestionFamily.selfReflection,
    );
    expect(selfReflection.length, 6);
    expect(
      selfReflection.every((q) => q.family == PulseQuestionFamily.selfReflection),
      isTrue,
    );

    final societal = await repo.getActiveQuestions(
      family: PulseQuestionFamily.societal,
    );
    expect(societal.length, 6);
    expect(
      societal.every((q) => q.family == PulseQuestionFamily.societal),
      isTrue,
    );

    final tech = await repo.getActiveQuestions(topicId: 'technology');
    expect(tech.map((q) => q.id), ['q-soc-01']);
  });

  test('resolves retired topic aliases when filtering questions', () async {
    await repo.ensureBundledCatalogSeeded();
    final ts = DateTime.utc(2026, 12, 30, 12);

    await repo.upsertCatalog(
      PulseCatalogResponse(
        topicsVersion: 2,
        questionsVersion: 2,
        topics: [
          PulseTopic(
            id: 'digital-wellness',
            label: 'Digital Wellness (Retired)',
            active: false,
            aliasOf: 'technology',
            version: 2,
            syncedAt: ts,
          ),
        ],
        questions: [
          PulseQuestion(
            id: 'q-soc-legacy',
            prompt: 'How do notifications shape your focus?',
            family: PulseQuestionFamily.societal,
            defaultTopicId: 'digital-wellness',
            active: true,
            sortOrder: 99,
            version: 2,
            syncedAt: ts,
          ),
        ],
      ),
    );

    // Active topics exclude the retired alias row.
    final activeTopics = await repo.getActiveTopics();
    expect(activeTopics.any((t) => t.id == 'digital-wellness'), isFalse);
    expect(await repo.maxTopicsVersion(), 2);
    expect(await repo.maxQuestionsVersion(), 2);

    // Filtering by canonical topic matches both canonical and aliased questions.
    final byCanonical = await repo.getActiveQuestions(topicId: 'technology');
    expect(byCanonical.map((q) => q.id), ['q-soc-01', 'q-soc-legacy']);

    // Filtering by the retired alias also resolves to canonical root.
    final byAlias = await repo.getActiveQuestions(topicId: 'digital-wellness');
    expect(byAlias.map((q) => q.id), ['q-soc-01', 'q-soc-legacy']);
  });

  test('bundled re-seed never downgrades newer synced catalog rows', () async {
    final ts = DateTime.utc(2026, 12, 31, 0);
    await repo.upsertCatalog(
      PulseCatalogResponse(
        topicsVersion: 3,
        questionsVersion: 3,
        topics: [
          PulseTopic(
            id: 'technology',
            label: 'Technology & AI',
            description: 'Updated editorial label',
            active: true,
            version: 3,
            syncedAt: ts,
          ),
        ],
        questions: [
          PulseQuestion(
            id: 'q-soc-01',
            prompt: 'Updated v3 prompt text',
            family: PulseQuestionFamily.societal,
            defaultTopicId: 'technology',
            active: true,
            sortOrder: 1,
            version: 3,
            syncedAt: ts,
          ),
        ],
      ),
    );

    await repo.ensureBundledCatalogSeeded();

    final topics = await repo.getActiveTopics();
    final tech = topics.firstWhere((t) => t.id == 'technology');
    expect(tech.version, 3);
    expect(tech.label, 'Technology & AI');

    final q = await repo.getQuestionById('q-soc-01');
    expect(q?.version, 3);
    expect(q?.prompt, 'Updated v3 prompt text');
    expect(await repo.maxTopicsVersion(), 3);
    expect(await repo.maxQuestionsVersion(), 3);
  });
}
