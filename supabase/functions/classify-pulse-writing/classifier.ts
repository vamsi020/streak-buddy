/**
 * Deterministic weighted keyword/phrase topic classifier and cycle-safe
 * taxonomy alias resolver for `classify-pulse-writing` (ADR 010).
 *
 * Zero external LLM or runtime dependencies. Only emits active canonical
 * topic IDs present in the server-managed `pulse_topics` catalog.
 */

export interface PulseTopicRow {
  id: string;
  label: string;
  description: string | null;
  active: boolean;
  alias_of: string | null;
  version: number;
}

export interface ClassificationOutput {
  primaryTopicId: string | null;
  secondaryTopicId: string | null;
  topicIds: string[];
  confidence: number;
}

interface KeywordRule {
  term: string;
  weight: number;
}

/**
 * Follows `alias_of` links to the canonical root topic ID while guarding
 * against self-loops, multi-node cycles, dangling aliases, and unknown IDs.
 *
 * Matches `test/fixtures/pulse_taxonomy_vectors.json` and
 * `lib/domain/pulse/pulse_topics.dart` identically.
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

// Baseline weighted keyword/phrase rules aligned with `assets/pulse/catalog.json`.
const TOPIC_RULES: Record<string, readonly KeywordRule[]> = {
  climate: [
    { term: "climate change", weight: 3 },
    { term: "global warming", weight: 3 },
    { term: "climate", weight: 2 },
    { term: "weather", weight: 1.5 },
    { term: "heatwave", weight: 2 },
    { term: "wildfire", weight: 2 },
    { term: "flood", weight: 1.5 },
    { term: "sustainability", weight: 2 },
    { term: "environment", weight: 2 },
    { term: "environmental", weight: 2 },
    { term: "pollution", weight: 2 },
    { term: "recycling", weight: 1.5 },
    { term: "carbon", weight: 1.5 },
    { term: "nature", weight: 1 },
  ],
  community: [
    { term: "neighborhood", weight: 2.5 },
    { term: "neighbourhood", weight: 2.5 },
    { term: "community", weight: 2.5 },
    { term: "volunteer", weight: 2 },
    { term: "volunteering", weight: 2 },
    { term: "civic", weight: 2 },
    { term: "neighbors", weight: 2 },
    { term: "neighbours", weight: 2 },
    { term: "belonging", weight: 2 },
    { term: "local group", weight: 2 },
    { term: "trustworthy", weight: 1 },
  ],
  economy: [
    { term: "cost of living", weight: 3 },
    { term: "inflation", weight: 2.5 },
    { term: "economy", weight: 2 },
    { term: "economic", weight: 2 },
    { term: "salary", weight: 2 },
    { term: "rent", weight: 2 },
    { term: "mortgage", weight: 2 },
    { term: "debt", weight: 2 },
    { term: "savings", weight: 2 },
    { term: "budget", weight: 1.5 },
    { term: "prices", weight: 1.5 },
    { term: "financial", weight: 2 },
    { term: "money", weight: 1.5 },
  ],
  "habits-growth": [
    { term: "routine", weight: 2.5 },
    { term: "habit", weight: 2.5 },
    { term: "habits", weight: 2.5 },
    { term: "streak", weight: 2 },
    { term: "discipline", weight: 2 },
    { term: "consistency", weight: 2 },
    { term: "consistent", weight: 1.5 },
    { term: "growth", weight: 1.5 },
    { term: "learning", weight: 1.5 },
    { term: "journal", weight: 1.5 },
    { term: "journaling", weight: 2 },
    { term: "momentum", weight: 1.5 },
  ],
  health: [
    { term: "exercise", weight: 2.5 },
    { term: "workout", weight: 2.5 },
    { term: "running", weight: 2 },
    { term: "walking", weight: 1.5 },
    { term: "nutrition", weight: 2.5 },
    { term: "diet", weight: 1.5 },
    { term: "hydration", weight: 2 },
    { term: "fitness", weight: 2 },
    { term: "physical health", weight: 3 },
    { term: "healthy", weight: 1.5 },
    { term: "body", weight: 1 },
    { term: "illness", weight: 1.5 },
    { term: "strength", weight: 1 },
  ],
  identity: [
    { term: "identity", weight: 3 },
    { term: "values", weight: 2 },
    { term: "who i am", weight: 2.5 },
    { term: "authentic", weight: 2 },
    { term: "authenticity", weight: 2 },
    { term: "self-understanding", weight: 2.5 },
    { term: "transition", weight: 1.5 },
    { term: "heritage", weight: 2 },
    { term: "believing in", weight: 1.5 },
  ],
  "mental-health": [
    { term: "mental health", weight: 3 },
    { term: "anxiety", weight: 2.5 },
    { term: "anxious", weight: 2.5 },
    { term: "stress", weight: 2 },
    { term: "stressed", weight: 2 },
    { term: "overwhelmed", weight: 2 },
    { term: "depression", weight: 2.5 },
    { term: "depressed", weight: 2.5 },
    { term: "therapy", weight: 2.5 },
    { term: "therapist", weight: 2.5 },
    { term: "mindfulness", weight: 2 },
    { term: "resilience", weight: 2 },
    { term: "emotion", weight: 1.5 },
    { term: "emotional", weight: 1.5 },
  ],
  relationships: [
    { term: "relationship", weight: 2.5 },
    { term: "relationships", weight: 2.5 },
    { term: "friendship", weight: 2.5 },
    { term: "friend", weight: 1.5 },
    { term: "friends", weight: 1.5 },
    { term: "family", weight: 2 },
    { term: "partner", weight: 2 },
    { term: "spouse", weight: 2 },
    { term: "loneliness", weight: 2 },
    { term: "lonely", weight: 2 },
    { term: "connection", weight: 1.5 },
    { term: "understood", weight: 1 },
  ],
  "rest-balance": [
    { term: "sleep", weight: 2.5 },
    { term: "rest", weight: 2 },
    { term: "resting", weight: 2 },
    { term: "burnout", weight: 2.5 },
    { term: "exhausted", weight: 2 },
    { term: "drained", weight: 2 },
    { term: "boundaries", weight: 2.5 },
    { term: "recovery", weight: 2 },
    { term: "slow down", weight: 2.5 },
    { term: "slowing down", weight: 2.5 },
    { term: "balance", weight: 1.5 },
    { term: "break", weight: 1 },
  ],
  "society-culture": [
    { term: "society", weight: 2.5 },
    { term: "culture", weight: 2.5 },
    { term: "cultural", weight: 2 },
    { term: "generation", weight: 2 },
    { term: "generational", weight: 2 },
    { term: "norms", weight: 2 },
    { term: "expectation", weight: 1.5 },
    { term: "expectations", weight: 1.5 },
    { term: "media", weight: 1 },
    { term: "politics", weight: 2 },
    { term: "public", weight: 1 },
  ],
  technology: [
    { term: "social media", weight: 3 },
    { term: "screen time", weight: 3 },
    { term: "technology", weight: 2.5 },
    { term: "digital", weight: 2 },
    { term: "notifications", weight: 2 },
    { term: "algorithm", weight: 2 },
    { term: "internet", weight: 1.5 },
    { term: "smartphone", weight: 2 },
    { term: "phone", weight: 1.5 },
    { term: "attention span", weight: 2.5 },
    { term: "connectivity", weight: 2 },
    { term: "ai", weight: 2 },
  ],
  "work-purpose": [
    { term: "career", weight: 2.5 },
    { term: "job", weight: 2 },
    { term: "workplace", weight: 2.5 },
    { term: "coworker", weight: 2 },
    { term: "colleague", weight: 2 },
    { term: "manager", weight: 2 },
    { term: "promotion", weight: 2 },
    { term: "purpose", weight: 2 },
    { term: "meaningful", weight: 1.5 },
    { term: "ambition", weight: 2 },
    { term: "office", weight: 1.5 },
    { term: "work", weight: 1.5 },
    { term: "deadline", weight: 1.5 },
  ],
};

function escapeRegExp(literal: string): string {
  return literal.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function matchesRule(normalizedText: string, term: string): boolean {
  if (term.includes(" ")) {
    return normalizedText.includes(term);
  }
  const re = new RegExp(`\\b${escapeRegExp(term)}\\b`, "i");
  return re.test(normalizedText);
}

/**
 * Classifies transient `bodyText` against the active `pulse_topics` catalog.
 * Returns at most 2 canonical active topic IDs with deterministic confidence.
 */
export function classifyText(
  bodyText: string,
  topics: readonly PulseTopicRow[],
  questionDefaultTopicId?: string | null,
): ClassificationOutput {
  const byId = new Map<string, PulseTopicRow>();
  for (const topic of topics) {
    byId.set(topic.id, topic);
  }

  const resolveActiveCanonical = (rawId: string): string | null => {
    const canonical = resolveCanonicalTopicId(rawId, topics);
    if (!canonical) {
      return null;
    }
    const row = byId.get(canonical);
    return row && row.active ? canonical : null;
  };

  const normalized = bodyText.toLowerCase().replace(/\s+/g, " ").trim();
  const scores = new Map<string, number>();

  for (const [ruleTopicId, rules] of Object.entries(TOPIC_RULES)) {
    const canonicalId = resolveActiveCanonical(ruleTopicId);
    if (!canonicalId) {
      continue;
    }
    let score = 0;
    for (const rule of rules) {
      if (matchesRule(normalized, rule.term)) {
        score += rule.weight;
      }
    }
    if (score > 0) {
      scores.set(canonicalId, (scores.get(canonicalId) ?? 0) + score);
    }
  }

  const ranked = [...scores.entries()].sort((a, b) => {
    if (b[1] !== a[1]) {
      return b[1] - a[1];
    }
    return a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0;
  });

  if (ranked.length === 0) {
    if (questionDefaultTopicId) {
      const fallback = resolveActiveCanonical(questionDefaultTopicId);
      if (fallback) {
        return {
          primaryTopicId: fallback,
          secondaryTopicId: null,
          topicIds: [fallback],
          confidence: 0.35,
        };
      }
    }
    return {
      primaryTopicId: null,
      secondaryTopicId: null,
      topicIds: [],
      confidence: 0,
    };
  }

  const [primaryId, primaryScore] = ranked[0];
  let secondaryId: string | null = null;
  if (
    ranked.length > 1 &&
    ranked[1][1] >= 2 &&
    ranked[1][1] >= primaryScore * 0.4
  ) {
    secondaryId = ranked[1][0];
  }

  // Deterministic saturating confidence curve in [0.45, 0.98].
  const rawConfidence = Math.min(0.98, 0.4 + Math.min(primaryScore, 10) * 0.058);
  const confidence = Math.round(rawConfidence * 100) / 100;

  const topicIds = secondaryId ? [primaryId, secondaryId] : [primaryId];
  return {
    primaryTopicId: primaryId,
    secondaryTopicId: secondaryId,
    topicIds,
    confidence,
  };
}
