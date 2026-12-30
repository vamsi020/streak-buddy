import 'pulse_models.dart';

/// Resolves [topicId] to its canonical root topic ID by following `alias_of`
/// pointers safely across retired topics (ADR 010).
///
/// Returns:
/// - The canonical root topic ID (`alias_of == null`) when reachable.
/// - `null` if [topicId] is unknown, if an `alias_of` points to a missing
///   topic, or if a cycle (including self-loop `a -> a`) is detected.
String? resolveCanonicalTopicId(String topicId, Iterable<PulseTopic> topics) {
  final byId = <String, PulseTopic>{
    for (final topic in topics) topic.id: topic,
  };

  final visited = <String>{};
  String? currentId = topicId;

  while (currentId != null) {
    if (!visited.add(currentId)) {
      // Cycle detected (including self-loop).
      return null;
    }
    final current = byId[currentId];
    if (current == null) {
      // Unknown or dangling alias target.
      return null;
    }
    if (current.aliasOf == null) {
      return current.id;
    }
    currentId = current.aliasOf;
  }

  return null;
}

/// Validates a collection of [PulseTopic] records for structural integrity.
///
/// Returns an empty list when the taxonomy is valid, or a list of concrete
/// issue descriptions (duplicate IDs, empty fields, self-loops, cycles, or
/// dangling `alias_of` references).
List<String> validateTaxonomy(Iterable<PulseTopic> topics) {
  final issues = <String>[];
  final byId = <String, PulseTopic>{};

  for (final topic in topics) {
    if (topic.id.trim().isEmpty) {
      issues.add('Topic has empty id.');
      continue;
    }
    if (topic.label.trim().isEmpty) {
      issues.add('Topic "${topic.id}" has empty label.');
    }
    if (byId.containsKey(topic.id)) {
      issues.add('Duplicate topic id "${topic.id}".');
      continue;
    }
    byId[topic.id] = topic;
  }

  for (final topic in byId.values) {
    final alias = topic.aliasOf;
    if (alias == null) continue;
    if (alias == topic.id) {
      issues.add('Topic "${topic.id}" aliases itself.');
      continue;
    }
    if (!byId.containsKey(alias)) {
      issues.add(
        'Topic "${topic.id}" has dangling alias_of target "$alias".',
      );
      continue;
    }
    if (resolveCanonicalTopicId(topic.id, byId.values) == null) {
      issues.add('Topic "${topic.id}" participates in an alias cycle.');
    }
  }

  return issues;
}
