# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Slice 2 Complete: Offline-First Core + Optional Cloud Sync, Auth & Claim Account
- **Offline-first local persistence:** Drift (SQLite) schema v5 with client-generated UUID v4 keys for user-authored syncable entities, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, `habit_pause_periods` for local-date archive intervals, a `cloud_account` singleton (v5 adds persisted account `primary_handle`), and a transactional `sync_outbox` (with v4 retry/dead-letter columns and `idx_sync_outbox_drain`) emitting `habit`, `check_in`, `shield_usage`, `badge_unlock`, `habit_pause_period`, and `profile` events. Android backup is disabled; iOS excludes `<Documents>/streak_buddy/` (plus sidecars) from iCloud backup.
- **Zero-PII anonymous identity:** Device-bound Ed25519 keypair stored in OS secure storage (`flutter_secure_storage`, key `streak_buddy.identity.ed25519_seed_v1`), deterministic anonymous handle/ID/fingerprint, canonical JSON payload signing, and mandatory Device-Loss Disclosure Gate. Supabase sessions live exclusively in OS secure storage under `streak_buddy.cloud.session_v1`.
- **Optional Supabase cloud layer:** Absent/no-op (`CloudMode.unavailable`) when `SUPABASE_URL`/`SUPABASE_ANON_KEY` are not configured. Includes 9 RLS-enabled Postgres tables (default deny `anon`, owner-only `SELECT`, direct writes revoked), sanitized `security_barrier` views (`public_profiles`, `public_habits` granted only to `authenticated`), `SECURITY DEFINER` RPCs (`sync_push`, `sync_pull`, service-role `claim_account_merge`), and zero-dependency Web Crypto Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`).
- **Deterministic streaks & merge rules:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields (start `1`, max `3`), pure-Dart `StreakEngine`, 7 monotonic milestone badges, and pure-Dart `SyncMergeRules` with cross-language Dart/Deno/SQL parity fixtures.
- **Material 3 UI ("Slate Kinetic"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, `2.0x` text scaling, tabular numerals, Cloud Sync & Account card, email OTP Claim Account & new-device Sign-In flows, Devices view, and confirmed cloud deletion controls (never deleting local data).

Upcoming slices (photo proofs are explicitly deferred out of Slice 2 per ADR 007):
- **Slice 3:** Co-op & Competitive group challenges, live leaderboards (Realtime), squad chat, custom stakes, branded share cards.
- **Slice 4:** Push notifications, optional wearable integrations, release polish.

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
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, validation, and `sync/` wire codecs + `SyncMergeRules` (zero Flutter/Drift/Supabase imports).
- `lib/core/` — Drift SQLite database & tables (v5), `config/` (`SupabaseConfig` & lazy providers), `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, `profile`, `sync`, and `account` (`data/`, `application/`, `presentation/`).
- `supabase/` — Postgres migrations (schema, RLS, sanitized views, `sync_push`/`sync_pull`, `claim_account_merge`), Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`), SQL/RLS tests, and Deno parity tests.
