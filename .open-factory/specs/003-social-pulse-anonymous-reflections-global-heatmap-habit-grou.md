---
id: 003-social-pulse-anonymous-reflections-global-heatmap-habit-grou
title: Social Pulse Core — Question Pool, Encrypted Writings, Quota & Classification
status: done
created: 2026-12-29T23:37:32.454Z
updated: 2026-12-30T01:15:00.000Z
issue: 14
promotion: [context.md, domains/offline-core.md, domains/cloud-sync.md, domains/design-system.md]
---
# Social Pulse Core — Question Pool, Encrypted Writings, Quota & Classification

**Design tier:** handoff

> Part 1 of 4 for the Social Pulse program (Phases 1–2 of 6). Companion specs: **004** (Global Heatmap, Topic Trends & Wellbeing Index), **005** (Habit Groups), and **006** (Reflection Habit & Unified Ritual Home). ADRs: **008**, **009**, **010**, **011**.

## Problem

Streak Buddy (Slice 2 baseline) provides offline-first habit tracking with a zero-PII device-bound Ed25519 identity, deterministic streak engine, and optional Supabase cloud sync/claim/delete. Users currently have no private, expressive space to reflect on personal or societal questions, and the platform has no write-only encrypted reflection pipeline capable of feeding anonymized collective analytics.

Social Pulse Core establishes the shared write-side foundation — Drift v6 encrypted storage, weekly quota rules, server-managed question/topic catalogs, recovery-code/passphrase key wrapping, and transient server-side classification — without introducing feeds, comments, topic channels, human moderation queues, or breaking Slice 2's offline-first and Ed25519 device-binding invariants.

## Goals

- Ship a server-managed, offline-cached **question pool** (`self_reflection` and `societal` families) plus **free writing** with owner-only AES-256-GCM encrypted storage and a **3 newly created writings per local calendar week** quota.
- Implement **recovery-code / passphrase key wrapping** for cross-device writing decryption while keeping the Ed25519 device seed strictly device-bound (ADR 005, ADR 009).
- Classify writings **server-side in-flight** via `classify-pulse-writing` into a versioned editorial topic taxonomy without persisting or logging plaintext; return private crisis helpline resources on automated safety triggers (ADR 008, ADR 010).
- Create the server-side `pulse_classifications`, `pulse_aggregates`, and `public_pulse_heatmap` view foundation (plus `refresh_pulse_aggregates()`) so spec **004** can read privacy-safe aggregates cleanly (ADR 011).
- Deliver offline-first core UI (question browser/filters, distraction-free editor with quota indicator, private My Writings, private crisis support sheet, and recovery setup/unlock) gated behind an approved Penpot handoff.

## Non-goals

- Global heatmap, topic drill-down, `get-pulse-heatmap`, and Collective Wellbeing Index UI/jobs (covered by **spec 004**).
- Opt-in habit groups, invites, shared streaks, and membership RLS (covered by **spec 005**).
- `habits.habit_kind = 'reflection'`, `ReflectionStreakEngine`, and Unified Ritual UI (covered by **spec 006**).
- Email encryption or blind-index login (email remains exclusively in Supabase Auth OTP — D1).
- Any readable anonymous content for other users, moderators, or admins; no feed, comments, replies, public reflection profile, topic channels, anonymous chat, or 1:1 matching (D2, D8).
- Photo proofs, Supabase Storage uploads, external third-party LLM dependencies, or public web deployment as a production security boundary.

### Locked Program Decisions (D1–D10, shared across specs 003–006)

| # | Decision |
| --- | --- |
| D1 | Email encryption removed. Email stays only in Supabase Auth (OTP). Never exposed in app tables/views. |
| D2 | Thoughts readable only by their author. Server processes transient plaintext in-flight for classification; no plaintext persistence or logging. |
| D3 | Unlimited questions answered; free writing allowed; answers are expressive and extendable. |
| D4 | Cap: **3 newly created writings per local calendar week** (Monday–Sunday in device local time). Extensions/edits never consume quota. Deleting an active writing in the current week refills the slot. |
| D5 | Region granularity: **country + region** (ISO 3166-2, e.g., `IN-MH`, `US-CA`), derived from IP at an Edge Function boundary; raw IP discarded and never stored or logged. |
| D6 | Heatmap thresholds: **k >= 20** distinct contributors per topic × region cell, counts rounded to nearest 5, small cells rolled up `region -> country -> omit`. |
| D7 | Topic taxonomy: fixed editorial list stored server-side, updated frequently, versioned; retired IDs preserved via alias/merge map. Client caches list and refreshes. |
| D8 | No auto-grouping, no topic channels, no anonymous matching. Habit groups only. |
| D9 | Storage: owner-only AES-256-GCM encrypted writing bodies using a per-account random DEK; cross-device recovery via client-wrapped passphrase/recovery-code envelope (ADR 009). Ed25519 seed stays device-bound (ADR 005). |
| D10 | Habit streak and reflection streak stay **separate metrics**; optional `reflection` habit and unified ritual UI provide connection without merging scores. |

## Data model and storage contract

### 1. Drift Local Schema v6 (preserves all v5 tables)

New tables in `lib/core/database/` with transaction-scoped v5 → v6 migration and `build_runner` codegen (existing Slice 2 migration tests preserved):

- **`pulse_questions`** (pull-only catalog cache): `id TEXT PK`, `prompt TEXT NOT NULL`, `family TEXT NOT NULL` (`'self_reflection'` | `'societal'`), `default_topic_id TEXT NULL`, `locale TEXT NOT NULL DEFAULT 'en'`, `active INTEGER NOT NULL` (0/1), `sort_order INTEGER NOT NULL`, `version INTEGER NOT NULL`, `synced_at TEXT NOT NULL` (UTC ISO-8601).
- **`pulse_topics`** (pull-only taxonomy cache): `id TEXT PK`, `label TEXT NOT NULL`, `description TEXT NULL`, `active INTEGER NOT NULL` (0/1), `alias_of TEXT NULL` (cycle-free canonical topic ID), `version INTEGER NOT NULL`, `synced_at TEXT NOT NULL`.
- **`pulse_writings`** (owner-only encrypted entries):
  - `id TEXT PK` (client-generated UUID v4)
  - `author_id TEXT NOT NULL` (local `anonymous_id` or bound `auth.uid()` when synced)
  - `question_id TEXT NULL` (`NULL` = free writing)
  - `body_ciphertext TEXT NOT NULL` (base64url AES-256-GCM ciphertext)
  - `body_nonce TEXT NOT NULL` (base64url 96-bit unique nonce)
  - `cipher_version INTEGER NOT NULL DEFAULT 1`
  - `topic_ids_json TEXT NULL` (derived topic IDs JSON array; `NULL` until classified)
  - `week_key TEXT NOT NULL` (immutable local calendar Monday `YYYY-MM-DD` computed once at creation)
  - `created_at TEXT NOT NULL`, `updated_at TEXT NOT NULL`, `deleted_at TEXT NULL` (UTC ISO-8601)
  - `sync_state TEXT NOT NULL` (`'local_only'` | `'pending'` | `'synced'` | `'error'`)
  - `revision INTEGER NOT NULL DEFAULT 0` (server-assigned by `pulse_push`; 0 = never pushed), `classified_revision INTEGER NULL` (last revision given a terminal classify outcome: ok, crisis or rejected)
  - Index: `idx_pulse_writings_week_active ON pulse_writings(week_key, deleted_at)`.
- **`pulse_drafts`**: `id TEXT PK` (writing ID), `body_ciphertext`, `body_nonce`, `cipher_version`, `updated_at`. Local only, never synced, never counted in quota.
- **`cloud_account.last_pulse_rev INTEGER NOT NULL DEFAULT 0`** (new column; `pulse_pull` cursor, reset on disconnect or user switch).
- **Bundled catalog seed** (`assets/pulse/catalog.json`, same IDs and versions as the SQL seed) so questions work offline and in `CloudMode.unavailable`.
- **`pulse_key_envelope_meta`** (local metadata only; raw DEK lives solely in OS secure storage under `streak_buddy.pulse.dek_v1`): `id TEXT PK` (singleton `'local'`), `envelope_version INTEGER NOT NULL`, `has_recovery_envelope INTEGER NOT NULL` (0/1), `synced_at TEXT NULL`.
- **`sync_outbox` new entity types**: `'pulse_writing_upsert'`, `'pulse_writing_delete'`. Payloads carry ciphertext + metadata only (never plaintext). Catalogs (`pulse_questions`, `pulse_topics`) are pull-only.
- **Backup exclusion**: Keep existing `<Documents>/streak_buddy/` directory exclusion covering the SQLite DB and sidecars (`-journal`, `-wal`, `-shm`). Never persist DEK or recovery secrets in SQLite.

### 2. Supabase Postgres Migrations (new, after `20261228000005_revoke_view_write_privileges.sql`)

Every new table enables RLS with deny-by-default (`REVOKE ALL FROM PUBLIC, anon, authenticated` before explicit minimal grants). Views use `security_barrier = true` and revoke write privileges (migration 005 lesson).

- **`pulse_questions`**: read-only `SELECT` to `authenticated`; editorial writes restricted to `service_role`; seeded with initial `en` pool.
- **`pulse_topics`**: read-only `SELECT` to `authenticated`; versioned; `alias_of` self-reference FK with cycle-guard trigger; writes restricted to `service_role`.
- **`pulse_writings`**: `id uuid PK`, `author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE`, `question_id text NULL REFERENCES pulse_questions(id)`, `body_ciphertext text NOT NULL`, `body_nonce text NOT NULL`, `cipher_version int NOT NULL DEFAULT 1`, `week_key date NOT NULL`, `revision int NOT NULL DEFAULT 1`, `created_at`, `updated_at timestamptz NOT NULL`, `deleted_at timestamptz NULL`, `server_rev bigint NOT NULL`. RLS owner-only `SELECT`; **no direct `INSERT`/`UPDATE`/`DELETE` grants** (writes only via `pulse_push`, ADR 013). No view selects `body_ciphertext` or `body_nonce`.
- **`pulse_key_envelopes`**: `user_id uuid PK REFERENCES auth.users(id) ON DELETE CASCADE`, `wrapped_dek_ciphertext text NOT NULL`, `wrapped_dek_nonce text NOT NULL`, `kdf_alg text NOT NULL`, `kdf_params_json jsonb NOT NULL`, `kdf_salt text NOT NULL`, `envelope_version int NOT NULL DEFAULT 1`, `updated_at timestamptz NOT NULL`. RLS owner-only `SELECT`, `INSERT`, `UPDATE`.
- **`pulse_classifications`**: `writing_id uuid NOT NULL REFERENCES pulse_writings(id) ON DELETE CASCADE`, `revision int NOT NULL`, `topic_ids text[] NOT NULL`, `region_code text NOT NULL`, `classified_at timestamptz NOT NULL`, `deleted_flag boolean NOT NULL DEFAULT false`. PK: `(writing_id, revision)`. Unreachable by `anon`/`authenticated`; written only by `service_role` / `SECURITY DEFINER` RPC.
- **`pulse_aggregates`**: `topic_id text NOT NULL`, `region_code text NOT NULL`, `region_level text NOT NULL` (`'region'` | `'country'`), `period_key text NOT NULL` (`'7d'`, `'30d'`, `'all'` rolling windows, or `YYYY-Www` for trends; distinct contributors cannot be summed from smaller buckets), `contributor_count int NOT NULL`, `writing_count int NOT NULL`, `updated_at timestamptz NOT NULL`. PK `(topic_id, region_code, period_key)`. Country rows count only the **residual** from sub-regions with `< 20` contributors (plus country-only data), so subtracting emitted regions reveals nothing. No direct client access.
- **`pulse_rate_limits`**: `user_id uuid`, `window_start timestamptz`, `request_count int`; PK `(user_id, window_start)`; `service_role` only.
- **`public_pulse_heatmap` view** (`security_barrier = true`, `REVOKE ALL` then `GRANT SELECT TO authenticated`): exposes only rows with `contributor_count >= 20`, counts rounded to nearest 5. Rollup is computed by `refresh_pulse_aggregates()`; consumed by spec **004**.

### 3. Pure-Dart Domain (`lib/domain/pulse/`)

Zero imports from `flutter`, `material_ui`, `drift`, `supabase`, Riverpod, GoRouter, `dart:io`, `dart:ffi`, or `dart:ui` (enforced by `test/domain/domain_boundary_test.dart`):

- `pulse_models.dart`: `PulseQuestion`, `PulseTopic`, `PulseWritingMetadata`, `PulseClassificationResult`, `PulseHelplineResource`.
- `pulse_quota.dart`: `weekKeyForLocalDate(LocalDate)`, `evaluateWeeklyQuota(activeWritings, currentLocalWeekKey)`, create/delete refill, extension exemption, timezone-shift invariant.
- `pulse_topics.dart`: taxonomy validation, cycle-safe `resolveCanonicalTopicId(topicId, topics)`.
- Shared parity fixtures: `test/fixtures/pulse_quota_vectors.json` and `test/fixtures/pulse_taxonomy_vectors.json` (Dart + Deno + SQL).

### 4. Client Feature Layout & Routes

- `lib/features/pulse/{data,application,presentation}/`: Drift DAOs, `PulseEncryptionService` (AES-256-GCM + AAD + recovery wrap), remote data source, Riverpod controllers (catalog, editor, quota, My Writings, recovery), UI screens.
- Routes in `lib/core/router/app_router.dart` (behind existing Device-Loss Disclosure guard): `/pulse`, `/pulse/questions`, `/pulse/write`, `/pulse/writings`, `/pulse/writings/:id`, `/pulse/recovery`.

## Public contracts and boundaries

### Edge Functions (`verify_jwt = true`, zero external runtime deps, reusing `supabase/functions/_shared/`)

1. **`POST /functions/v1/classify-pulse-writing`**
   - **Auth:** Bearer Supabase JWT + Ed25519 `SignedPayload` envelope (`purpose: "pulse_classify"`, `public_key_b64`, `signature_b64`, `payload_utf8`, `nonce`, `issued_at` within ±10 min).
   - **Payload:** `writing_id` (UUID v4), `revision` (int >= 1), `is_new` (bool), `question_id` (nullable string), `week_key` (`YYYY-MM-DD` Monday), `created_at` (ISO-8601 UTC), `body_text` (transient plaintext, max 10,000 chars — **never logged or persisted**).
   - **Validation & enforcement:**
     - `week_key` must be a valid Monday matching the Monday of `created_at` shifted within `[-14h, +14h]`; otherwise `422 invalid_week_key`.
     - The stored writing must exist, belong to the caller, be non-deleted and be at the submitted `revision`; otherwise `404 writing_not_found` or `409 stale_revision`. Quota is enforced by `pulse_push`, not here.
     - Rate limit per identity/device (20 requests / 10 min); exceeded returns `429 rate_limited`.
     - Deterministic safety pass on transient `body_text`:
       - Self-harm/crisis match → `200` with `safety_status: "crisis_support"`, `topic_ids: []`, private region-appropriate `helplines[]` (static versioned map: `IN`, `US`, `GB`, `CA`, `AU` + `GLOBAL` fallback). No classification row is written and no text is echoed.
       - Threats/harassment/spam match → `422 submission_rejected`; never aggregated.
     - Deterministic weighted keyword/phrase classifier against active `pulse_topics` → `primary_topic_id`, optional `secondary_topic_id`, `confidence`.
     - Coarse region derived from IP geo headers at boundary (ISO 3166-2 or country; `ZZ` fallback locally); raw IP discarded immediately.
     - Idempotent write to `pulse_classifications` keyed by `(writing_id, revision)`.
   - **Response (`200 OK`):** `{ writing_id, revision, topic_ids, confidence, safety_status: "ok" | "crisis_support", helplines?: [{ country, name, contact, url }], classified_at }`. Never echoes `body_text`.

2. **RPC `pulse_catalog(p_questions_since_v int, p_topics_since_v int)`** (`authenticated`)
   - Returns `pulse_questions` and `pulse_topics` rows with `version > since_v`, including retired topics (`active = false`, `alias_of != null`).

3. **Refresh RPC `refresh_pulse_aggregates()` (`service_role` only)**
   - Recomputes `pulse_aggregates` from non-deleted writings joined to the classification whose `revision` equals the writing's current `revision`. Scheduled hourly with `pg_cron`; tests call it directly.

4. **RPC `pulse_push(p_device_public_key text, p_events jsonb)`** (`authenticated`, `SECURITY DEFINER`, `SET search_path = ''`)
   - Same device/auth context checks as `sync_push`. Events: `{event_id, operation: 'upsert'|'delete', writing}`; `author_id` comes from `auth.uid()`.
   - Per-event result: `applied` with server `revision`, or `rejected` with `weekly_quota_exceeded`, `invalid_week_key` or `invalid_payload`. Applying a replayed event is a no-op.
   - Newer `updated_at` wins, a tombstone wins ties, `week_key` and `created_at` are immutable. A new row is rejected when 3 non-deleted rows already exist for `(user, week_key)`.
5. **RPC `pulse_pull(p_device_public_key text, p_since_rev bigint, p_limit int)`** returns the caller's writings, including tombstones, in `server_rev` order.
6. **Account lifecycle** — `claim_account_merge` moves the source user's `pulse_writings` to the target (never dropping rows, even above 3 per week) and moves the source key envelope only if the target has none. `delete-cloud-account` (both scopes) deletes the caller's writings, classifications, key envelope and rate-limit rows.
7. **Key-wrap envelope**
   - Owner-scoped PostgREST read/upsert on `pulse_key_envelopes` (RLS `auth.uid() = user_id`). No plaintext DEK endpoint exists.

### Error Shapes

Consistent with Slice 2 `_shared/http.ts`: JSON `{ error: { code: string, message: string } }`. Never includes `body_text`, raw IP, DEK, or session tokens.

## Behavioral invariants and state transitions

- **Weekly quota (D4):** `week_key` = local calendar Monday `YYYY-MM-DD` computed **once at creation** and stored immutably; timezone/DST changes never rewrite it. Active count = rows with `week_key == currentLocalWeekKey AND deleted_at IS NULL`. Create allowed iff count `< 3`. Free writing and question answers share the 3/week cap. Editing/extending an existing writing is always allowed. Soft-deleting an active current-week writing immediately refills the slot. Offline multi-device overflow: the server accepts creations in arrival order up to 3 per `week_key` (a device drains in `created_at` order). A rejected writing stays on the device as `local_only` and is retried only after a slot for that `week_key` is freed by a delete.
- **Delete aggregate exclusion (ADR 011):** Soft-deleting a synced writing emits `pulse_writing_delete`. Its prior aggregate contribution is excluded on the next `refresh_pulse_aggregates()` run (re-checking `k >= 20` and rounding).
- **Encryption & recovery (ADR 009):** Fresh random 96-bit AES-GCM nonce per write. AAD binds `writing_id || cipher_version` (ADR 012). If a claim or sign-in finds an account key that differs from the device key, the device keeps its key, holds pulse pushes, and after unlock re-encrypts its writings (resumable, idempotent). Ed25519 seed stays strictly device-bound (ADR 005). New-device sign-in with an existing `pulse_key_envelopes` row shows a truthful locked state until unlocked with the recovery code/passphrase.
- **Taxonomy alias (ADR 010):** Retired topics are never deleted; readers follow `alias_of` to canonical root with a cycle guard.
- **Offline-first & disclosure:** All routes remain behind GoRouter's Device-Loss Disclosure guard. Question browsing, encrypted writing, editing, deletion, and quota enforcement work fully offline.

## UX and interaction nuances

Design tier: handoff

Requires **Penpot** design exploration, PNG export inspection, and explicit user approval before modifying Flutter UI code (per active `design-system` domain gate).

### Layer 1 — Universal UX & User Flows

- **Question Pool & Free Write (`/pulse/questions`):** Filter by family (`All`, `Self-reflection`, `Societal`) and active topic chip. Prominent calm **Weekly Quota Indicator** (`0 / 3` .. `3 / 3 used this week`) noting unlimited edits and delete refill. Persistent **Free write** entry with no forced topic picker. At `3 / 3`, "New writing" disables cleanly with an explainer pointing to **"Extend an existing writing"**.
- **Writing Editor (`/pulse/write`, `/pulse/writings/:id`):** Distraction-free editor, optional question header, live character counter (max 10,000), autosave draft protection, **"Only you can ever read this"** assurance badge. Create mode (1 slot) vs extend/edit mode (0 slots). Delete confirmation sheet explains permanent removal after sync, immediate slot refill, and next-refresh aggregate exclusion.
- **Private Crisis Support Sheet:** When `safety_status == "crisis_support"`, shows calm, non-judgmental private helpline sheet tailored to region with copy/call links. Never uses alarmist red banners or implies anyone else saw the text. (Server-side detection only in this slice; offline/local-only users are not scanned on-device.)
- **My Writings (`/pulse/writings`):** Author-only list grouped by week, client-side search over decrypted local text (only when unlocked), sync status indicator (`Local`, `Pending`, `Synced`). Locked state on new device prompts recovery code/passphrase without exposing ciphertext noise.
- **Recovery Setup & Unlock (`/pulse/recovery`):** Generate formatted recovery code (with "I saved this" confirmation) or set passphrase; clearly discloses losing both device and recovery secret permanently locks old ciphertext.

### Layer 2 — Slate Kinetic Platform Proposals

- Reuse Material 3 (`package:material_ui/material_ui.dart`), `ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, `StreakBuddyRadii`, and existing `Sb*` primitives (`SbSurfaceCard`, `SbInfoBanner`, `SbSyncStatusRow`, `SbConfirmationSheet`).
- Dual-theme Light / Dark / System; tabular numerals on quota counters; `>= 48x48dp` targets; unclipped at `2.0x` text scaling; `SafeArea`, keyboard insets, and `MediaQuery.disableAnimations`; responsive breakpoints (`< 600dp`, `600..839dp`, `>= 840dp`).
- Zero hardcoded hex colors or spacing literals inside `lib/features/pulse/presentation/`.

## Non-functional requirements and security

- **Zero plaintext leakage:** Negative tests verify no plaintext `body_text` appears in DB columns, Edge Function logs, error payloads, or HTTP responses.
- **RLS deny-by-default:** All new tables enable RLS and revoke default `PUBLIC, anon, authenticated` writes; views use `security_barrier = true` with `REVOKE ALL` before `GRANT SELECT TO authenticated`.
- **Cryptography:** AES-256-GCM via `cryptography` package; unique 96-bit nonce per write; AAD binding; DEK strictly in OS secure storage (`resetOnError: false`, `first_unlock_this_device`); versioned KDF (Argon2id, parameters stored in the envelope) with random salt.
- **IP privacy:** Raw IP discarded immediately in Edge Functions; only coarse region code stored.
- **Edge Function hygiene:** Zero external runtime deps, canonical base64url round-trip validation, rate limiting (20 req / 10 min per identity/device).
- **Domain purity:** `lib/domain/pulse/` passes `domain_boundary_test.dart`.

## Approach and alternatives

Combines Phase 1 (local-first) and Phase 2 (cloud/classification) into a single spec so Drift v6, outbox wire contracts, encryption envelope/AAD, and classification payloads are frozen once — matching Slice 2's proven vertical-slice shape. Governed by **ADR 008** (write-only in-flight classification), **ADR 009** (recovery-code/passphrase key wrap preserving ADR 005 Ed25519 separation), **ADR 010** (versioned topic taxonomy + alias map), and **ADR 011** (aggregate privacy foundation).

## Acceptance scenarios

- [ ] Happy path: given an offline user with cached questions, when they filter by `societal`, pick one, and save, then an AES-256-GCM encrypted row is stored in `pulse_writings`.
- [ ] Happy path: given a valid JWT + Ed25519 signed payload submitted to `classify-pulse-writing`, when classification completes, then `pulse_classifications` stores only `topic_ids` and coarse `region_code`, with zero plaintext in DB, logs, or response.
- [ ] Boundary case: given 3 new writings created (mix of question answers and free writes) in the current local Mon–Sun week, when a 4th new writing is attempted, then quota reads `3 / 3` and creation is blocked.
- [ ] Boundary case: given quota is `3 / 3`, when the user edits/extends an existing writing, then the edit succeeds with a fresh random 96-bit nonce and quota remains `3 / 3`.
- [ ] Boundary case: given quota is `3 / 3`, when the user soft-deletes an active current-week writing, then quota immediately drops to `2 / 3` and permits a new writing.
- [ ] Edge case: given a writing created Monday `00:15` local time, when the device timezone shifts behind UTC so UTC date is Sunday, then the stored `week_key` remains unchanged.
- [ ] Failure / security path: given PostgREST queries by `anon` or another authenticated user on `pulse_writings` / `pulse_key_envelopes`, when executed, then 0 rows are returned (RLS denial).
- [ ] Failure / quota path: given 3 synced active writings in a `week_key`, when `pulse_push` receives a 4th new writing, then that event is rejected with `weekly_quota_exceeded` and server state is untouched.
- [ ] Failure / safety path: given a crisis keyword submission, when submitted to `classify-pulse-writing`, then the response returns `safety_status: "crisis_support"` with private region `helplines[]` and contributes nothing to `pulse_aggregates`.
- [ ] Failure / recovery path: given a new device signing into a claimed account, when the user enters a wrong recovery passphrase, then decryption fails cleanly without wiping local data; entering the correct recovery code/passphrase unwraps the DEK and decrypts prior writings.
- [ ] Edge / delete path: given a synced writing is soft-deleted, when `refresh_pulse_aggregates()` runs, then that writing's prior contribution is excluded from `pulse_aggregates`.
- [ ] Security path: a direct PostgREST `INSERT` or `UPDATE` on `pulse_writings` is denied.
- [ ] Account path: writings created before cloud bind or claim still decrypt afterwards.
- [ ] Key conflict path: claiming an account with a different key keeps local writings pending until unlock, then re-encrypts and syncs them without loss.
- [ ] Delete path: `delete-cloud-account` removes all server pulse rows and keeps local writings.
- [ ] Privacy boundary: a country cell never includes contributors from regions already emitted.

## Open questions and decisions log

| Question | Decision | Status |
| --- | --- | --- |
| D9 key management vs ADR 005 Ed25519 separation | Per-account AES-256-GCM DEK wrapped via passphrase/recovery code in `pulse_key_envelopes`; local-only fallback (ADR 009). | `confirmed` |
| Delete aggregate behavior | Exclude deleted writing on next `refresh_pulse_aggregates()` run; immediate quota refill (ADR 011). | `confirmed` |
| Server `week_key` plausibility window | Valid Monday matching `created_at` shifted within `[-14h, +14h]` (covers UTC-12..UTC+14). | `assumed` |
| Baseline crisis helpline source | Static versioned map (`IN`, `US`, `GB`, `CA`, `AU` + `GLOBAL` fallback). | `assumed` |
| Spec boundary | Phases 1–2 only; Heatmap/Index in **004**, Habit Groups in **005**, Reflection Habit/Ritual in **006**. | `confirmed` |
| Write path | Dedicated `pulse_push` / `pulse_pull` RPCs (ADR 013). | `confirmed` |
| AAD binding | Excludes `author_id` (ADR 012). | `confirmed` |
| Claim with two keys | Unlock account key, then re-encrypt local writings (ADR 012). | `confirmed` |
| KDF | Argon2id. | `assumed` |
| Aggregate periods and refresh | Rolling `7d`/`30d`/`all` plus ISO weeks; hourly `pg_cron`. | `assumed` |
| Crisis support for offline or local-only users | Online-only for now: automated detection runs strictly server-side in `classify-pulse-writing`; offline/local-only limitation documented. | `confirmed` |
| Country rollup counting | Country cell counts only contributors from suppressed sub-regions and country-only data (differencing protection). Spec 004 wording must match. | `assumed` |

## Subtasks

> Ordered plan. S1 freezes shared contracts. Spec must be `approved` before implementation. UI subtasks (S11, S12) wait for explicit user approval of the S2 design.

### Dependencies and parallelism
- S2 (design) can start immediately, alongside S1.
- After S1: **S3** (crypto) and **S5** (server schema) run in parallel.
- After S3: S4. After S5: **S6** and **S8** run in parallel; then S7 after S6.
- S9 after S4, S6, S7. S10 after S3, S7, S9. S11 after S2, S4. S12 after S9, S10, S11. S13 last.

## Ordered subtasks

- [ ] **S1 — Freeze contracts, Drift v6 and parity fixtures**
  - **Scope:** Pure-Dart models, quota and alias rules; wire types for `pulse_push`, `pulse_pull`, `pulse_catalog`, classify; error codes; AAD encoding; Drift v6 tables and columns. Make the existing `sync_push` drain skip pulse outbox rows so they are never dead-lettered.
  - **Touchpoints:** `lib/domain/pulse/`, `lib/core/database/`, `lib/features/sync/data/outbox_store.dart`, `test/fixtures/pulse_*.json`, `test/domain/`, `test/core/database/`
  - **Dependencies:** none
  - **Review checkpoint:** `yes (freezes schema and shared contracts)`
  - **Done check:** Unit: `dart run build_runner build --delete-conflicting-outputs`, `flutter analyze`, `flutter test` (populated v5→v6 migration, quota vectors, alias cycles, domain boundary, pulse rows untouched by drain). Black-box: fixtures usable by Deno and SQL. UI: N/A.

- [ ] **S2 — Penpot design handoff for core Pulse screens**
  - **Scope:** Question browser, editor with quota, My Writings (incl. locked), recovery setup/unlock, crisis sheet, delete confirmation; Light and Dark.
  - **Touchpoints:** Penpot, `.open-factory/design/003-*/`
  - **Dependencies:** none
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit/Black-box: N/A. UI: design audit passes, PNG exports inspected, user approves.

- [ ] **S3 — Encryption service, key store and recovery wrapping**
  - **Scope:** DEK lifecycle, AES-256-GCM, Argon2id wrap/unwrap, recovery-code format, resumable re-encrypt primitive.
  - **Touchpoints:** `lib/features/pulse/data/`, `lib/core/crypto/`, `test/features/pulse/`
  - **Dependencies:** S1
  - **Review checkpoint:** `yes (cryptography and key storage)`
  - **Done check:** Unit: round-trip, unique nonces, wrong AAD/key/passphrase fail without data loss, no key material in errors. Black-box: fixed vectors. UI: N/A.

- [ ] **S4 — Local writing repository, quota and catalog seed**
  - **Scope:** Create/extend/delete in one Drift transaction with outbox event; encrypted draft autosave; quota; bundled catalog; Riverpod controllers.
  - **Touchpoints:** `lib/features/pulse/{data,application}/`, `assets/pulse/`, `pubspec.yaml`
  - **Dependencies:** S1, S3
  - **Review checkpoint:** `yes (atomic persistence and quota state)`
  - **Done check:** Unit: 3-cap, delete refill, extension, timezone shift, ciphertext-only DB and outbox. Black-box: repository scenarios offline. UI: N/A.

- [ ] **S5 — Supabase tables, RLS and catalog seed**
  - **Scope:** All pulse tables, grants, taxonomy cycle guard, seed matching the bundled catalog, `pulse_catalog`.
  - **Touchpoints:** `supabase/migrations/`, `supabase/tests/`
  - **Dependencies:** S1
  - **Review checkpoint:** `yes (RLS and permission boundaries)`
  - **Done check:** Unit: `./supabase/tests/run.sh`. Black-box: anon and other-user reads return nothing; direct writes denied. UI: N/A.

- [ ] **S6 — `pulse_push` / `pulse_pull` and account lifecycle**
  - **Scope:** Both RPCs, quota and conflict rules; extend `claim_account_merge` and `delete-cloud-account`.
  - **Touchpoints:** `supabase/migrations/`, `supabase/functions/delete-cloud-account/`, `supabase/functions/_shared/`, tests
  - **Dependencies:** S5
  - **Review checkpoint:** `yes (security definer, merge and destructive deletion)`
  - **Done check:** Unit: SQL and Deno tests for quota, replay, tombstones, merge above cap, deletion. Black-box: RPC calls with real sessions; Slice 2 tests still pass. UI: N/A.

- [ ] **S7 — `classify-pulse-writing` Edge Function**
  - **Scope:** Signed auth, ownership/revision check, rate limit, safety rules, helplines, classifier, region, idempotent write.
  - **Touchpoints:** `supabase/functions/classify-pulse-writing/`, `_shared/`, `_tests/`, `supabase/config.toml`
  - **Dependencies:** S5, S6
  - **Review checkpoint:** `yes (handles transient plaintext)`
  - **Done check:** Unit: `deno test --allow-read supabase/functions/`. Black-box: every error code; no plaintext or IP in responses or logs. UI: N/A.

- [ ] **S8 — Aggregate refresh and heatmap view**
  - **Scope:** `refresh_pulse_aggregates()`, residual rollup, rounding, view, `pg_cron` schedule. Tests insert classification rows directly.
  - **Touchpoints:** `supabase/migrations/`, `supabase/tests/`, fixtures
  - **Dependencies:** S5
  - **Review checkpoint:** `yes (privacy thresholds)`
  - **Done check:** Unit: k=19/20, distinct contributors, residual rollup, deleted and stale revisions excluded. Black-box: view never exposes raw counts. UI: N/A.

- [ ] **S9 — Client sync, classification and catalog refresh**
  - **Scope:** Route pulse outbox rows to `pulse_push`, apply `pulse_pull`, classify after push, quota rejection handling, cursor reset.
  - **Touchpoints:** `lib/features/sync/`, `lib/features/pulse/data/`
  - **Dependencies:** S4, S6, S7
  - **Review checkpoint:** `yes (stateful concurrent sync)`
  - **Done check:** Unit: fake-transport tests for retry, offline replay, pending local protection, no reclassify loop. Black-box: Slice 2 sync tests unchanged. UI: N/A.

- [ ] **S10 — Recovery envelope and account key flows**
  - **Scope:** Upload/fetch envelope, locked state, unlock, key-conflict re-encrypt, claim and sign-in hooks.
  - **Touchpoints:** `lib/features/pulse/`, `lib/features/account/`
  - **Dependencies:** S3, S6, S9
  - **Review checkpoint:** `yes (key handling across account changes)`
  - **Done check:** Unit: new device unlock, wrong secret, interrupted re-encrypt resumes, pushes held until unlock. Black-box: claim with and without existing envelope. UI: N/A.

- [ ] **S11 — Writing UI**
  - **Scope:** Question browser, editor, quota indicator, delete confirmation, My Writings, routes and entry point.
  - **Touchpoints:** `lib/features/pulse/presentation/`, `lib/core/router/app_router.dart`
  - **Dependencies:** S2 (approved), S4
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: widget tests. Black-box: offline create/extend/delete. UI: 2.0x text, 48dp targets, Light/Dark, disclosure guard.

- [ ] **S12 — Recovery, locked and crisis support UI**
  - **Scope:** Recovery setup/unlock, locked state, sync status, crisis sheet.
  - **Touchpoints:** `lib/features/pulse/presentation/`
  - **Dependencies:** S9, S10, S11
  - **Review checkpoint:** `yes (recovery and safety workflows)`
  - **Done check:** Unit: widget tests per state. Black-box: full recovery flow. UI: accessibility checks and device/emulator walkthrough.

- [ ] **S13 — End-to-end, privacy negatives and docs**
  - **Scope:** Extend local E2E; scan DB, logs and responses for plaintext; update README, context and domains.
  - **Touchpoints:** `scripts/e2e-local-stack.ts`, `README.md`, `.open-factory/{context.md,domains/}`
  - **Dependencies:** S1–S12
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: `flutter analyze`, `flutter test`, SQL and Deno suites. Black-box: `./scripts/run-local-e2e.sh`. UI: end-to-end walkthrough.

## Test plan

- **Unit / pure-Dart:** Quota calendar rules, delete refill, extension exemption, immutable `week_key`, timezone shifts, taxonomy alias chains & cycle guards, parity fixtures.
- **Drift & backup tests:** v5 → v6 migration preserving all Slice 2 rows/outbox events, DAO queries, outbox payload minimization, backup exclusion invariants.
- **Supabase SQL/RLS (`./supabase/tests/run.sh`):** Owner-only `pulse_writings` / `pulse_key_envelopes`, no body columns in views, `public_pulse_heatmap` `k >= 20` + rounding + rollup, `REVOKE ALL` write protection, deny-by-default grants.
- **Deno (`deno test --allow-read supabase/functions/`):** Signed payload verification, `week_key` plausibility, stale revision and ownership checks, rate limiting, safety/helpline response, deterministic classifier, idempotency, no-plaintext-logging assertions, IP discard, parity fixtures.
- **Local-stack E2E (`./scripts/run-local-e2e.sh`):** Create → classify → refresh → delete refill → exclude on refresh → recovery envelope unwrap.
- **Flutter widget / accessibility:** Question browser, editor quota indicator & crisis sheet, My Writings locked/unlocked states, `2.0x` text scaling, `>= 48dp` targets, Light/Dark themes.
- **Privacy negative tests:** Zero plaintext in ciphertext columns, Edge Function logs, error bodies, and HTTP responses.

## Documentation impact

- **Active domains to promote upon completion:** `offline-core` (Drift v6, local pulse tables/routes), `cloud-sync` (new migrations, `classify-pulse-writing`, `pulse_key_envelopes`, `refresh_pulse_aggregates`), `design-system` (Penpot Core Social Pulse boards & widgets).
- **ADRs:** 008, 009, 010, 011 (accepted).
- **Repo/context:** Update `.open-factory/context.md`, `.env` placeholder docs, and `README.md` with Social Pulse local test commands.

## Rollout and rollback

- Additive Drift v6 and Supabase migrations over Slice 2 v5; existing habit/check-in/sync flows untouched when pulse tables are empty.
- Works gracefully in `CloudMode.unavailable` (local encrypted writing, seeded catalog, quota).
- Rollback: disable `classify-pulse-writing` via `supabase/config.toml` without impacting Slice 2 sync; additive tables remain dormant.