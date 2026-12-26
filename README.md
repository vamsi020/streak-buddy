# Streak Buddy

Cross-platform social streak and activity tracking app built with **Flutter** and **Supabase** (offline-first, privacy-first, zero-PII anonymous mode).

## Current Status — Slice 1: Foundation & Offline-First Core
- **Offline-first local persistence:** Drift (SQLite) with client-generated UUID v4 keys, `YYYY-MM-DD` local-date check-in uniqueness, soft-delete tombstones, and a transactional `sync_outbox` ready for Slice 2 cloud sync.
- **Zero-PII anonymous identity:** Device-bound Ed25519 keypair stored in OS secure storage (`flutter_secure_storage`), deterministic anonymous handle/ID/fingerprint, canonical JSON payload signing, and mandatory Device-Loss Disclosure Gate.
- **Flexible habits & deterministic streaks:** Daily and weekly (`1..6` days/week with rest days) habits, auto-consumed & replenishable streak shields (start `1`, max `3`), pure-Dart `StreakEngine`, and 7 monotonic milestone badges.
- **Material 3 UI ("Focused Momentum"):** Light, Dark, and System themes with accessible contrast, `>= 48x48dp` touch targets, and tabular numerals.

Upcoming slices:
- **Slice 2:** Supabase schema + RLS, background sync queue, atomic Claim Account migration, Public vs. Anonymous visibility tiers, photo proof uploads.
- **Slice 3:** Co-op & Competitive group challenges, live leaderboards (Realtime), squad chat, custom stakes, branded share cards.
- **Slice 4:** Push notifications, optional wearable integrations, release polish.

## Local Development

### Prerequisites
- Flutter SDK (tested with Flutter `3.50.x` / Dart `3.14.x`)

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

## Architecture
Feature-first modular layout (see `.open-factory/decisions/` for ADRs):
- `lib/domain/` — 100% pure-Dart models, `LocalDate`, `StreakEngine`, `BadgeEvaluator`, and validation (zero Flutter/Drift imports).
- `lib/core/` — Drift SQLite database & tables, `LocalDateClock`, Ed25519 `IdentityService` & `SecureKeyStore`, GoRouter disclosure guard, and Material 3 theme/primitives.
- `lib/features/` — `onboarding`, `habits`, `check_ins`, `badges`, and `profile` (`data/`, `application/`, `presentation/`).
