# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Spec 005 Habit Groups Delivered (G1–G8)

The `feat/17-habit-groups-shared-streak` branch contains the delivered Spec 005 implementation pending PR (Issue #17). G1–G8 cover schema/RLS and strict wire contracts, the group streak engine, all eight RPCs, check-in projection and `groups_pull`, claim/deletion lifecycle, Drift cache and sync/controllers, UI/routes, and QA/live E2E coverage.

- **Offline-first local persistence:** Drift (SQLite) schema v9 with 19 tables (8 Slice 1/2 core + `reflection_activity_days` + 5 Social Pulse tables + 5 Habit Groups read-only cache tables), client-generated UUID v4 keys for user-authored syncable entities, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, `habit_pause_periods`, immutable `habits.habit_kind`, and `reflection_activity_days` (local date-only reflection log with `synced_at`). The `cloud_account` singleton includes `primary_handle`, `last_pulse_rev`, and v9 `last_groups_pulled_at` group-freshness state. The five group cache tables are `habit_groups`, `habit_group_members`, `habit_group_links`, `habit_group_checkins`, and `habit_group_invites`; group writes stay out of `sync_outbox` and use the dedicated RPCs per ADR 015. Android backup is disabled; iOS excludes `<Documents>/streak_buddy/` (plus sidecars) from iCloud backup.
- **Zero-PII anonymous identity & encrypted reflections:** Device-bound Ed25519 keypair in OS secure storage (`streak_buddy.identity.ed25519_seed_v1`), Supabase sessions in `streak_buddy.cloud.session_v1`, and a separate random 256-bit AES-GCM DEK in `streak_buddy.pulse.dek_v1` (with `pending_dek_v1` rotation slot) for owner-only encrypted writings, ADR 012 AAD (`writing_id|cipher_version`), Argon2id recovery-code/passphrase key wrap (`pulse_key_envelopes`), and immutable 3/week local calendar quota.
- **Optional Supabase cloud layer:** Absent/no-op (`CloudMode.unavailable`) when `SUPABASE_URL`/`SUPABASE_ANON_KEY` are not configured. Includes Slice 2 sync, Social Pulse, and Habit Groups. Habit Groups use six additive tables (`habit_groups`, `habit_group_members`, `habit_group_checkins`, `habit_group_invites`, `habit_group_links`, service-role-only `habit_group_join_attempts`) with deny-by-default RLS and membership/owner-scoped reads. All eight authenticated mutations/read RPCs are implemented: `create_habit_group`, `join_habit_group`, `set_habit_group_link`, `leave_habit_group`, `update_habit_group`, `create_habit_group_invite`, `revoke_habit_group_invite`, and `groups_pull`. Linked personal check-ins project into group check-ins; group state participates in account claim/merge and deletion. Counted join failures now return a structured JSON error so their 10-per-10-minute attempt counters commit, while the Flutter gateway preserves `GroupException` UI behavior. The wider cloud layer continues to provide the Pulse, heatmap/index, reflection activity, account, and Edge Function contracts described below.
- **Reflection habit & activity-date sync (Spec 006 / ADR 014):** `reflection_activity_days` is a date-only local log; a successful local create/extend records today's local date in the same Drift transaction (delete, drafts, sync pulls, and re-encryption record nothing) and then checks in every active `reflection` habit after commit (check-in failure never rolls back the writing; archived habits are skipped; undo works as any check-in). `PulseSyncEngine` pushes only `synced_at IS NULL` dates (chunked at 1,000 per RPC call) and always reconciles the full sorted `{"dates": ["YYYY-MM-DD", ...]}` server union in one Drift transaction (insert missing dates, refresh `synced_at`, never delete local dates or write other tables). It runs after startup session restore, on app resume, after cloud enable/claim/sign-in, and after writing create/extend/delete; `CloudMode.unavailable`, absent `cloud_account`, and `local_only` accounts are zero-network no-ops. `pulse_activity_sync` accepts only finite dates in `[0001-01-01, UTC today + 1]`. Cloud deletion removes server rows but intentionally keeps local dates and `synced_at` (device-local; not auto-re-uploaded to later accounts). Migration `20261231000006_reflection_activity_bounds.sql` adds the `[0001-01-01, UTC+1]` date bounds; `005`/`006` were never deployed to any environment, so no pre-existing below-`0001-01-01` rows require backfill. Triggers arriving during an in-flight pulse sync coalesce into one bounded follow-up cycle, and app resume events are ignored until startup session restore completes.
- **Deterministic streaks, quota & merge rules:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields, pure-Dart `StreakEngine`, independent pure-Dart weekly `ReflectionStreakEngine` (Monday–Sunday weeks, open current week, no shields, zero cross-impact with habit streaks per D10), 7 monotonic milestone badges, pure-Dart `SyncMergeRules` (including immutable `habit_kind`), and pure-Dart `lib/domain/pulse/` contracts (including heatmap cells/trends/regions and the `v1` index method mirror) with cross-language Dart/Deno/SQL parity fixtures (`sync_merge_vectors.json`, `reflection_streak_vectors.json`, `pulse_heatmap_response_vectors.json`, `pulse_suppression_vectors.json`, `pulse_index_vectors.json`). Spec 005 G1 freezes pure-Dart `lib/domain/groups/` models, strict RPC wire codecs, and shared `group_rpc_wire_vectors.json` / `group_streak_vectors.json` fixtures; G2 implements pure-Dart `GroupStreakEngine.evaluate` (daily/Monday–Sunday weekly periods, required-member history, 12:00 UTC next-day judgment gate, shared team shields, and derived history correction on late sync).
- **Material 3 UI ("Slate Kinetic"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, `2.0x` text scaling, tabular numerals, Cloud Sync & Account flows, Social Pulse core screens and analytics, and the guarded `/ritual` Unified Ritual Home. Spec 005 adds the group cache-backed controllers and responsive `/groups`, `/groups/join`, `/groups/create`, `/groups/:id`, `/groups/:id/settings`, and `/groups/:id/invite` flows, including single-step join, linked-habit selection, invite create/copy/revoke, shared streak/team-shield rendering, ownership/member management, and local-first/offline/error states.

Delivered specs: **Spec 005 — Habit Groups, Opt-In Squads, Shared Streak & Team Shield (G1–G8; branch pending PR)**. Photo proofs remain explicitly deferred out of Slice 2 per ADR 007.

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
- **Backfill Habit Groups demo data (3 groups: full 8-member daily squad, 3-member weekly squad, and revoked-invite/offline-history squad):**
  ```bash
  psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-habit-groups-demo.sql
  ```
  Run after `seed-local-demo.sql`. Safe to re-run; it replaces only the three deterministic demo group IDs, preflights base-seed profiles/habits, rejects invite-code collisions with non-demo groups, and gives `demo@streak.local` owned populated groups with valid active/revoked invite codes and group history derived from each link's real seeded personal check-ins for browser/manual QA.
- **Backfill Social Pulse demo data (encrypted writings, classifications, key envelopes, `public_pulse_heatmap` aggregates, and `pulse_index_snapshots` for every complete UTC ISO week):**
  ```bash
  psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-pulse-demo.sql
  ```
  Run after `seed-local-demo.sql`. Demo writings for `demo@streak.local` are encrypted with a documented local-only demo passphrase (`streak-buddy-demo-passphrase`) so recovery/envelope unlock can be exercised manually.
- **Mint a local JWT for any seeded user (no OTP needed):**
  ```bash
  TOKEN=$(python3 scripts/mint-local-jwt.py --email demo@streak.local --resolve)
  ```
- **Real local-stack E2E and QA test (PostgREST RPCs + Edge Functions + Mailpit OTP + RLS + privacy + reflection and Habit Groups):**
  ```bash
  ./scripts/run-local-e2e.sh
  ```
  Requires seeded demo data (`scripts/seed-local-demo.sql`), `supabase functions serve` running alongside the local stack, and `psql` on `PATH`. The suite exercises PostgREST, RLS, Edge Functions, Pulse privacy/index behavior, reflection sync, and Habit Groups. Habit Groups live checks cover all eight RPCs, projection/pull, linked-check-in derivation, invite errors, capacity, claim/deletion lifecycle, and RLS isolation. Flutter `test/qa/` adds independent public-contract domain and UI verification, including overflow and 2x scaling checks.

  Local verification commands:
  ```bash
  flutter analyze
  flutter test
  ./supabase/tests/run.sh
  deno test --allow-read supabase/functions/
  ./scripts/run-local-e2e.sh
  git diff --check
  ```

## Architecture
Feature-first modular layout (see `.open-factory/decisions/` for ADRs):
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, validation, `sync/` wire codecs + `SyncMergeRules`, `pulse/` models, quota, taxonomy, AAD, wire DTOs, weekly `ReflectionStreakEngine`, heatmap response contract, region derivation, and `v1` Collective Wellbeing Index method mirror, plus `groups/` models, RPC wire codecs, and pure-Dart `GroupStreakEngine` (zero Flutter/Drift/Supabase imports).
- `lib/core/` — Drift SQLite database & tables (v9), `config/` (`SupabaseConfig` & lazy providers), `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, `profile`, `sync`, `account`, `pulse`, and `groups` (`data/`, `application/`, `presentation/`).
- `assets/pulse/catalog.json` — offline bundled Social Pulse topic and question seed mirroring the SQL migration seed.
- `supabase/` — Postgres migrations (Slice 2 + Social Pulse schema/RLS/RPCs + `20261231000001_pulse_heatmap_contract.sql`, `20261231000002_pulse_index.sql`, `20261231000003_reflection_habit_activity.sql` adding `habits.habit_kind` and owner-only `pulse_activity_days`, `20261231000004_habit_kind_sync.sql` carrying immutable `habit_kind` through `sync_push`/`sync_pull`/`claim_account_merge`, `20261231000005_reflection_activity_sync.sql` adding `pulse_activity_sync`, `claim_account_merge` date union, and unchanged `merged_counts`, `20261231000006_reflection_activity_bounds.sql` adding the `0001-01-01` lower-bound rejection to `pulse_activity_sync`, and `20261231000007_habit_groups_schema_rls.sql` adding the 6 Habit Groups tables and membership-scoped RLS), Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`), SQL/RLS tests (`001`–`014`, including `007_pulse_heatmap_contract.sql`, `008_pulse_index.sql`, the independent QA suites `009_qa_pulse_heatmap_index.sql` and `013_qa_reflection_ritual.sql`, `010_reflection_habit_activity_rls.sql`, `011_habit_kind_sync.sql`, `012_reflection_activity_sync.sql`, and `014_habit_groups_schema_rls.sql`), and Deno unit/parity tests. Shared parity fixtures live in `test/fixtures/` (`sync_merge_vectors.json`, `reflection_streak_vectors.json`, `pulse_heatmap_response_vectors.json`, `pulse_suppression_vectors.json`, `pulse_index_vectors.json`, `group_rpc_wire_vectors.json`, `group_streak_vectors.json`) and `test/qa/` holds the independent QA suites (`flutter test test/qa`).

## CI and Releases

See [`docs/ci-and-releases.md`](docs/ci-and-releases.md) for the full contract, required checks, and maintainer setup checklist.

- **Required PR checks:** `CI / client` (Flutter codegen/analyze/test, unsigned Android AAB, no-codesign iOS, offline web artifact), `CI / backend` (slim disposable local Supabase running inside GitHub's `ubuntu-latest` Docker daemon + SQL/RLS + Deno + E2E), and `CI / security` (Gitleaks history scan, Trivy, OSV on `pubspec.lock`, `zizmor`, `actionlint`).
- **Release PR automation:** Conventional Commits on `main` drive Release Please (`.github/workflows/release-version.yml`) to open/update one reviewed version PR (`pubspec.yaml` + `CHANGELOG.md`); merging it creates the `vX.Y.Z` tag.
- **Deploy & release gates:** Staging deploys automatically for CI-verified `main` commits (`supabase-staging`). Production promotion is manual for an exact staging-verified SHA behind `supabase-production` approval. Tags created by `GITHUB_TOKEN` require manual exact-tag dispatch (`gh workflow run release-platforms.yml --ref v1.2.3`); qualifying external tag pushes still trigger `.github/workflows/release-platforms.yml`. Android and iOS are gated, fail-closed stubs with no store submission; web is an offline artifact only, not production-hosted.
- **Web privacy boundary:** Flutter web remains preview/build-only because browser secure storage currently keeps its key alongside ciphertext in `localStorage`.
- **Android release signing:** Release builds stay unsigned without explicit CI signing properties; debug signing is never used as a fallback.
