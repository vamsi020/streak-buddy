---
id: 016-collective-wellbeing-index-uses-a-versioned-contributor-equa
title: Collective Wellbeing Index Uses a Versioned Contributor-Equal Composite
status: accepted
source: documented
date: 2026-12-30
---

## Context

Spec 004 (Phase 5, issue #15) publishes an aggregate-only Collective Wellbeing Index derived from Social Pulse topic aggregates and contributor activity. The original spec left the scoring method undefined: topic-to-dimension weights, confidence bands, scale/rounding, snapshot period, and how `consistency` is derived (it needs per-contributor history, not available from `pulse_aggregates`). Publishing derived wellbeing claims without a transparent, privacy-safe, versioned method would invite diagnostic overclaims and unstable scores.

## Decision

1. **Versioned method registry:** Store the topic→dimension weight matrix and dimension definitions in a read-only `pulse_index_methods` table (version PK, `dimensions_json`, `weights_json`, `confidence_method`, `rationale`, `active`, `published_at`), seeded with `v1`. Authenticated clients get SELECT; only `service_role` writes. Each `pulse_index_snapshots` row echoes `weights_version` and `weights_json` for auditability.
2. **Contributor-equal composite:** The unit is the complete UTC ISO week (`YYYY-Www`), emitted for `GLOBAL` and each country with `k >= 20` distinct contributors. Each contributor receives one score per dimension (mean of their qualifying writings' canonical topic weight vectors); dimension scores then average across contributors so prolific writers cannot skew results. Unknown/unmapped topics fall back to an equal `1/3` split across the three topic-driven dimensions.
3. **Dimensions:** `connection`, `expressed_strain`, `agency_hopefulness` from the `v1` topic weight matrix; `consistency` = share of the week's region contributors who also wrote (same region; any region for `GLOBAL`) in at least one of the prior 3 complete ISO weeks.
4. **Scale, rounding, confidence bands:** Scores 0–100; scores and band endpoints rounded to nearest 5; 95% contributor-level CI `mean ± 1.96 * sd / sqrt(k)` (ddof=1), clipped to [0, 100], with a minimum 5-point band width; `contributor_count_rounded` rounds raw `k` to nearest 5.
5. **Job and framing:** `compute_pulse_index_snapshot(p_period_key DEFAULT NULL, p_now DEFAULT now())` (`service_role` only) computes the target complete UTC ISO week, upserts per-region (`GLOBAL`/qualifying country) rows, and never emits sub-threshold countries with `k < 20`. `ZZ`/unknown country codes are excluded from country rows but included in `GLOBAL`. All index surfaces carry non-diagnostic caveats: self-selected sample, not prevalence/diagnosis/clinical advice, no individual or small-region scores.

## Consequences

- **Easier:** Transparent, reproducible, versioned index that clients can render with confidence bands and method rationale; contributor-equal weighting resists volume skew; index math stays parity-testable across SQL, Dart, and Deno fixtures.
- **Harder / Constrained:** The job must read `pulse_writings`/`pulse_classifications` directly (service-role) for consistency and distinct-contributor dedupe rather than only `pulse_aggregates`; methodology changes require a new method version and re-published snapshots.
- **Revisit trigger:** If the taxonomy expands beyond the seeded topics with material weight decisions, or if privacy review calls for stronger noise/differential privacy or a higher minimum `k`.
