---
id: 010-server-managed-versioned-topic-taxonomy-with-alias-map
title: Server-Managed Versioned Topic Taxonomy with Alias Map
status: accepted
source: documented
date: 2026-12-29
---

## Context

Social Pulse classifies expressive writings into a fixed editorial topic list (D7). Topics evolve frequently as cultural events, language, and reflection themes shift. Shipping mobile app updates every time a topic is renamed, retired, or merged would stall curation and risk breaking historical aggregate continuity.

## Decision

1. **Server-owned catalog (`pulse_topics`):** Maintain the editorial topic list in Postgres (`id`, `label`, `description`, `active`, `alias_of`, `version`, `updated_at`). Writes are restricted to service role / migrations; authenticated clients have read-only access.
2. **Client caching and refresh:** Drift schema v6 caches `pulse_topics` and `pulse_questions` locally so browsing, filtering, and offline writing work seamlessly. Clients refresh catalog rows incrementally by `version` during sync pulls (or dedicated catalog sync).
3. **Immutable historical IDs & alias resolution:** Retired topic IDs are never deleted. Instead, `active` is set to `false` and `alias_of` points to the surviving canonical topic ID (chained aliases resolved to root, guarded against cycles). Historical `pulse_classifications` and `pulse_aggregates` retain their original topic IDs, while pure-Dart and SQL/Deno readers resolve aliases consistently for rolled-up views.
4. **Taxonomy-linked question pool:** `pulse_questions` carries a nullable `default_topic_id` referencing `pulse_topics(id)` for browsing/filtering; free-writing entries have no user-selected topic and are classified solely server-side.
5. **Deterministic baseline classifier rules:** Versioned weighted keyword/phrase rules live server-side alongside taxonomy versions with zero external LLM dependency for local/E2E parity, keeping the classifier interface pluggable for future upgrades.

## Alternatives considered

- **Hardcoded client-side enum of topics** — Requires app-store releases for every taxonomy change and causes old clients to disagree with server classifications; rejected.
- **User-generated freeform tags / folksonomy** — Fragments aggregate cells below `k >= 20`, invites noisy/identifying labels, and violates D7; rejected.
- **Hard-deleting retired topics** — Breaks foreign keys and erases historical trend lines; rejected.

## Consequences

- **Easier:** Rapid editorial updates without client releases, stable trend charts across renames/merges, and reliable offline browsing.
- **Harder / Constrained:** Alias-chain resolution must be kept cycle-free and verified via shared parity fixtures across Dart, Deno, and SQL.
- **Revisit trigger:** If taxonomy grows beyond a few hundred topics or requires multilingual label localization tables beyond the initial `en` locale.
