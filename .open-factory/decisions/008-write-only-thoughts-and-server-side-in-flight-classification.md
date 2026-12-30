---
id: 008-write-only-thoughts-and-server-side-in-flight-classification
title: Write-Only Thoughts and Server-Side In-Flight Classification
status: accepted
source: documented
date: 2026-12-29
---

## Context

Social Pulse adds anonymous expressive writings (answers to curated self-reflection/societal questions plus free writing) to Streak Buddy. Product intent requires two properties simultaneously:
1. Writings are **write-only** — only the author can ever read their own text; no public feed, comments, topic channels, human moderation queue, or admin viewer exists.
2. Aggregate analytics (a global topic × region × time heatmap and later Collective Wellbeing Index) need topic labels and automated safety checks (e.g., crisis/self-harm helpline trigger).

We also removed email encryption complexity (D1): email lives solely inside Supabase Auth (OTP) and is never stored or exposed in app tables or views.

## Decision

1. **Transient in-flight classification**: When an author creates or extends a writing while online (or during sync), the client sends plaintext over TLS exclusively to Edge Function `classify-pulse-writing`.
2. **Zero plaintext persistence or logging**: `classify-pulse-writing` authenticates the caller (JWT + Ed25519 signed payload matching `_shared/signed_payload.ts`), checks weekly quota, runs deterministic baseline safety screening and weighted-rule topic classification in memory, writes only derived `topic_ids`, coarse `region_code`, and idempotent aggregate deltas to Postgres, and discards the plaintext immediately. Request bodies are explicitly redacted from logs and never echoed in errors.
3. **Private safety response**: When safety screening detects crisis/self-harm signals, the function returns region-appropriate helpline resources privately to the author only and never surfaces or logs the triggering text. Rejected submissions (spam/threats/quota exceeded) never contribute to aggregates.
4. **No human moderation view**: Neither admins, moderators, nor other users can read writing text. Automated safety runs strictly on transient plaintext.
5. **No email encryption**: Email addresses remain solely inside Supabase Auth for OTP verification; app tables and views never copy, encrypt, or blind-index email addresses.

## Alternatives considered

- **Storing plaintext in Postgres for async classification / human moderation** — Directly violates the write-only privacy promise and expands breach blast radius; rejected.
- **On-device-only ML classification in Phase 2** — Eliminates transient server plaintext, but increases binary size, platform variance, and taxonomy-update lag, and breaks consistent server-side safety/quota enforcement. Remains a future option behind the same classification interface.
- **Calling an external third-party LLM API** — Sends sensitive user reflections to an external processor with retention/training risks and breaks local/E2E determinism; rejected for baseline.
- **Email encryption / blind-index login** — Unnecessary complexity when Supabase Auth OTP already isolates email outside application tables; rejected.

## Consequences

- **Easier:** Strong privacy guarantee (no plaintext at rest or in logs), fast server-managed topic taxonomy iteration, deterministic local/E2E tests with zero external LLM dependency, and private crisis helpline support.
- **Harder / Constrained:** Server transiently observes plaintext during classification over TLS; automated safety is deterministic baseline rather than human review; negative tests must continuously guard against accidental request-body or error logging.
- **Revisit trigger:** If privacy requirements tighten to require zero server visibility into transient plaintext, or if on-device small classifiers become compact and reliable enough across iOS/Android to match server taxonomy updates.
