# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Reflection Habit & Unified Ritual Home Complete (Spec 006 / Issue #16) + Social Pulse Core, Heatmap & Wellbeing Index (Specs 003/004 / Issues #14–#15)
- **Offline-first local persistence:** Drift (SQLite) schema v8 with 19 tables (8 Slice 1/2 core + `reflection_activity_days` + 5 Social Pulse tables + 5 Spec 005 Habit Groups read-only cache tables), client-generated UUID v4 keys for user-authored syncable entities, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, `habit_pause_periods`, v7 `habits.habit_kind` (`standard`/`reflection`, create-only and immutable) and `reflection_activity_days` (local date-only reflection log with `synced_at`), a `cloud_account` singleton (v5 `primary_handle`, v6 `last_pulse_rev`), a transactional `sync_outbox` (with v4 retry/dead-letter columns and `idx_sync_outbox_drain`), 5 Social Pulse tables (`pulse_questions`, `pulse_topics`, `pulse_writings` with `idx_pulse_writings_week_active`, `pulse_drafts`, `pulse_key_envelope_meta`), and v8 additive group cache tables (`habit_groups`, `habit_group_members` with partial active/owner unique indexes, `habit_group_links`, `habit_group_checkins`, `habit_group_invites`; zero new `sync_outbox` entity types per ADR 015). Android backup is disabled; iOS excludes `<Documents>/streak_buddy/` (plus sidecars) from iCloud backup. Heatmap, trend, and methodology data are remote-read only (no client heatmap cache in Spec 004).
- **Zero-PII anonymous identity & encrypted reflections:** Device-bound Ed25519 keypair in OS secure storage (`streak_buddy.identity.ed25519_seed_v1`), Supabase sessions in `streak_buddy.cloud.session_v1`, and a separate random 256-bit AES-GCM DEK in `streak_buddy.pulse.dek_v1` (with `pending_dek_v1` rotation slot) for owner-only encrypted writings, ADR 012 AAD (`writing_id|cipher_version`), Argon2id recovery-code/passphrase key wrap (`pulse_key_envelopes`), and immutable 3/week local calendar quota.
- **Optional Supabase cloud layer:** Absent/no-op (`CloudMode.unavailable`) when `SUPABASE_URL`/`SUPABASE_ANON_KEY` are not configured. Includes Slice 2 tables/views/RPCs (`sync_push`, `sync_pull`, `claim_account_merge`) plus Social Pulse tables (deny-by-default RLS), `pulse_push`/`pulse_pull`/`pulse_catalog`/`refresh_pulse_aggregates` RPCs, Spec 006 immutable `habit_kind` through `sync_push`/`sync_pull`/`claim_account_merge` and `pulse_activity_sync` (authenticated-only, same auth/device checks as `pulse_push`, membership union of caller-scoped date-only reflection activity with sorted `{"dates": ["YYYY-MM-DD", ...]}` return, 1,000-date limit, `[0001-01-01, UTC+1]` date bounds; `claim_account_merge` unions dates; `delete-cloud-account` removes server dates), `public_pulse_heatmap` (`security_barrier`, `k >= 20`, nearest-5 rounding, residual country rollup), `public_pulse_heatmap_trend` (`service_role`-only global per-ISO-week topic trends), `pulse_index_methods` (versioned `v1` method/weights, read-only for authenticated) and `pulse_index_snapshots` (weekly complete-UTC-ISO-week index rows for `GLOBAL` and `k >= 20` countries), service-role `compute_pulse_index_snapshot` (contributor-equal composite, 95% CI bands, nearest-5 rounding, guarded weekly `pg_cron`), and zero-dependency Web Crypto Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`). `get-pulse-heatmap` enforces Bearer JWT auth, `7d`/`30d`/`all` windows, canonical alias drill-down (`trend[]` capped at 12 complete ISO weeks, `top_regions[]` capped at 5), caller-country framing/`suppressed_notice`, raw-IP non-disclosure, and server-side `k >= 20` + nearest-5 counts with no raw aggregate columns. Spec 005 G1 adds six additive Habit Groups tables (`habit_groups`, `habit_group_members`, `habit_group_checkins`, `habit_group_invites`, `habit_group_links`, service-role-only `habit_group_join_attempts`) with `REVOKE ALL`, RLS deny-by-default, membership/owner-scoped reads, and zero Pulse references; RPC bodies, check-in projection, pull, and account lifecycle follow in G3/G4.
- **Reflection habit & activity-date sync (Spec 006 / ADR 014):** `reflection_activity_days` is a date-only local log; a successful local create/extend records today's local date in the same Drift transaction (delete, drafts, sync pulls, and re-encryption record nothing) and then checks in every active `reflection` habit after commit (check-in failure never rolls back the writing; archived habits are skipped; undo works as any check-in). `PulseSyncEngine` pushes only `synced_at IS NULL` dates (chunked at 1,000 per RPC call) and always reconciles the full sorted `{"dates": ["YYYY-MM-DD", ...]}` server union in one Drift transaction (insert missing dates, refresh `synced_at`, never delete local dates or write other tables). It runs after startup session restore, on app resume, after cloud enable/claim/sign-in, and after writing create/extend/delete; `CloudMode.unavailable`, absent `cloud_account`, and `local_only` accounts are zero-network no-ops. `pulse_activity_sync` accepts only finite dates in `[0001-01-01, UTC today + 1]`. Cloud deletion removes server rows but intentionally keeps local dates and `synced_at` (device-local; not auto-re-uploaded to later accounts). Migration `20261231000006_reflection_activity_bounds.sql` adds the `[0001-01-01, UTC+1]` date bounds; `005`/`006` were never deployed to any environment, so no pre-existing below-`0001-01-01` rows require backfill. Triggers arriving during an in-flight pulse sync coalesce into one bounded follow-up cycle, and app resume events are ignored until startup session restore completes.
- **Deterministic streaks, quota & merge rules:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields, pure-Dart `StreakEngine`, independent pure-Dart weekly `ReflectionStreakEngine` (Monday–Sunday weeks, open current week, no shields, zero cross-impact with habit streaks per D10), 7 monotonic milestone badges, pure-Dart `SyncMergeRules` (including immutable `habit_kind`), and pure-Dart `lib/domain/pulse/` contracts (including heatmap cells/trends/regions and the `v1` index method mirror) with cross-language Dart/Deno/SQL parity fixtures (`sync_merge_vectors.json`, `reflection_streak_vectors.json`, `pulse_heatmap_response_vectors.json`, `pulse_suppression_vectors.json`, `pulse_index_vectors.json`). Spec 005 G1 freezes pure-Dart `lib/domain/groups/` models, strict RPC wire codecs, and shared `group_rpc_wire_vectors.json` / `group_streak_vectors.json` fixtures; G2 implements pure-Dart `GroupStreakEngine.evaluate` (daily/Monday–Sunday weekly periods, required-member history, 12:00 UTC next-day judgment gate, shared team shields, and derived history correction on late sync).
- **Material 3 UI ("Slate Kinetic"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, `2.0x` text scaling, tabular numerals, Cloud Sync & Account flows, Social Pulse core screens (`/pulse/questions`, `/pulse/write`, `/pulse/writings`, `/pulse/recovery`, and calm `SbCrisisSupportSheet`), the Spec 004 surfaces (`/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology`) entered from the `SbPulseCollectiveEntryCard` on `/pulse`: the heatmap and drill-down render a persistent approximate-location & privacy legend with truthful suppressed/offline/error states, and the methodology screen renders versioned weights, confidence bands, and non-diagnostic caveats. Spec 006 adds the guarded `/ritual` Unified Ritual Home (entered from the Today header `Ritual` pill, no fourth bottom-nav tab) with separate **Habit Streak** and **Reflection Streak** counters (no composite score), a Weekly Reset Card, and local-first loading/empty/error states; the Habit Form offers a create-only, immutable `Standard`/`Reflection` habit type; the Today reflection habit pen check-in opens `/pulse/write` and records nothing until a writing save succeeds (then shows `Reflection saved · Checked in` + `Undo` when a check-in was recorded).

Upcoming specs (photo proofs are explicitly deferred out of Slice 2 per ADR 007):
- **Spec 005:** Habit Groups — Opt-In Squads, Shared Streak & Team Shield (G1 schema, RLS, Drift v8 cache tables and shared contracts frozen; G2 pure-Dart group streak and team shield engine implemented; RPCs, client, and UI follow).

## Local Development

### Prerequisites
- Flutter SDK (tested with Flutter `3.50.x` / Dart `3.14.x`)
- For the optional mobile preview script only: `ngrok`, `curl`, and `python3` on `PATH`

### Setup & Codegen
```bash
flutter pub get
dart run build_runner build --delete-conflicting-outputs
```

### Static Analysis & Tests
```bash
flutter analyze
flutter test
```

### Interactive Web Dev / Testing (Optional)
Web support is isolated cleanly under `web/` for fast interactive UI testing in Chrome (with zero changes to iOS/Android native configs). Drift uses SQLite WASM on the web:
- `web/sqlite3.wasm` — from `simolus3/sqlite3.dart` release `sqlite3-3.9.4`
- `web/drift_worker.js` — from `simolus3/drift` release `drift-2.36.0`

```bash
flutter run -d chrome
```

### Mobile Preview via ngrok

Requires `ngrok` (authenticated with a configured domain), `curl`, and `python3` in addition to Flutter. To open the web build on your phone over cellular, run:

```bash
./scripts/dev-mobile.sh
```

This starts Flutter's web server on `127.0.0.1:8080` and exposes it at your configured ngrok domain (`NGROK_DOMAIN=<your-domain>.ngrok-free.dev ./scripts/dev-mobile.sh`; optionally override `WEB_PORT` or `WEB_HOST`). If an ngrok tunnel for that domain is already running on port 4040, it is reused; otherwise the script starts one and stops it on exit.

> **Note:** On the ngrok free tier, the first visit may show an ngrok interstitial page — tap “Visit Site” to continue. The tunnel is publicly reachable while running.

> **Note:** On web, `flutter_secure_storage` uses browser Web Crypto / `localStorage` (the AES key is stored alongside ciphertext in `localStorage`) instead of hardware-backed iOS Keychain / Android Keystore. Treat the web build as a local preview only and do not deploy it as a production security boundary without a hardened web session/secret strategy. Always verify hardware enclave behavior on iOS/Android before release.

When upgrading `sqlite3` or `drift` in `pubspec.yaml`, replace `web/sqlite3.wasm` and `web/drift_worker.js` with the matching release assets.

### Local Supabase Setup (Slice 2 — Schema, RLS, RPCs & Edge Functions)
Optional local backend development uses the Supabase CLI (`supabase/`). No production project IDs, keys, emails, or secrets are committed to this repository.

#### Prerequisites
- Supabase CLI (`supabase`) and a Docker-compatible container runtime (Docker or Podman)
- `psql` on `PATH` (for SQL/RLS tests)
- `deno` on `PATH` (for Edge Function unit & parity tests)

#### Start, Reset & Test Locally
```bash
supabase start
# On rootless Podman without podman.socket enabled:
# supabase start --exclude vector,logflare
supabase db reset
./supabase/tests/run.sh
deno test --allow-read supabase/functions/
```

#### Client & Edge Function Environment Placeholders
- Flutter build-time defines (optional; omitting or passing a non-HTTPS URL selects `CloudMode.unavailable` offline-only mode):
  ```bash
  flutter run \
    --dart-define=SUPABASE_URL=https://<your-project>.supabase.co \
    --dart-define=SUPABASE_ANON_KEY=<your-anon-key>
  ```
  > **Note:** `SupabaseConfig` strictly requires an `https://` URL. To test a Flutter client against a local Supabase stack, expose `127.0.0.1:54321` through an HTTPS tunnel/proxy.
- Local Edge Function secrets (gitignored): copy local-only values into `supabase/functions/.env` (never commit real keys or service-role tokens).

#### Local OTP, Demo Data & End-to-End Test
- **Local email OTP:** configure and run `supabase functions serve`; emails go to Mailpit at `http://127.0.0.1:54324`. The local templates in `supabase/templates/` render the 6-digit `{{ .Token }}` code so the app's email OTP Claim/Sign-In flows work entirely offline.
- **Seed demo data (100 users × 100 days + `demo@streak.local`):**
  ```bash
  psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-local-demo.sql
  ```
- **Backfill Social Pulse demo data (encrypted writings, classifications, key envelopes, `public_pulse_heatmap` aggregates, and `pulse_index_snapshots` for every complete UTC ISO week):**
  ```bash
  psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-pulse-demo.sql
  ```
  Run after `seed-local-demo.sql`. Demo writings for `demo@streak.local` are encrypted with a documented local-only demo passphrase (`streak-buddy-demo-passphrase`) so recovery/envelope unlock can be exercised manually.
- **Mint a local JWT for any seeded user (no OTP needed):**
  ```bash
  TOKEN=$(python3 scripts/mint-local-jwt.py --email demo@streak.local --resolve)
  ```
- **Real local-stack E2E test (PostgREST RPCs + Edge Functions + Mailpit OTP + RLS + Spec 004 privacy + Spec 006 reflection habit/activity sync):**
  ```bash
  ./scripts/run-local-e2e.sh
  ```
  Requires seeded demo data (`scripts/seed-local-demo.sql`), `supabase functions serve` running alongside the local stack, and `psql` on `PATH`. In addition to surrounding Slice 2 sync/claim/RLS checks, it seeds isolated synthetic `AQ-*`/`NZ-*` data (always cleaned up in `finally` and followed by `refresh_pulse_aggregates()`), then exercises `get-pulse-heatmap` (`k = 19` suppression, residual country rollup, nearest-5 rounding, 7d/30d/all windows, alias drill-down, caller-country framing, 0-vs-19 parity, no raw IP/count leakage) and the Collective Wellbeing Index (`compute_pulse_index_snapshot`, snapshot/method reads, sub-threshold country omission, idempotent rerun, anon/write/EXECUTE denials). Spec 006 adds isolated synthetic-user checks (cleaned up in `finally`): `habit_kind` insert/canonical/immutable update/pull/invalid-insert rejection through `sync_push`/`sync_pull`; `pulse_activity_sync` empty/union/replay/sorted responses, UTC+1-vs-UTC+2 and 1,000-date limits, auth/device-binding denials, owner-only RLS SELECT, denied direct INSERT/DELETE, `claim_account_merge` date union with source cleanup and unchanged `merged_counts` keys, new-device restore of dates and `habit_kind`, and `delete-cloud-account` server-date removal for both scopes while other users stay intact.

## Architecture
Feature-first modular layout (see `.open-factory/decisions/` for ADRs):
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, validation, `sync/` wire codecs + `SyncMergeRules`, `pulse/` models, quota, taxonomy, AAD, wire DTOs, weekly `ReflectionStreakEngine`, heatmap response contract, region derivation, and `v1` Collective Wellbeing Index method mirror, plus `groups/` models, RPC wire codecs, and pure-Dart `GroupStreakEngine` (zero Flutter/Drift/Supabase imports).
- `lib/core/` — Drift SQLite database & tables (v8), `config/` (`SupabaseConfig` & lazy providers), `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, `profile`, `sync`, `account`, and `pulse` (`data/`, `application/`, `presentation/`).
- `assets/pulse/catalog.json` — offline bundled Social Pulse topic and question seed mirroring the SQL migration seed.
- `supabase/` — Postgres migrations (Slice 2 + Social Pulse schema/RLS/RPCs + `20261231000001_pulse_heatmap_contract.sql`, `20261231000002_pulse_index.sql`, `20261231000003_reflection_habit_activity.sql` adding `habits.habit_kind` and owner-only `pulse_activity_days`, `20261231000004_habit_kind_sync.sql` carrying immutable `habit_kind` through `sync_push`/`sync_pull`/`claim_account_merge`, `20261231000005_reflection_activity_sync.sql` adding `pulse_activity_sync`, `claim_account_merge` date union, and unchanged `merged_counts`, `20261231000006_reflection_activity_bounds.sql` adding the `0001-01-01` lower-bound rejection to `pulse_activity_sync`, and `20261231000007_habit_groups_schema_rls.sql` adding the 6 Habit Groups tables and membership-scoped RLS), Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`), SQL/RLS tests (`001`–`014`, including `007_pulse_heatmap_contract.sql`, `008_pulse_index.sql`, the independent QA suites `009_qa_pulse_heatmap_index.sql` and `013_qa_reflection_ritual.sql`, `010_reflection_habit_activity_rls.sql`, `011_habit_kind_sync.sql`, `012_reflection_activity_sync.sql`, and `014_habit_groups_schema_rls.sql`), and Deno unit/parity tests. Shared parity fixtures live in `test/fixtures/` (`sync_merge_vectors.json`, `reflection_streak_vectors.json`, `pulse_heatmap_response_vectors.json`, `pulse_suppression_vectors.json`, `pulse_index_vectors.json`, `group_rpc_wire_vectors.json`, `group_streak_vectors.json`) and `test/qa/` holds the independent QA suites (`flutter test test/qa`).
