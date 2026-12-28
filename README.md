# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Slice 1: Foundation & Offline-First Core
- **Offline-first local persistence:** Drift (SQLite) schema v3 with client-generated UUID v4 keys for user-authored syncable entities, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, a `habit_pause_periods` table for local-date archive intervals, and a transactional `sync_outbox` emitting `habit`, `check_in`, `shield_usage`, `badge_unlock`, and `habit_pause_period` events ready for Slice 2 cloud sync. Android backup is disabled; iOS excludes the dedicated `<Documents>/streak_buddy/` database directory (covering `streak_buddy.sqlite` plus `-journal`, `-wal`, and `-shm` sidecars created at any time) from iCloud backup.
- **Zero-PII anonymous identity:** Device-bound Ed25519 keypair stored in OS secure storage (`flutter_secure_storage`), deterministic anonymous handle/ID/fingerprint, canonical JSON payload signing, and mandatory Device-Loss Disclosure Gate.
- **Flexible habits & deterministic streaks:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields (start `1`, max `3`), pure-Dart `StreakEngine`, and 7 monotonic milestone badges.
- **Material 3 UI ("Slate Kinetic"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, and tabular numerals.

Upcoming slices:
- **Slice 2:** Supabase schema + RLS, background sync queue, atomic Claim Account migration, Public vs. Anonymous visibility tiers, photo proof uploads.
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

> **Note:** On web, `flutter_secure_storage` uses browser Web Crypto / `localStorage` instead of hardware-backed iOS Keychain / Android Keystore. Always verify hardware enclave behavior on iOS/Android before release.

When upgrading `sqlite3` or `drift` in `pubspec.yaml`, replace `web/sqlite3.wasm` and `web/drift_worker.js` with the matching release assets.

### Local Supabase Setup (Slice 2 — Schema & RLS Harness)
Optional local backend development uses the Supabase CLI (`supabase/`). No production project IDs, keys, emails, or secrets are committed to this repository.

#### Prerequisites
- Supabase CLI (`supabase`) and a Docker-compatible container runtime (Docker or Podman)
- `psql` on `PATH` (for SQL/RLS tests)

#### Start, Reset & Test Locally
```bash
supabase start
# On rootless Podman without podman.socket enabled:
# supabase start --exclude vector,logflare
supabase db reset
./supabase/tests/run.sh
```

#### Client & Edge Function Environment Placeholders
- Flutter build-time defines (optional; omitting them runs the app in Slice 1 offline-only mode):
  ```bash
  flutter run \
    --dart-define=SUPABASE_URL=http://127.0.0.1:54321 \
    --dart-define=SUPABASE_ANON_KEY=<local-anon-key-from-supabase-status>
  ```
- Local Edge Function secrets (gitignored): copy local-only values into `supabase/functions/.env` (never commit real keys or service-role tokens).

> **Note:** Slice 2 database schema, RLS policies, sanitized public views (`public_profiles`, `public_habits`), and local dev harness are in place. Sync RPCs, Edge Functions, and cloud UI flows are being delivered incrementally in subsequent Slice 2 subtasks.

## Architecture
Feature-first modular layout (see `.open-factory/decisions/` for ADRs):
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, and validation (zero Flutter/Drift imports).
- `lib/core/` — Drift SQLite database & tables, `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, and `profile` (`data/`, `application/`, `presentation/`).
