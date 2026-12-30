/**
 * Cycle-safe taxonomy alias resolution shared across Edge Functions (ADR 010).
 *
 * Matches `test/fixtures/pulse_taxonomy_vectors.json` and
 * `lib/domain/pulse/pulse_topics.dart` identically.
 */

export interface PulseTopicRow {
  id: string;
  label: string;
  description: string | null;
  active: boolean;
  alias_of: string | null;
  version: number;
}

/**
 * Follows `alias_of` links to the canonical root topic ID while guarding
 * against self-loops, multi-node cycles, dangling aliases, and unknown IDs.
 */
export function resolveCanonicalTopicId(
  topicId: string,
  topics: readonly PulseTopicRow[],
): string | null {
  const byId = new Map<string, PulseTopicRow>();
  for (const topic of topics) {
    byId.set(topic.id, topic);
  }

  const visited = new Set<string>();
  let current: string | null = topicId;

  while (current !== null) {
    if (visited.has(current)) {
      return null;
    }
    visited.add(current);

    const node = byId.get(current);
    if (!node) {
      return null;
    }
    if (node.alias_of === null) {
      return node.id;
    }
    current = node.alias_of;
  }

  return null;
}
