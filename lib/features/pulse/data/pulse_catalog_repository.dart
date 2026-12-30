import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../core/database/app_database.dart';
import '../../../domain/pulse/pulse_contracts.dart';

/// Bundled asset path for the offline Social Pulse question and topic catalog.
const String kPulseBundledCatalogAssetPath = 'assets/pulse/catalog.json';

/// Loads a text asset from the bundle (injectable for unit/repository tests).
typedef PulseAssetLoader = Future<String> Function(String assetPath);

/// Pull-only offline repository over Drift `pulse_questions` and `pulse_topics`
/// with idempotent, version-monotonic bundled seeding (ADR 010).
///
/// Works fully offline and in `CloudMode.unavailable`. Catalog tables are
/// never pushed to `sync_outbox`.
final class PulseCatalogRepository {
  final AppDatabase _db;
  final PulseAssetLoader _assetLoader;
  final String _bundledAssetPath;

  PulseCatalogRepository({
    required AppDatabase database,
    PulseAssetLoader? assetLoader,
    this._bundledAssetPath = kPulseBundledCatalogAssetPath,
  }) : _db = database,
       _assetLoader = assetLoader ?? rootBundle.loadString;

  /// Loads and validates `assets/pulse/catalog.json`, then seeds missing or
  /// older rows into `pulse_topics` and `pulse_questions` idempotently.
  ///
  /// Existing rows with an equal or higher `version` are never overwritten, so
  /// newer rows pulled via `pulse_catalog` sync are preserved.
  Future<void> ensureBundledCatalogSeeded() async {
    final rawJson = await _assetLoader(_bundledAssetPath);
    final decoded = jsonDecode(rawJson);
    if (decoded is! Map) {
      throw const PulseException(
        PulseErrorCode.invalidPayload,
        'Bundled pulse catalog must be a JSON object.',
      );
    }
    final map = <String, Object?>{
      for (final entry in decoded.entries)
        if (entry.key is String) entry.key as String: entry.value,
    };
    final catalog = PulseCatalogResponse.fromJson(map);
    await upsertCatalog(catalog);
  }

  /// Applies [catalog] rows into Drift inside one transaction using
  /// version-monotonic upserts (only inserting when missing or when
  /// `incoming.version > existing.version`).
  ///
  /// Shared by bundled seeding and incremental `pulse_catalog` sync (S9).
  Future<void> upsertCatalog(PulseCatalogResponse catalog) async {
    await _db.transaction(() async {
      final existingTopics = await _db.select(_db.pulseTopics).get();
      final topicVersions = <String, int>{
        for (final row in existingTopics) row.id: row.version,
      };
      for (final topic in catalog.topics) {
        final existingVersion = topicVersions[topic.id];
        if (existingVersion != null && existingVersion >= topic.version) {
          continue;
        }
        await _db
            .into(_db.pulseTopics)
            .insertOnConflictUpdate(
              PulseTopicsCompanion.insert(
                id: topic.id,
                label: topic.label,
                description: Value(topic.description),
                active: topic.active ? 1 : 0,
                aliasOf: Value(topic.aliasOf),
                version: topic.version,
                syncedAt: topic.syncedAt.toUtc().toIso8601String(),
              ),
            );
      }

      final existingQuestions = await _db.select(_db.pulseQuestions).get();
      final questionVersions = <String, int>{
        for (final row in existingQuestions) row.id: row.version,
      };
      for (final question in catalog.questions) {
        final existingVersion = questionVersions[question.id];
        if (existingVersion != null && existingVersion >= question.version) {
          continue;
        }
        await _db
            .into(_db.pulseQuestions)
            .insertOnConflictUpdate(
              PulseQuestionsCompanion.insert(
                id: question.id,
                prompt: question.prompt,
                family: question.family.wireValue,
                defaultTopicId: Value(question.defaultTopicId),
                locale: Value(question.locale),
                active: question.active ? 1 : 0,
                sortOrder: question.sortOrder,
                version: question.version,
                syncedAt: question.syncedAt.toUtc().toIso8601String(),
              ),
            );
      }
    });
  }

  /// Returns the highest cached `pulse_questions.version` (`0` if empty).
  Future<int> maxQuestionsVersion() async {
    final maxExpr = _db.pulseQuestions.version.max();
    final query = _db.selectOnly(_db.pulseQuestions)..addColumns([maxExpr]);
    final row = await query.getSingle();
    return row.read(maxExpr) ?? 0;
  }

  /// Returns the highest cached `pulse_topics.version` (`0` if empty).
  Future<int> maxTopicsVersion() async {
    final maxExpr = _db.pulseTopics.version.max();
    final query = _db.selectOnly(_db.pulseTopics)..addColumns([maxExpr]);
    final row = await query.getSingle();
    return row.read(maxExpr) ?? 0;
  }

  /// Returns all cached topics (including retired alias rows) ordered by
  /// `label ASC, id ASC`.
  Future<List<PulseTopic>> getAllTopics() async {
    final rows =
        await (_db.select(_db.pulseTopics)..orderBy([
              (t) => OrderingTerm.asc(t.label),
              (t) => OrderingTerm.asc(t.id),
            ]))
            .get();
    return rows.map(_mapTopicRow).toList(growable: false);
  }

  /// Streams all cached topics (including retired alias rows) ordered by
  /// `label ASC, id ASC`.
  Stream<List<PulseTopic>> watchAllTopics() {
    final query = _db.select(_db.pulseTopics)
      ..orderBy([
        (t) => OrderingTerm.asc(t.label),
        (t) => OrderingTerm.asc(t.id),
      ]);
    return query.watch().map(
      (rows) => rows.map(_mapTopicRow).toList(growable: false),
    );
  }

  /// Returns all active topics ordered by `label ASC, id ASC`.
  Future<List<PulseTopic>> getActiveTopics() async {
    final rows =
        await (_db.select(_db.pulseTopics)
              ..where((t) => t.active.equals(1))
              ..orderBy([
                (t) => OrderingTerm.asc(t.label),
                (t) => OrderingTerm.asc(t.id),
              ]))
            .get();
    return rows.map(_mapTopicRow).toList(growable: false);
  }

  /// Streams all active topics ordered by `label ASC, id ASC`.
  Stream<List<PulseTopic>> watchActiveTopics() {
    final query = _db.select(_db.pulseTopics)
      ..where((t) => t.active.equals(1))
      ..orderBy([
        (t) => OrderingTerm.asc(t.label),
        (t) => OrderingTerm.asc(t.id),
      ]);
    return query.watch().map(
      (rows) => rows.map(_mapTopicRow).toList(growable: false),
    );
  }

  /// Returns active questions ordered by `sort_order ASC, id ASC`, optionally
  /// filtered by [family] and/or [topicId].
  ///
  /// When [topicId] is supplied, both [topicId] and each question's
  /// `defaultTopicId` are resolved through `resolveCanonicalTopicId` so retired
  /// topic aliases match their surviving canonical topic (ADR 010).
  Future<List<PulseQuestion>> getActiveQuestions({
    PulseQuestionFamily? family,
    String? topicId,
  }) async {
    final query = _db.select(_db.pulseQuestions)
      ..where((t) {
        final activeExpr = t.active.equals(1);
        if (family == null) return activeExpr;
        return activeExpr & t.family.equals(family.wireValue);
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.id),
      ]);

    final questionRows = await query.get();
    final questions = questionRows.map(_mapQuestionRow).toList(growable: false);
    if (topicId == null) {
      return questions;
    }
    final allTopics = await getAllTopics();
    return _filterQuestionsByCanonicalTopic(questions, topicId, allTopics);
  }

  /// Streams active questions ordered by `sort_order ASC, id ASC`, optionally
  /// filtered by [family] and/or [topicId] (resolved via canonical alias).
  Stream<List<PulseQuestion>> watchActiveQuestions({
    PulseQuestionFamily? family,
    String? topicId,
  }) {
    final query = _db.select(_db.pulseQuestions)
      ..where((t) {
        final activeExpr = t.active.equals(1);
        if (family == null) return activeExpr;
        return activeExpr & t.family.equals(family.wireValue);
      })
      ..orderBy([
        (t) => OrderingTerm.asc(t.sortOrder),
        (t) => OrderingTerm.asc(t.id),
      ]);

    if (topicId == null) {
      return query.watch().map(
        (rows) => rows.map(_mapQuestionRow).toList(growable: false),
      );
    }

    return query.watch().asyncMap((rows) async {
      final questions = rows.map(_mapQuestionRow).toList(growable: false);
      final allTopics = await getAllTopics();
      return _filterQuestionsByCanonicalTopic(questions, topicId, allTopics);
    });
  }

  /// Returns a single cached question by [id], or `null` if absent.
  Future<PulseQuestion?> getQuestionById(String id) async {
    final row = await (_db.select(
      _db.pulseQuestions,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : _mapQuestionRow(row);
  }

  List<PulseQuestion> _filterQuestionsByCanonicalTopic(
    List<PulseQuestion> questions,
    String requestedTopicId,
    List<PulseTopic> allTopics,
  ) {
    final targetCanonical =
        resolveCanonicalTopicId(requestedTopicId, allTopics) ?? requestedTopicId;
    return questions
        .where((q) {
          final qTopic = q.defaultTopicId;
          if (qTopic == null) return false;
          final qCanonical =
              resolveCanonicalTopicId(qTopic, allTopics) ?? qTopic;
          return qCanonical == targetCanonical;
        })
        .toList(growable: false);
  }

  PulseTopic _mapTopicRow(PulseTopicRow row) {
    return PulseTopic(
      id: row.id,
      label: row.label,
      description: row.description,
      active: row.active != 0,
      aliasOf: row.aliasOf,
      version: row.version,
      syncedAt: DateTime.parse(row.syncedAt).toUtc(),
    );
  }

  PulseQuestion _mapQuestionRow(PulseQuestionRow row) {
    return PulseQuestion(
      id: row.id,
      prompt: row.prompt,
      family: PulseQuestionFamily.parse(row.family),
      defaultTopicId: row.defaultTopicId,
      locale: row.locale,
      active: row.active != 0,
      sortOrder: row.sortOrder,
      version: row.version,
      syncedAt: DateTime.parse(row.syncedAt).toUtc(),
    );
  }
}
