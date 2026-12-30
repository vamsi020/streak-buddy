import 'dart:io';

import 'package:streak_buddy/core/database/app_database.dart';
import 'package:streak_buddy/domain/models/local_date.dart';
import 'package:streak_buddy/features/pulse/data/pulse_catalog_repository.dart';

/// Loads the bundled offline Pulse catalog from the repo checkout for QA tests.
String qaBundledCatalogJson() =>
    File('assets/pulse/catalog.json').readAsStringSync();

/// Builds a [PulseCatalogRepository] backed by an injectable asset loader so
/// tests never depend on platform asset channels.
PulseCatalogRepository qaCatalogRepository(
  AppDatabase db, {
  String? catalogJson,
}) {
  return PulseCatalogRepository(
    database: db,
    assetLoader: (_) async => catalogJson ?? qaBundledCatalogJson(),
  );
}

LocalDate qaDate(int year, int month, int day) => LocalDate(year, month, day);

/// Minimal JSON catalog builder for deterministic Weekly Reset tests.
Map<String, Object?> qaCatalogJson({
  required List<Map<String, Object?>> questions,
  List<Map<String, Object?>>? topics,
}) {
  return <String, Object?>{
    'questions_version': 1,
    'topics_version': 1,
    'topics':
        topics ??
        <Map<String, Object?>>[
          <String, Object?>{
            'id': 'topic-a',
            'label': 'Topic A',
            'description': null,
            'active': true,
            'alias_of': null,
            'version': 1,
            'synced_at': '2026-12-30T00:00:00.000Z',
          },
        ],
    'questions': questions,
  };
}

Map<String, Object?> qaQuestionJson({
  required String id,
  required String prompt,
  int sortOrder = 1,
  bool active = true,
  String family = 'self_reflection',
  String? topicId = 'topic-a',
  int version = 1,
}) {
  return <String, Object?>{
    'id': id,
    'prompt': prompt,
    'family': family,
    'default_topic_id': topicId,
    'locale': 'en',
    'active': active,
    'sort_order': sortOrder,
    'version': version,
    'synced_at': '2026-12-30T00:00:00.000Z',
  };
}
