---
id: 004-social-pulse-global-heatmap-topic-trends-wellbeing-index
title: Social Pulse — Global Heatmap, Topic Trends & Wellbeing Index
status: in_progress
created: 2026-12-29T23:47:11.243Z
updated: 2026-12-30T10:19:57.594Z
issue: 15
---

# Social Pulse — Global Heatmap, Topic Trends & Wellbeing Index

**Design tier:** handoff

> Part 2 of 4 for the Social Pulse program (Phases 3 & 5 of 6). Depends on **spec 003** (`pulse_aggregates`, `public_pulse_heatmap`, `pulse_topics`). ADRs: **010**, **011**.

## Problem

Once Social Pulse Core (spec **003**) populates privacy-safe topic classifications and `pulse_aggregates`, users need a clear, accessible way to explore collective trends — a global **topic × region × time heatmap**, topic drill-downs, and later a transparent **Collective Wellbeing Index** — without risking small-cohort re-identification, differencing attacks, or misleading diagnostic claims.

## Goals

- Ship Edge Function `get-pulse-heatmap` enforcing **`k >= 20` distinct contributors**, **`region -> country -> omit`** rollup, and **nearest-5 rounding** server-side across every query and drill-down (ADR 011).
- Deliver an accessible global heatmap screen, topic trend drill-down, persistent approximate-location/privacy legend, and truthful suppressed/empty states.
- Ship the Phase 5 aggregate-only **Collective Wellbeing Index** with named dimensions, published versioned weights, confidence bands, and a clear non-diagnostic methodology screen.

## Non-goals

- Writing creation, encryption, classification, or quota enforcement (covered by **spec 003**).
- Opt-in habit groups (covered by **spec 005**).
- Reflection streak or Unified Ritual UI (covered by **spec 006**).
- Individual or small-region (`k < 20`) wellbeing scores, diagnostic health claims, or client-side-only privacy suppression.
- Unauthenticated public-internet exposure of raw aggregate tables.

## Data model and storage contract

### 1. Supabase Postgres (additive migrations after spec 003)

- Consumes `pulse_topics`, `pulse_aggregates` and `public_pulse_heatmap` from spec **003**. An additive migration replaces `refresh_pulse_aggregates()` so it groups by **canonical** topic ID (ADR 010) before counting distinct contributors (regression-locks the spec 003 behavior with explicit alias/merged-topic vectors).
- **`pulse_index_methods`** (Phase 5, versioned weights registry):
  - `version text PK` (e.g., `'v1'`)
  - `dimensions_json jsonb NOT NULL` (labels/descriptions for `consistency`, `connection`, `expressed_strain`, `agency_hopefulness`)
  - `weights_json jsonb NOT NULL` (per-topic dimension weight vectors; each topic's weights sum to 1.0; unknown/unmapped canonical topics fall back to an equal `1/3` split across the three topic-driven dimensions)
  - `confidence_method text NOT NULL` (e.g., `'contributor_mean_95ci_min5'`)
  - `rationale text NOT NULL`
  - `active boolean NOT NULL`, `published_at timestamptz NOT NULL`
  - RLS enabled; `REVOKE ALL FROM PUBLIC, anon, authenticated`; `GRANT SELECT TO authenticated` with read policy `USING (true)`; writes restricted to `service_role`.
  - Seeded with `v1` weights (see "Index method" below).
- **`pulse_index_snapshots`** (Phase 5):
  - `id uuid PK`
  - `period_key text NOT NULL` (complete UTC ISO week `YYYY-Www`)
  - `region_code text NOT NULL` (`'GLOBAL'` or ISO country code where `k >= 20`; `ZZ`/unknown excluded from country rows)
  - `dimensions_json jsonb NOT NULL` (`consistency`, `connection`, `expressed_strain`, `agency_hopefulness`; scores 0–100 rounded to nearest 5)
  - `weights_version text NOT NULL` referencing `pulse_index_methods.version`
  - `weights_json jsonb NOT NULL` (copy of the published method weights for auditability)
  - `confidence_bands_json jsonb NOT NULL` (`{ "<dimension>": { "low": int, "high": int } }`, 95% contributor-level CI rounded to nearest 5 with minimum 5-point band width)
  - `contributor_count_rounded int NOT NULL` (raw `k >= 20`, rounded to nearest 5)
  - `published_at timestamptz NOT NULL`
  - Unique `(period_key, region_code, weights_version)`; RLS enabled; `REVOKE ALL FROM PUBLIC, anon, authenticated`; `GRANT SELECT TO authenticated` with read policy `USING (true)`; writes restricted to `service_role`.

#### Index method (confirmed `v1`)

- **Unit of analysis:** the target complete UTC ISO week (`YYYY-Www`), emitted for `GLOBAL` and each country with **`k >= 20` distinct contributors** in that week. Sub-threshold countries emit no row.
- **Contributor-equal composite:** every contributor receives one score per dimension (mean of their qualifying writings' topic-mapped weights), then dimension scores average across contributors, so prolific writers cannot skew the index.
- **Consistency:** share of the week's region contributors who also wrote (in the same region; any region for `GLOBAL`) during at least one of the prior 3 complete ISO weeks.
- **Topic-driven dimensions:** `connection`, `expressed_strain`, `agency_hopefulness`; each writing's vector is the mean of its canonical topics' weight vectors. A writing whose classification has zero canonical topics contributes the equal-split fallback vector (`1/3` across the three topic-driven dimensions), so it remains neutral rather than biasing scores to `0`. Topic weights live in `pulse_index_methods.weights_json` (v1 mapping: relationships → connection; community → connection/agency; mental-health → strain/agency; work-purpose → agency/strain; habits-growth → agency/connection; rest-balance → agency/strain; health → strain/agency; identity → agency/connection; society-culture → connection/agency; economy → strain/agency; climate → strain/agency; technology → strain/connection/agency).
- **Scale, rounding & bands:** scores 0–100; scores and band endpoints rounded to nearest 5; 95% contributor-level CI `mean ± 1.96 * sd / sqrt(k)` (ddof=1) clipped to [0, 100] with a minimum band width of 5 points. `contributor_count_rounded` uses nearest-5 rounding.
- **Non-diagnostic framing:** self-selected sample of app users; not prevalence, diagnosis, or clinical advice; never emitted for individuals or sub-threshold regions.

## Public contracts and boundaries

1. **`GET /functions/v1/get-pulse-heatmap?window=7d|30d|all&topic_id=<optional>`**
   - **Auth:** Bearer Supabase JWT (`verify_jwt = true`). Zero external runtime deps.
   - **Region handling:** Reads coarse caller region from IP geo headers at boundary for default framing/ordering; discards raw IP immediately; never logs IP.
   - **Response (`200 OK`):**
     - `window`, `min_k: 20`, `rounding_step: 5`, `rollup_order: ["region", "country", "omit"]`, `approximate_location_disclaimer: true`, `generated_at`.
     - `cells[]`: `{ topic_id, region_code, region_level: "region" | "country", period_key, contributors_rounded, writings_rounded }` — strictly `raw_distinct_contributors >= 20`.
     - `suppressed_notice`: true when no cell is returned for the caller's country. It is computed only from returned cells, so it does not reveal whether suppressed data exists.
     - Optional `topic_id` (retired IDs resolve to canonical) adds `trend[]` for up to the last 12 **complete** ISO weeks and `top_regions[]` for the window, under the same rules.
   - **Error shapes:** consistent `{ error: { code, message } }`; never leaks raw IP or unrounded counts.
2. **Scheduled/Admin Index Job (`compute_pulse_index_snapshot(p_period_key text DEFAULT NULL, p_now timestamptz DEFAULT now())`, `service_role` only)**
   - Reads `pulse_writings` + matching `pulse_classifications` (canonical topics) and active `pulse_index_methods` row; enforces `k >= 20` distinct contributors per country/GLOBAL for the target complete UTC ISO week plus nearest-5 rounding and 95% CI bands; upserts `pulse_index_snapshots` with explicit `weights_version`/`weights_json`. When `p_period_key` is null, targets the latest complete UTC ISO week relative to `p_now`. Guarded weekly `pg_cron` schedule where available.
3. **Client index reads:** authenticated clients read `pulse_index_methods` and `pulse_index_snapshots` via PostgREST SELECT (RLS read-only; never raw tables). `lib/domain/pulse/pulse_index.dart` mirrors the v1 method for offline methodology rendering and validates/normalizes weights and confidence bands.

## Behavioral invariants and state transitions

- **Distinct contributors floor (ADR 011):** `k >= 20` counts **distinct contributors**, never raw writings.
- **Hierarchical rollup:** Sub-national cells with `k < 20` roll into a country **remainder** cell (plus country-only data). Emitted regions are never counted in it. The remainder is emitted only if it has `>= 20` distinct contributors, and the UI labels it "Other areas in <country>" when regions of that country are also shown.
- **Nearest-5 rounding:** Applied server-side in `public_pulse_heatmap`, `get-pulse-heatmap`, and `pulse_index_snapshots`.
- **Uniform drill-down enforcement:** Topic trend and top-region drill-downs reuse the exact same suppression rules — zero secondary bypass paths.
- **Alias resolution (ADR 010):** Aliases are resolved during aggregate refresh, before counting, so merged topics never double-count a contributor.
- **Index method invariants (v1):** contributor-equal weighting; `consistency` = share of contributors also active in at least one of the prior 3 complete ISO weeks; country rows never emitted below `k >= 20`; `GLOBAL` requires `k >= 20`; weights version and weights JSON echoed on every snapshot; 95% CI with minimum 5-point width; scores and endpoints rounded to nearest 5.
- **Non-diagnostic framing:** Collective Wellbeing Index scores never apply to individuals or small regions and always carry self-selected-sample caveats and confidence bands.

## UX and interaction nuances

Design tier: handoff

**Penpot gate:** requires **Penpot** design handoff, PNG preview inspection, and user approval before Flutter UI code (per `design-system` domain).

**Handoff bundle:** `.open-factory/design/004-social-pulse-global-heatmap-topic-trends-wellbeing-index/` (status: `draft — awaiting user approval`; Penpot page `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)`, 6 Light/Dark boards, 6 board-scoped PNG exports; universal flows + 3 screen contracts + system delta).

### Layer 1 — Universal UX & User Flows

- **Global Heatmap (`/pulse/heatmap`):** Time window selector (`7d`, `30d`, `All`), colorblind-safe sequential scale paired with numeric labels/patterns (never color alone), accessible ranked regional grid/list (no map package), persistent **Approximate Location & Privacy Legend** (IP-derived, VPN/proxy skew, `k >= 20`, nearest-5 rounding), and an entry point from `/pulse`.
- **Suppressed / Empty state:** *"Not enough contributors yet in this region"* — never renders `0` for suppressed cells.
- **Offline / Error states:** Truthful offline/error placeholder with **Retry** and **no persisted cache claim** (spec open question confirms no client heatmap cache in this spec; do not claim cached data).
- **Topic Drill-Down (`/pulse/heatmap/:topicId`):** Trend over up to the last 12 complete ISO weeks with numeric labels (no color-only chart), top regions (only `k >= 20`, rounded counts), *"Other areas in <country>"* remainder labeling, suppressed/empty/offline/error states, persistent privacy legend.
- **Collective Wellbeing Index & Methodology (`/pulse/methodology`, Phase 5, confirmed `v1`):** Named dimensions (`Consistency`, `Connection`, `Expressed strain`, `Agency & hopefulness`), published weights version (e.g. `v1`), confidence bands displayed around scores, GLOBAL/country snapshot rows with score + band, plain-language non-diagnostic caveats (self-selected sample, not prevalence/diagnosis/clinical advice, no individual or small-region scores), and an offline/unavailable state that keeps the bundled pure-Dart `v1` method mirror + caveats readable without claiming cached snapshots.

### Layer 2 — Slate Kinetic Platform Proposals

- Reuse Material 3 (`package:material_ui/material_ui.dart`), `ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, `StreakBuddyRadii`, dual Light/Dark/System themes.
- Colorblind-safe sequential ramp derived from Slate Kinetic tokens (neutral slate → ocean/shield blue → ember intensity) with WCAG AA `>= 4.5:1` contrast, `FontFeature.tabularFigures()`, `>= 48x48dp` targets, unclipped at `2.0x` text scaling, and responsive breakpoints (`< 600dp`, `600..839dp`, `>= 840dp`). No new raw hex literals; proposed heat-ramp aliases and `Sb*` component deltas live in `system-delta.md`.

## Non-functional requirements and security

- Server-side suppression/rounding enforced everywhere; zero raw IP storage/logging; `security_barrier = true` view + `REVOKE ALL` write protection; zero external runtime deps in Edge Functions; pure-Dart `lib/domain/pulse/` boundary intact.

## Approach and alternatives

Combines Phase 3 (Heatmap) and Phase 5 (Collective Wellbeing Index) because both are **aggregate read-side** consumers of the exact same privacy/suppression engine (`ADR 011`) and taxonomy alias resolver (`ADR 010`). Avoids a tiny single-job/single-screen spec for Phase 5.

## Acceptance scenarios

- [ ] A sub-national cell with 19 distinct contributors (even with 50 writings) is suppressed and joins the country remainder; the remainder is emitted only at `>= 20`, rounded to nearest 5.
- [ ] Topic drill-down enforces the exact same `k >= 20` + rollup + rounding rules (no threshold bypass).
- [ ] `get-pulse-heatmap` response and logs contain no raw IP addresses or unrounded counts.
- [ ] Suppressed/empty region renders *"Not enough contributors yet in this region"* instead of `0`.
- [ ] `2.0x` text scaling in Light and Dark themes keeps heatmap cells, legend, and `>= 48dp` targets unclipped.
- [ ] Regions with `k < 20` produce no row in `pulse_index_snapshots`.
- [ ] `/pulse/methodology` accurately renders dimension names, `weights_version`, confidence bands, and non-diagnostic caveats.
- [ ] A contributor who wrote under two topics later merged by alias is counted once.
- [ ] A caller country with 0 contributors and one with 19 produce the same response.

## Open questions and decisions log

| Question | Decision | Status |
| --- | --- | --- |
| Rollup hierarchy | `region -> country -> omit` with `k >= 20` distinct contributors and nearest-5 rounding everywhere (ADR 011). | `confirmed` |
| Spec grouping | Combines Phase 3 (Heatmap) and Phase 5 (Index) as read-side aggregate consumers. | `confirmed` |
| Initial Index dimensions | `consistency`, `connection`, `expressed_strain`, `agency_hopefulness` with versioned weights JSON. | `confirmed` |
| Country cell content | Remainder of suppressed regions only, matching spec 003. | `assumed` |
| Trend range | Last 12 complete ISO weeks. | `assumed` |
| Client heatmap cache | None in this spec. | `assumed` |
| Wellbeing Index method | Contributor-equal composite over canonical topics; `consistency` = repeat activity across the prior 3 complete ISO weeks; topic→dimension weights in versioned `pulse_index_methods` table (`v1`); scores 0–100 rounded to nearest 5; 95% contributor-level CI with minimum 5-point band; weekly complete-UTC-ISO-week snapshots for `GLOBAL` and qualifying countries (`k >= 20`). | `confirmed` |

## Subtasks

> The spec is approved; H1–H7 (including the confirmed Index method) are ready. "003 S*n*" means a spec 003 subtask.

### Dependencies and parallelism
- **H3** (design) can start now.
- After H1: **H2** (server) and **H4** (client data) run in parallel.
- **H7a** (Index SQL job/table) depends on H1; **H7b** (Index domain + methodology UI) depends on H7a design + H4.
- H5 after H3 (approved) and H4. H6 after H2 and H5.

## Ordered subtasks

- [ ] **H1 — Freeze heatmap contract and canonical-topic aggregation**
  - **Scope:** Response schema, view columns, Dart cell/trend models, shared vectors; migration that makes the refresh group by canonical topic.
  - **Touchpoints:** `lib/domain/pulse/pulse_heatmap.dart`, `supabase/migrations/`, `supabase/tests/`, `test/fixtures/`, `test/domain/`
  - **Dependencies:** 003 S1, S8
  - **Review checkpoint:** `yes (freezes response contract and privacy aggregation)`
  - **Done check:** Unit: `flutter test test/domain`, `./supabase/tests/run.sh` (19 vs 20, remainder, merged alias counted once). Black-box: view exposes no raw counts. UI: N/A.

- [ ] **H2 — `get-pulse-heatmap` Edge Function**
  - **Scope:** JWT auth, windows, drill-down, caller-country framing, `suppressed_notice`, error shapes.
  - **Touchpoints:** `supabase/functions/get-pulse-heatmap/`, `_shared/`, `_tests/`, `supabase/config.toml`
  - **Dependencies:** H1, 003 S7 (shared region derivation)
  - **Review checkpoint:** `yes (public endpoint with privacy and IP handling)`
  - **Done check:** Unit: `deno test --allow-read supabase/functions/`. Black-box: invalid parameters and auth; alias `topic_id`; 0 and 19 contributors look identical; no IP in response or logs. UI: N/A.

- [ ] **H3 — Penpot design handoff: heatmap, drill-down and methodology**
  - **Scope:** How cells are shown (map or ranked grid; a new map dependency needs approval), legend, window selector, "Other areas", loading/empty/offline/error states, Light and Dark; plus `/pulse/methodology` with dimensions, weights version, confidence bands, and non-diagnostic caveats.
  - **Touchpoints:** Penpot, `.open-factory/design/004-*/`
  - **Dependencies:** none
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit/Black-box: N/A. UI: design audit passes, PNG exports inspected, user approves.

- [ ] **H4 — Client data source and controllers**
  - **Scope:** Remote source, window and topic state, offline/unavailable/error states, topic labels from the cached catalog.
  - **Touchpoints:** `lib/features/pulse/{data,application}/`, `test/features/pulse/`
  - **Dependencies:** H1, 003 S9
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: fake transport for each state and out-of-order window switches. Black-box: parses the shared vectors. UI: N/A.

- [ ] **H5 — Heatmap and drill-down UI**
  - **Scope:** `/pulse/heatmap`, `/pulse/heatmap/:topicId`, legend, entry point from Pulse.
  - **Touchpoints:** `lib/features/pulse/presentation/`, `lib/core/router/app_router.dart`
  - **Dependencies:** H3 (approved), H4, 003 S11
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: widget tests per state. Black-box: suppressed areas never show `0`. UI: 2.0x text, 48dp targets, Light/Dark, readable without color, disclosure guard.

- [ ] **H7 — Collective Wellbeing Index & Methodology UI**
  - **Scope:** `pulse_index_methods` + `pulse_index_snapshots` migration/RLS, `compute_pulse_index_snapshot()` contributor-equal composite + consistency + 95% CI + nearest-5, `lib/domain/pulse/pulse_index.dart`, client index read + `/pulse/methodology` UI rendering dimension names, `weights_version`, weights, confidence bands, and non-diagnostic caveats.
  - **Touchpoints:** `supabase/migrations/`, `supabase/tests/`, `lib/domain/pulse/pulse_index.dart`, `lib/features/pulse/{data,application,presentation}/`, `test/`
  - **Dependencies:** H1, H3 (approved methodology design), H4
  - **Review checkpoint:** `yes (publishes derived wellbeing claims)`
  - **Done check:** Unit: `flutter test test/domain` weight normalization/confidence formatting + widget tests for `/pulse/methodology` (bands, weights version, caveats, 2.0x, Light/Dark). SQL: `./supabase/tests/run.sh` (`k < 20` no row, `k >= 20` row, nearest-5, bands, read-only grants, zero anon access, consistency across prior weeks). Black-box: snapshot endpoint/read contract + methodology data.

- [ ] **H6 — End-to-end privacy checks and docs**
  - **Scope:** Adversarial small-group scenarios, including subtraction across region, country and window results; update docs and domains. Report any leak found as a blocker.
  - **Touchpoints:** `scripts/e2e-local-stack.ts`, `README.md`, `.open-factory/domains/`
  - **Dependencies:** H2, H5, H7
  - **Review checkpoint:** `yes (verifies privacy guarantees across the whole read path)`
  - **Done check:** Unit: `flutter analyze`, `flutter test`, SQL and Deno suites. Black-box: `./scripts/run-local-e2e.sh`. UI: walkthrough against the local stack.

## Ordered subtasks

- [ ] **H1 — Freeze heatmap contract and canonical-topic aggregation**
  - **Scope:** Response schema, view columns, Dart cell/trend models, shared vectors; migration that makes the refresh group by canonical topic.
  - **Touchpoints:** `lib/domain/pulse/pulse_heatmap.dart`, `supabase/migrations/`, `supabase/tests/`, `test/fixtures/`, `test/domain/`
  - **Dependencies:** 003 S1, S8
  - **Review checkpoint:** `yes (freezes response contract and privacy aggregation)`
  - **Done check:** Unit: `flutter test test/domain`, `./supabase/tests/run.sh` (19 vs 20, remainder, merged alias counted once). Black-box: view exposes no raw counts. UI: N/A.

- [ ] **H2 — `get-pulse-heatmap` Edge Function**
  - **Scope:** JWT auth, windows, drill-down, caller-country framing, `suppressed_notice`, error shapes.
  - **Touchpoints:** `supabase/functions/get-pulse-heatmap/`, `_shared/`, `_tests/`, `supabase/config.toml`
  - **Dependencies:** H1, 003 S7 (shared region derivation)
  - **Review checkpoint:** `yes (public endpoint with privacy and IP handling)`
  - **Done check:** Unit: `deno test --allow-read supabase/functions/`. Black-box: invalid parameters and auth; alias `topic_id`; 0 and 19 contributors look identical; no IP in response or logs. UI: N/A.

- [ ] **H3 — Penpot design handoff: heatmap and topic drill-down**
  - **Scope:** How cells are shown (map or ranked grid; a new map dependency needs approval), legend, window selector, "Other areas", loading/empty/offline/error states, Light and Dark.
  - **Touchpoints:** Penpot, `.open-factory/design/004-*/`
  - **Dependencies:** none
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit/Black-box: N/A. UI: design audit passes, PNG exports inspected, user approves.

- [ ] **H4 — Client data source and controllers**
  - **Scope:** Remote source, window and topic state, offline/unavailable/error states, topic labels from the cached catalog.
  - **Touchpoints:** `lib/features/pulse/{data,application}/`, `test/features/pulse/`
  - **Dependencies:** H1, 003 S9
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: fake transport for each state and out-of-order window switches. Black-box: parses the shared vectors. UI: N/A.

- [ ] **H5 — Heatmap and drill-down UI**
  - **Scope:** `/pulse/heatmap`, `/pulse/heatmap/:topicId`, legend, entry point from Pulse.
  - **Touchpoints:** `lib/features/pulse/presentation/`, `lib/core/router/app_router.dart`
  - **Dependencies:** H3 (approved), H4, 003 S11
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: widget tests per state. Black-box: suppressed areas never show `0`. UI: 2.0x text, 48dp targets, Light/Dark, readable without color, disclosure guard.

- [ ] **H6 — End-to-end privacy checks and docs**
  - **Scope:** Adversarial small-group scenarios, including subtraction across region, country and window results; update docs and domains. Report any leak found as a blocker.
  - **Touchpoints:** `scripts/e2e-local-stack.ts`, `README.md`, `.open-factory/domains/`
  - **Dependencies:** H2, H5
  - **Review checkpoint:** `yes (verifies privacy guarantees across the whole read path)`
  - **Done check:** Unit: `flutter analyze`, `flutter test`, SQL and Deno suites. Black-box: `./scripts/run-local-e2e.sh`. UI: walkthrough against the local stack.

- [ ] **H7 — Collective Wellbeing Index (BLOCKED)**
  - **Scope:** Snapshot table, job, `pulse_index.dart`, `/pulse/methodology` and its design. Split into subtasks once the method is decided.
  - **Touchpoints:** `supabase/migrations/`, `lib/domain/pulse/`, `lib/features/pulse/`
  - **Dependencies:** H6, Index method decision
  - **Review checkpoint:** `yes (publishes derived wellbeing claims)`
  - **Done check:** Not defined until the method is decided. Unit, black-box and UI checks come from the Index acceptance scenarios.

## Test plan

- **Unit / pure-Dart:** `k >= 20` distinct-contributor suppression, nearest-5 rounding, `region -> country -> omit` rollup, alias resolution, index math/weight normalization, confidence-band formatting.
- **SQL/RLS (`./supabase/tests/run.sh`):** `public_pulse_heatmap` & `pulse_index_snapshots` thresholds, rounding, read-only grants, zero anon access, contributor-equal index scoring/consistency/CI bands, alias dedupe.
- **Deno (`deno test --allow-read supabase/functions/`):** `get-pulse-heatmap` suppression, drill-down parity, IP discard, parity fixtures.
- **Local-stack E2E:** Adversarial small-cohort (`k = 19`) vs threshold (`k = 20`) heatmap queries.
- **Flutter widget / accessibility:** Suppressed/empty/offline/loading states, legend, methodology screen, colorblind-safe labels, `2.0x` text scaling, Light/Dark themes.

## Documentation impact

- **Active domains:** `cloud-sync` (`get-pulse-heatmap`, `pulse_index_snapshots`), `design-system` (Penpot Heatmap/Methodology boards & sequential color tokens).
- **ADRs:** 010, 011 (accepted).

## Rollout and rollback

- Additive `pulse_index_snapshots` migration and standalone `get-pulse-heatmap` Edge Function; can be disabled in `supabase/config.toml` without impacting spec **003** writing or Slice 2 sync.
