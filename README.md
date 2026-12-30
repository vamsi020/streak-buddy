# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Social Pulse Core Complete (Spec 003 / Issue #14): Offline-First Core + Cloud Sync + Encrypted Reflections
- **Offline-first local persistence:** Drift (SQLite) schema v6 with client-generated UUID v4 keys for user-authored syncable entities, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, `habit_pause_periods`, a `cloud_account` singleton (v5 `primary_handle`, v6 `last_pulse_rev`), a transactional `sync_outbox` (with v4 retry/dead-letter columns and `idx_sync_outbox_drain`), and 5 Social Pulse tables (`pulse_questions`, `pulse_topics`, `pulse_writings` with `idx_pulse_writings_week_active`, `pulse_drafts`, `pulse_key_envelope_meta`). Android backup is disabled; iOS excludes `<Documents>/streak_buddy/` (plus sidecars) from iCloud backup.
- **Zero-PII anonymous identity & encrypted reflections:** Device-bound Ed25519 keypair in OS secure storage (`streak_buddy.identity.ed25519_seed_v1`), Supabase sessions in `streak_buddy.cloud.session_v1`, and a separate random 256-bit AES-GCM DEK in `streak_buddy.pulse.dek_v1` (with `pending_dek_v1` rotation slot) for owner-only encrypted writings, ADR 012 AAD (`writing_id|cipher_version`), Argon2id recovery-code/passphrase key wrap (`pulse_key_envelopes`), and immutable 3/week local calendar quota.
- **Optional Supabase cloud layer:** Absent/no-op (`CloudMode.unavailable`) when `SUPABASE_URL`/`SUPABASE_ANON_KEY` are not configured. Includes Slice 2 tables/views/RPCs (`sync_push`, `sync_pull`, `claim_account_merge`) plus Social Pulse tables (deny-by-default RLS), `pulse_push`/`pulse_pull`/`pulse_catalog`/`refresh_pulse_aggregates` RPCs, `public_pulse_heatmap` (`security_barrier`, `k >= 20`, nearest-5 rounding, residual country rollup), `public_pulse_heatmap_trend` (`service_role`-only global per-ISO-week topic trends), and zero-dependency Web Crypto Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`).
- **Deterministic streaks, quota & merge rules:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields, pure-Dart `StreakEngine`, 7 monotonic milestone badges, pure-Dart `SyncMergeRules`, and pure-Dart `lib/domain/pulse/` contracts with cross-language Dart/Deno/SQL parity fixtures.
- **Material 3 UI ("Slate Kinetic"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, `2.0x` text scaling, tabular numerals, Cloud Sync & Account flows, and Social Pulse core screens (`/pulse/questions`, `/pulse/write`, `/pulse/writings`, `/pulse/recovery`, and calm `SbCrisisSupportSheet`).

Upcoming specs (photo proofs are explicitly deferred out of Slice 2 per ADR 007):
- **Spec 004:** Social Pulse — Global Heatmap, Topic Trends & Wellbeing Index.
- **Spec 005:** Habit Groups — Opt-In Squads, Shared Streak & Team Shield.
- **Spec 006:** Reflection Habit & Unified Ritual Home.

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
- **Backfill Social Pulse demo data (encrypted writings, classifications, key envelopes, and `public_pulse_heatmap` aggregates):**
  ```bash
  psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-pulse-demo.sql
  ```
  Run after `seed-local-demo.sql`. Demo writings for `demo@streak.local` are encrypted with a documented local-only demo passphrase (`streak-buddy-demo-passphrase`) so recovery/envelope unlock can be exercised manually.
- **Mint a local JWT for any seeded user (no OTP needed):**
  ```bash
  TOKEN=$(python3 scripts/mint-local-jwt.py --email demo@streak.local --resolve)
  ```
- **Real local-stack E2E test (PostgREST RPCs + Edge Functions + Mailpit OTP + RLS):**
  ```bash
  ./scripts/run-local-e2e.sh
  ```

## Architecture
Feature-first modular layout (see `.open-factory/decisions/` for ADRs):
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, validation, `sync/` wire codecs + `SyncMergeRules`, and `pulse/` models, quota, taxonomy, AAD, wire DTOs, and heatmap response contract (zero Flutter/Drift/Supabase imports).
- `lib/core/` — Drift SQLite database & tables (v6), `config/` (`SupabaseConfig` & lazy providers), `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, `profile`, `sync`, `account`, and `pulse` (`data/`, `application/`, `presentation/`).
- `assets/pulse/catalog.json` — offline bundled Social Pulse topic and question seed mirroring the SQL migration seed.
- `supabase/` — Postgres migrations (Slice 2 + Social Pulse schema/RLS/RPCs/`public_pulse_heatmap`/`public_pulse_heatmap_trend`), Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`), SQL/RLS tests (`001`–`007`), and Deno unit/parity tests.
