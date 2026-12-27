---
id: 001-offline-core-and-anonymous-identity
title: Slice 1: Foundation & Offline-First Core
status: done
created: 2026-12-26T15:07:01.207Z
updated: 2026-12-27T22:37:07.000Z
issue: 1
promoted: [context, domain:offline-core, domain:design-system]
---

# Slice 1: Foundation & Offline-First Core

## Problem
Users want to start tracking daily and weekly habits immediately without creating an account, handing over personal information (email/phone), or relying on an internet connection. Today, Streak Buddy is a greenfield repository with no Flutter application, local persistence layer, cryptographic anonymous identity, or deterministic streak calculation engine. Without a disciplined offline-first foundation whose local schema and cryptographic identity are designed upfront for Slice 2 cloud sync and atomic Claim Account merges, later slices will suffer from primary-key collisions, spoofable anonymous IDs, and inconsistent streak calculations across devices.

## Goals
- Bootstrap a clean, modular Flutter application (iOS & Android) using Drift (SQLite), Riverpod, and GoRouter.
- Establish a zero-PII, device-bound Ed25519 cryptographic identity stored in OS secure storage, gated behind a mandatory Device-Loss Disclosure screen before entering the app.
- Deliver complete offline-first Flexible Habit CRUD (`daily` and `weekly` frequencies with explicit rest-day allowances and streak shields) and idempotent Daily Check-ins with optional notes and same-day undo.
- Implement a 100% pure-Dart, deterministic Streak Engine and Milestone Badge Evaluator with zero Flutter/platform dependencies.
- Persist all local mutations with UUID v4 primary keys for user-authored syncable entities (fixed singleton `'local'`, catalog, and deterministic migration keys where applicable), local-date ISO keys (`YYYY-MM-DD`), soft-delete tombstones, and a transactional `sync_outbox` table ready for Slice 2 Supabase sync.

## Non-goals
- No Supabase network calls, authentication flows, cloud backup, or background sync draining in Slice 1 (deferred to Slice 2).
- No photo proof uploads, public/pseudonym social visibility tiers, group challenges, leaderboards, or squad chat (deferred to Slices 2–3).
- No push notifications or wearable/health-kit integrations (deferred to Slice 4).
- No retroactive back-dating of check-ins for past calendar dates in Slice 1 (check-in/undo applies strictly to `todayLocalDate`).
- No visual design system tokens or bespoke component styling finalized in this spec; visual design is handed off to `designer` (`Design tier: handoff`).

## Data model and storage contract

All persistent application state lives locally in SQLite managed by Drift (`lib/core/database/app_database.dart`, `schemaVersion = 3`), except the Ed25519 private key seed which lives exclusively in platform secure storage (`flutter_secure_storage`). See ADR 001 and ADR 002.

### Platform Secure Storage (`flutter_secure_storage`)
- **Key**: `streak_buddy.identity.ed25519_seed_v1`
- **Value**: 32-byte Ed25519 private key seed encoded as base64url without padding (43 ASCII chars).
- **Platform options**:
  - iOS: `IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device)`
  - Android: `AndroidOptions(resetOnError: false)` using native Android KeyStore AES-GCM defaults
- **Invariant**: Private key seed is NEVER written to SQLite, `shared_preferences`, analytics, or logs.

### SQLite Tables (Drift `schemaVersion = 3`)

1. **`identity_profile`** (singleton row)
   - `id TEXT PRIMARY KEY` — fixed value `'local'`
   - `anonymous_id TEXT NOT NULL` — `'anon_' + sha256(publicKeyBytes).hex.substring(0, 16)` (21 chars)
   - `public_key_b64 TEXT NOT NULL` — base64url (no padding) of 32-byte Ed25519 public key (43 chars)
   - `public_key_fingerprint TEXT NOT NULL` — first 8 bytes of `sha256(publicKeyBytes)` formatted as uppercase `XXXX-XXXX-XXXX-XXXX` (19 chars)
   - `display_handle TEXT NOT NULL` — deterministic `<Adjective>-<Noun>-<4 UPPER HEX>` derived from bytes 8..11 of `sha256(publicKeyBytes)`
   - `disclosure_acknowledged_at TEXT NULL` — UTC ISO-8601 timestamp; `NULL` until user explicitly confirms the Device-Loss Disclosure Gate
   - `created_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `updated_at TEXT NOT NULL` — UTC ISO-8601 timestamp

2. **`habits`**
   - `id TEXT PRIMARY KEY` — client-generated UUID v4
   - `title TEXT NOT NULL` — trimmed string, length `1..60` characters
   - `description TEXT NULL` — trimmed string, length `1..200` characters (empty/whitespace normalized to `NULL`)
   - `icon_key TEXT NOT NULL` — one of allowlisted keys: `flame`, `run`, `book`, `water`, `meditate`, `gym`, `code`, `sleep`, `bike`, `walk`, `music`, `journal`
   - `color_key TEXT NOT NULL` — one of allowlisted semantic keys: `ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`
   - `frequency_type TEXT NOT NULL` — `'daily'` | `'weekly'`
   - `target_days_per_week INTEGER NOT NULL` — `7` when `frequency_type == 'daily'`; `1..6` when `frequency_type == 'weekly'`
   - `rest_days_per_week INTEGER NOT NULL` — derived and persisted as `7 - target_days_per_week` (`0` for `daily`, `1..6` for `weekly`)
   - `initial_shields INTEGER NOT NULL DEFAULT 1` — starting shield balance at habit creation (default `1`, range `0..3`)
   - `shields_remaining INTEGER NOT NULL DEFAULT 1` — cached latest shield balance from `StreakEngine` (range `0..3`)
   - `created_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `updated_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `archived_at TEXT NULL` — UTC ISO-8601 timestamp; non-null hides habit from Today Dashboard without deleting history
   - `deleted_at TEXT NULL` — UTC ISO-8601 soft-delete tombstone

3. **`check_ins`**
   - `id TEXT PRIMARY KEY` — client-generated UUID v4
   - `habit_id TEXT NOT NULL REFERENCES habits(id)`
   - `local_date TEXT NOT NULL` — ISO-8601 calendar date `YYYY-MM-DD` in device local timezone
   - `note TEXT NULL` — trimmed string, length `1..280` characters (empty/whitespace normalized to `NULL`)
   - `created_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `updated_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `deleted_at TEXT NULL` — UTC ISO-8601 soft-delete tombstone (used for same-day undo)
   - **Constraint**: `UNIQUE(habit_id, local_date)`
   - **Index**: `idx_check_ins_habit_date ON check_ins(habit_id, local_date)`

4. **`habit_pause_periods`**
   - `id TEXT PRIMARY KEY`, `habit_id TEXT NOT NULL REFERENCES habits(id)`
   - `start_date TEXT NOT NULL`, `end_date TEXT NULL` — inclusive device-local `YYYY-MM-DD` pause interval; `end_date = NULL` remains open while archived
   - `started_at TEXT NOT NULL`, `ended_at TEXT NULL`, `created_at TEXT NOT NULL` — UTC audit timestamps
   - Archive/restore captures `clock.todayLocalDate()` directly; dates are never re-derived from instants, so timezone travel does not change them. A same-day archive/restore covers and pauses that date while check-in remains blocked.
   - Soft-deleting an archived habit closes any still-open pause row (`end_date = todayLocalDate`, `ended_at = nowUtc`) in the same transaction as the habit tombstone.
   - v2->v3 rebuilds the populated table and deterministically backfills dates with UTC `.toIso8601` date substrings; v1->v3 creates the v3 table directly and backfills archived habits from `archived_at` date substrings. Both paths validate every migrated audit timestamp (`habits.created_at`, `updated_at`, nullable `archived_at`/`deleted_at`; pause `started_at`, nullable `ended_at`, `created_at`) before any DDL and fail with a clear `StateError` that rolls back the schema transaction on malformed values.

5. **`shield_usages`**
   - `id TEXT PRIMARY KEY` — client-generated UUID v4
   - `habit_id TEXT NOT NULL REFERENCES habits(id)`
   - `covered_date TEXT NOT NULL` — `YYYY-MM-DD` (the missed calendar date for `daily`; the ISO Monday date of the missed week for `weekly`)
   - `reason TEXT NOT NULL` — `'missed_day'` | `'missed_week'`
   - `created_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - **Constraint**: `UNIQUE(habit_id, covered_date)`

6. **`badge_unlocks`**
   - `badge_id TEXT PRIMARY KEY` — catalog key (`first_checkin`, `streak_3`, `streak_7`, `streak_14`, `streak_30`, `streak_100`, `shield_saver`)
   - `habit_id TEXT NULL REFERENCES habits(id)`
   - `unlocked_at TEXT NOT NULL` — UTC ISO-8601 timestamp

7. **`sync_outbox`**
   - `id TEXT PRIMARY KEY` — client-generated UUID v4
   - `entity_type TEXT NOT NULL` — `'habit'` | `'check_in'` | `'shield_usage'` | `'badge_unlock'` | `'habit_pause_period'`
   - `entity_id TEXT NOT NULL` — entity primary key
   - `operation TEXT NOT NULL` — `'upsert'` | `'delete'`
   - `payload_json TEXT NOT NULL` — compact UTF-8 JSON snapshot of the entity
   - `created_at TEXT NOT NULL` — UTC ISO-8601 timestamp
   - `attempts INTEGER NOT NULL DEFAULT 0`
   - `last_error TEXT NULL`
   - **`habit_pause_period` payload schema** (snake_case): `id`, `habit_id`, `start_date`, nullable `end_date`, `started_at`, nullable `ended_at`, `created_at`. Emitted as `upsert` on archive (open interval), restore (closed interval), and soft-delete (close any open interval) in the same transaction as the pause-row mutation.

## Public contracts and boundaries

### 1. Core Time Primitive (`lib/domain/models/local_date.dart`)
- `LocalDate(int year, int month, int day)`: immutable value object representing a calendar date independent of time-of-day or timezone offset.
  - `LocalDate.parse(String isoDate)`: validates strict `YYYY-MM-DD` format and real calendar validity (rejecting e.g. `2026-02-30`); throws `FormatException` on invalid input.
  - `toIsoString()`: returns `YYYY-MM-DD`.
  - `addDays(int days)`, `differenceInDays(LocalDate other)`, `isoWeekMonday()` (Monday of the date's ISO-8601 Mon–Sun week), `compareTo(LocalDate other)`.
- `LocalDateClock` interface (`lib/core/clock/local_date_clock.dart`):
  - `LocalDate todayLocalDate()`
  - `DateTime nowUtc()`
  - Production implementation reads `DateTime.now()`; tests inject `FakeLocalDateClock`.

### 2. Cryptographic Identity Service (`lib/core/crypto/identity_service.dart`)
- `Future<AnonymousIdentity> ensureIdentity()`:
  - Loads existing seed from secure storage if present; otherwise generates a new Ed25519 keypair, stores seed in secure storage, and upserts `identity_profile` row.
  - If secure storage contains a seed whose derived `public_key_b64` differs from `identity_profile` (or `identity_profile` is missing), reconciles `identity_profile` from the secure-storage keypair deterministically without regenerating the key. When the derived public key changes, `disclosure_acknowledged_at` is reset to `NULL` so the Device-Loss Disclosure Gate must be re-acknowledged for the new identity; metadata drift for the same public key preserves the existing acknowledgment.
  - Throws typed `IdentityStorageException` if OS secure storage read/write fails.
- `Future<AnonymousIdentity> acknowledgeDeviceLossDisclosure()`:
  - Sets `disclosure_acknowledged_at = clock.nowUtc()` on `identity_profile` and returns updated identity.
- `Future<SignedPayload> signCanonicalPayload(Map<String, Object?> payload)`:
  - Recursively sorts map keys lexicographically, serializes as compact UTF-8 JSON, signs with the Ed25519 private key, and returns `SignedPayload(publicKeyB64, signatureB64, payloadUtf8)`.
- `Future<bool> verifyCanonicalPayload(SignedPayload signed)`:
  - Verifies `signatureB64` over `utf8.encode(payloadUtf8)` using `publicKeyB64`.

### 3. Pure-Dart Deterministic Streak Engine (`lib/domain/streak_engine/streak_engine.dart`)
Zero imports from `package:flutter`, `package:drift`, or platform plugins.
- Input signature:
  `StreakEvaluationResult evaluate({ required HabitConfig habit, required Iterable<LocalDate> activeCheckInDates, required Iterable<ShieldUsageRecord> existingShieldUsages, required LocalDate todayLocalDate, Iterable<PauseRange> pauseRanges = const [] })`
  - `PauseRange(startDate, endDate)` (`lib/domain/models/habit_models.dart`) is an inclusive device-local calendar interval; `endDate == null` represents an open archive interval.
- Output:
  - `StreakSnapshot`:
    - `int currentStreak` (days for `daily`, weeks for `weekly`)
    - `int longestStreak` (days for `daily`, weeks for `weekly`)
    - `bool isCompletedToday`
    - `int weeklyProgressCount` (distinct active check-in days in `todayLocalDate`'s ISO week, `0..7`, including check-ins on paused dates and always reported for a fully paused current week)
    - `int weeklyTarget` (`habit.targetDaysPerWeek`; `7` for `daily`)
    - `int effectiveWeeklyTarget` (`min(weeklyTarget, 7 - pausedDaysInCurrentIsoWeek)` for both `daily` and `weekly`, including the empty-history return path; `0` means fully paused “Week paused”)
    - `int shieldsRemaining` (`0..3`)
    - `StreakStatus streakStatus` (`active` | `atRisk` | `protected` | `broken`)
    - `int totalCheckIns`
  - `List<ShieldUsageRecord> appliedShieldUsages` (complete deterministic set of shields consumed across history)
  - `List<ShieldUsageRecord> newlyAppliedShieldUsages` (subset not present in `existingShieldUsages`, for persistence by the application layer)

### 4. Pure-Dart Milestone Badge Evaluator (`lib/domain/badges/badge_evaluator.dart`)
Zero imports from `package:flutter` or `package:drift`.
- Static catalog (`BadgeCatalog.all`, 7 badges):
  1. `first_checkin` — **First Step**: `totalActiveCheckInsAcrossAllHabits >= 1`
  2. `streak_3` — **Momentum**: any habit has `longestStreak >= 3`
  3. `streak_7` — **One Week Strong**: any habit has `longestStreak >= 7`
  4. `streak_14` — **Fortnight Flame**: any habit has `longestStreak >= 14`
  5. `streak_30` — **Monthly Master**: any habit has `longestStreak >= 30`
  6. `streak_100` — **Centurion**: any habit has `longestStreak >= 100`
  7. `shield_saver` — **Shield Saver**: any habit has `appliedShieldUsages.isNotEmpty`
- `List<BadgeUnlockCandidate> evaluateNewUnlocks({ required Map<String, StreakEvaluationResult> evaluationsByHabitId, required Set<String> alreadyUnlockedBadgeIds })`: returns deterministic newly earned badges with triggering `habitId`.

### 5. Repositories & Validation Errors (`lib/features/habits/data/`, `lib/features/check_ins/data/`)
- `HabitRepository`:
  - `Stream<List<Habit>> watchActiveHabits()` (`deleted_at IS NULL AND archived_at IS NULL`, ordered by `created_at ASC`)
  - `Stream<List<Habit>> watchArchivedHabits()` (`deleted_at IS NULL AND archived_at IS NOT NULL`, ordered by `archived_at DESC`)
  - `Stream<List<PauseRange>> watchPauseRanges(String habitId)` (reactive persisted pause intervals, ordered by `started_at ASC`)
  - `Future<List<PauseRange>> getPauseRanges(String habitId)`
  - `Future<Habit> createHabit(CreateHabitInput input)`
  - `Future<Habit> updateHabit(String habitId, UpdateHabitInput input)`
  - `Future<void> archiveHabit(String habitId)` / `unarchiveHabit(String habitId)`
  - `Future<void> softDeleteHabit(String habitId)`
- `CheckInRepository`:
  - `Stream<List<CheckIn>> watchCheckInsForHabit(String habitId)` (`deleted_at IS NULL`, ordered by `local_date DESC`)
  - `Future<CheckIn> checkInToday({ required String habitId, String? note })` (idempotent upsert on `(habit_id, todayLocalDate)`; resurrects soft-deleted row if previously undone today, preserving the existing note when `note` is null/blank)
  - `Future<void> undoCheckInToday({ required String habitId })` (sets `deleted_at = nowUtc` on today's row if active; no-op if not checked in today)
  - `Future<CheckIn> updateTodayNote({ required String habitId, String? note })`
- `CheckInController`:
  - `Future<ReconcileResult> archiveHabit({ required String habitId })` (reconciles active habits at the archive boundary, then archives atomically)
  - `Future<ReconcileResult> unarchiveHabit({ required String habitId })` (restores and reconciles immediately atomically)
  - `Future<ReconcileResult> reconcileAllHabits()` (evaluates only non-archived, non-deleted habits)
- Validation errors return typed `DomainValidationException(field, code, message)`:
  - `title`: required, trimmed length `1..60` (`title_empty`, `title_too_long`)
  - `description`: optional, trimmed length `<= 200` (`description_too_long`)
  - `note`: optional, trimmed length `<= 280` (`note_too_long`)
  - `targetDaysPerWeek`: must be `7` when `frequencyType == daily`, and `1..6` when `frequencyType == weekly` (`invalid_target_days`)
  - `iconKey` / `colorKey`: must belong to allowlist (`invalid_icon_key`, `invalid_color_key`)
  - Check-in on archived or soft-deleted habit throws `HabitStateException('habit_not_active')`.

## Behavioral invariants and state transitions

### 1. Streak Engine Mathematical Rules
Constants: `kDefaultInitialShields = 1`, `kMaxShields = 3`, `kDailyShieldEarnInterval = 7`, `kWeeklyShieldEarnInterval = 2`.

**General Rules:**
- Duplicate check-in dates in input are deduplicated.
- Check-in dates strictly after `todayLocalDate` (e.g., if user traveled west across timezones after checking in) are ignored for streak-break computation and do not throw; `isCompletedToday` checks exact equality with `todayLocalDate`.
- **Pause intervals:** `pauseRanges` are inclusive local-date intervals. Paused dates are excluded from penalty requirements: a paused date without a check-in never consumes a shield and never resets `currentStreak`, `longestStreak`, or the shield-earn cadence. A check-in on a paused date still counts normally (incrementing streak, progress, and earn cadence). `effectiveWeeklyTarget = min(weeklyTarget, 7 - pausedDaysInCurrentIsoWeek)` for both `daily` (`weeklyTarget = 7`) and `weekly`, in every evaluation path including the empty-history return; `0` denotes a fully paused current week (“Week paused”).
- If `activeCheckInDates` (filtered to `<= todayLocalDate`) is empty: `currentStreak = 0`, `longestStreak = 0`, `isCompletedToday = false`, `weeklyProgressCount = 0`, `effectiveWeeklyTarget` still computed from `pauseRanges` for `todayLocalDate`'s ISO week, `shieldsRemaining = habit.initialShields.clamp(0, 3)`, `streakStatus = StreakStatus.broken`, `appliedShieldUsages = []`.

**Daily Habit Rules (`frequencyType == daily`):**
- Let `d0` be the earliest active check-in date `<= todayLocalDate`.
- Initialize `shields = habit.initialShields.clamp(0, 3)`, `runningStreak = 0`, `longestStreak = 0`, `consecutiveSinceLastEarn = 0`.
- Iterate calendar date `d` from `d0` through `todayLocalDate` inclusive:
  - If `d` has an active check-in:
    - `runningStreak += 1`
    - `longestStreak = max(longestStreak, runningStreak)`
    - `consecutiveSinceLastEarn += 1`
    - If `consecutiveSinceLastEarn == 7`: `consecutiveSinceLastEarn = 0`; if `shields < 3`, `shields += 1`.
  - Else if `d` is inside a `pauseRanges` interval:
    - Skip `d` (`continue`) without consuming a shield and without changing `runningStreak` or `consecutiveSinceLastEarn`.
  - Else if `d < todayLocalDate` (a missed past day):
    - If `runningStreak > 0` and `shields > 0`:
      - Consume 1 shield: `shields -= 1`, record `ShieldUsageRecord(coveredDate: d, reason: 'missed_day')`.
      - `runningStreak` is preserved (neither incremented nor reset); `consecutiveSinceLastEarn` is preserved.
    - Else:
      - `runningStreak = 0`, `consecutiveSinceLastEarn = 0`.
  - Else (`d == todayLocalDate` and not checked in yet):
    - Do NOT consume a shield and do NOT reset `runningStreak`; today remains open until midnight rollover.
- `effectiveWeeklyTarget = min(7, 7 - pausedDaysInCurrentIsoWeek)`; `weeklyProgressCount` counts distinct check-in dates in `todayLocalDate`'s ISO week (including check-ins on paused dates).
- Final `streakStatus` for `daily`:
  - `isCompletedToday == true` -> `StreakStatus.active`
  - `isCompletedToday == false && runningStreak == 0` -> `StreakStatus.broken`
  - `isCompletedToday == false && runningStreak > 0` and yesterday (`todayLocalDate.addDays(-1)`) is in `appliedShieldUsages` -> `StreakStatus.protected`
  - Otherwise -> `StreakStatus.atRisk`.

**Weekly Habit Rules (`frequencyType == weekly`):**
- Weeks are ISO-8601 Monday–Sunday buckets keyed by `weekMonday = date.isoWeekMonday()`.
- Let `w0` be `d0.isoWeekMonday()` and `wToday` be `todayLocalDate.isoWeekMonday()`.
- Initialize `shields = habit.initialShields.clamp(0, 3)`, `runningStreak = 0`, `longestStreak = 0`, `consecutiveWeeksSinceEarn = 0`.
- Iterate ISO week `w` from `w0` through `wToday` stepping by `+7 days`:
  - Let `count` = number of distinct active check-in dates in `[w, w + 6 days]` (and `<= todayLocalDate`), regardless of paused status.
  - Let `pausedDays` = number of dates in `[w, w + 6 days]` covered by `pauseRanges`, and `adjustedTarget = min(habit.targetDaysPerWeek, 7 - pausedDays)`.
  - If `w < wToday` (completed past week):
    - If `pausedDays == 7` (fully paused past week): the week is frozen — no streak increment, no streak reset, no shield consumption, and no shield-earn cadence change.
    - Else if `count >= adjustedTarget`:
      - `runningStreak += 1`
      - `longestStreak = max(longestStreak, runningStreak)`
      - `consecutiveWeeksSinceEarn += 1`
      - If `consecutiveWeeksSinceEarn == 2`: `consecutiveWeeksSinceEarn = 0`; if `shields < 3`, `shields += 1`.
    - Else (missed weekly target):
      - If `runningStreak > 0` and `shields > 0`:
        - Consume 1 shield: `shields -= 1`, record `ShieldUsageRecord(coveredDate: w, reason: 'missed_week')`.
        - `runningStreak` and `consecutiveWeeksSinceEarn` are preserved.
      - Else:
        - `runningStreak = 0`, `consecutiveWeeksSinceEarn = 0`.
  - Else (`w == wToday`, current in-progress week):
    - Always set `weeklyProgressCount = count` first, including fully paused weeks.
    - If `pausedDays == 7` (fully paused current week): freeze streak, shields, and earn cadence (no streak increment; no shield consumption or earn). Status resolves to `StreakStatus.active` because `effectiveWeeklyTarget == 0` and `weeklyProgressCount >= 0`.
    - Else if `count >= adjustedTarget`:
      - `runningStreak += 1`
      - `longestStreak = max(longestStreak, runningStreak)`
      - If `consecutiveWeeksSinceEarn + 1 == 2` and `shields < 3`: `shields += 1`.
    - Else: do NOT consume a shield and do NOT reset `runningStreak` while the week is still in progress.
- Final `streakStatus` for `weekly` (outside the empty-history return path):
  - `weeklyProgressCount >= effectiveWeeklyTarget` -> `StreakStatus.active`
  - `runningStreak == 0 && weeklyProgressCount == 0` -> `StreakStatus.broken`
  - `runningStreak > 0` and `wToday.addDays(-7)` is in `appliedShieldUsages` -> `StreakStatus.protected`
  - Otherwise -> `StreakStatus.atRisk`.

### 2. Onboarding Disclosure Gate Invariant
- GoRouter redirect guard blocks all routes other than `/onboarding` while `identity_profile.disclosure_acknowledged_at == NULL`.
- Once acknowledged, `/onboarding` redirects to `/` (Today Dashboard).

### 3. Transactional Outbox & Idempotency Invariants
- Every write to `habits`, `check_ins`, `shield_usages`, `badge_unlocks`, or `habit_pause_periods` executes inside a single Drift SQLite `transaction(() async { ... })` alongside the corresponding `sync_outbox` insert. The only emitted `entity_type` values are `'habit'`, `'check_in'`, `'shield_usage'`, `'badge_unlock'`, and `'habit_pause_period'`.
- Calling `checkInToday` twice on the same `(habitId, todayLocalDate)` is idempotent: it does not create a duplicate row or double-count the streak; if a note is supplied on the second call, it updates `note` and `updated_at`; if a null/blank note is supplied (including when resurrecting a previously undone same-day row), any existing note is preserved.
- `CheckInController.checkInToday` commits the check-in + outbox transaction first so reactive UI streams can emit the visible completion state promptly, then runs idempotent reconciliation in a separate transaction to persist derived shields/badges; reconciliation is re-run on mount/resume and after archive/restore so a failed reconciliation never loses the committed check-in.
- Archiving reconciles active streak state at the archive boundary before creating the open pause interval; restoring closes the pause interval and reconciles immediately as of the restore date. `reconcileAllHabits` itself evaluates only non-archived, non-deleted habits.
- Badge unlocks are monotonic: once inserted into `badge_unlocks`, undoing today's check-in or deleting a habit never deletes the unlocked badge.

## UX and interaction nuances

Design tier: handoff

> **Design Handoff Note:** Because this is a greenfield mobile app, `designer` will produce both `.open-factory/domains/design-system.md` (starter design system tokens, typography, color semantics, light/dark themes, spacing, and Flutter component guidance) and the Slice 1 UX/UI handoff bundle before subtasks `S1-5` and `S1-6` begin. The universal UX flows and behavioral requirements below are product-intent truth.

### Universal User Flows & Screen Contracts

1. **Onboarding & Device-Loss Disclosure Gate (`/onboarding`)**
   - Displays app value proposition (offline-first, zero-PII anonymous mode) and the newly generated anonymous handle (e.g., `Swift-Falcon-4A9F`).
   - Prominent, plain-language **No-Recovery Warning**: explains that anonymous local mode stores cryptographic keys only on this device, has no cloud recovery in Slice 1, and uninstalling the app, clearing app storage, or losing the device permanently destroys streak history.
   - Explicit acknowledgment control (checkbox/switch: *"I understand my anonymous data is stored only on this device and cannot be recovered if lost"*).
   - Primary CTA (*"Start Tracking Offline"*) remains **disabled** until the acknowledgment control is checked.
   - **Error state**: If OS secure storage fails during key generation, show a non-technical error banner with a *"Retry"* button; never allow bypassing the gate without a valid keypair.

2. **Today / Home Dashboard (`/`)**
   - Header displays today's local date, quick access to Badges/Profile, and a primary *"New Habit"* action.
   - Active habits list displays each habit's icon, color accent, title, current streak count + unit (`days` or `weeks`), `streakStatus` indicator (`active`, `at_risk`, `protected`, `broken`), shield count (`0..3`), and for `weekly` habits, weekly progress (`X / Y days this week`).
   - **One-tap Check-in**: Tapping the check-in control toggles today's completion immediately with clear visual state change and a lightweight affordance (snackbar/action or inline icon) to *"Add note"* or *"Undo"*.
   - Tapping a habit card navigates to Habit Detail (`/habits/:id`).
   - **Empty state**: When no active habits exist, display an inviting zero-state message with a single primary *"Create your first habit"* CTA (and link to Archived habits if archived habits exist).
   - **Loading / Error states**: Skeleton/spinner on initial DB stream load; recoverable error state with retry if DB query fails.
   - **Overflow**: Habit titles up to 60 chars wrap up to 2 lines with ellipsis without breaking card alignment or pushing the check-in button off-screen.

3. **Create / Edit Habit (`/habits/new`, `/habits/:id/edit`)**
   - Form fields: Title (required, live character counter `0/60`), Description (optional, `0/200`), Icon picker (12 allowlisted icons), Color picker (6 semantic palette options), Frequency segmented selector (`Daily` vs `Weekly`).
   - When `Weekly` is selected, show a `Target days per week` selector (`1..6`) with live helper text showing the derived rest-day allowance (e.g., *"4 days/week — 3 rest days built in"*).
   - Inline validation errors shown on blur/submit for empty/over-length title or description.
   - Edit mode includes *"Archive Habit"* (moves out of Today without losing history) and *"Delete Habit"* (requires explicit destructive confirmation dialog explaining soft-removal from active views).

4. **Habit Detail & History (`/habits/:id`)**
   - Summary header: current streak, longest streak, shields remaining (`X / 3`), total check-ins, and weekly progress bar (for `weekly` habits).
   - Today's check-in card: toggle today's check-in and add/edit today's optional note (max 280 chars).
   - Reverse-chronological (newest-first) history list showing past active check-ins (date + optional note) and shield-protected dates (clearly distinguished as *"Shield used"*).
   - Overflow: Long notes (up to 280 chars) wrap cleanly inside history rows without clipping.

5. **Badges & Anonymous Profile / Settings (`/profile`, `/badges`)**
   - **Anonymous Identity Card**: displays deterministic `display_handle`, `anonymous_id`, and `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`) with a one-tap *"Copy Fingerprint"* button that triggers a brief confirmation toast/snackbar.
   - **Device-Loss Reminder Card**: persistent reminder of local-only storage with acknowledgment timestamp.
   - **Slice 2 Entry Point (Non-Broken Placeholder)**: Informational card *"Cloud Sync & Claim Account — Coming in Slice 2"* (clearly labeled as upcoming/disabled, no dead buttons or error popups).
   - **Milestone Badges Grid/List**: displays all 7 catalog badges, distinguishing unlocked badges (with unlock date) from locked badges (with clear unlock criterion text).
   - **Archived Habits Access**: allows viewing archived habits and unarchiving them back to the Today Dashboard.

## Non-functional requirements and security
- **Zero PII**: No email, phone, name, device advertising ID, or IP telemetry collected or transmitted. Zero outbound network permissions/calls in Slice 1.
- **Key Hygiene**: Ed25519 private key seed is stored exclusively in hardware-backed OS secure storage (`flutter_secure_storage`) and never logged via `debugPrint` / `print`.
- **Dependency Boundaries**: `lib/domain/` must have zero imports from `package:flutter`, `package:drift`, or platform plugins (verified via static analysis / test suite).
- **Performance**: `StreakEngine.evaluate` over 365+ days of check-in history completes in `< 5 ms` on mobile/VM; Today Dashboard stream updates within 1 frame (`< 16 ms`) on local check-in tap (measured median/average via `test/features/check_ins/check_in_latency_test.dart`; check-in write commits before reconciliation so visible stream state is not blocked by full reconciliation).
- **Backup policy**: The dedicated SQLite database directory (`<Documents>/streak_buddy/`) and all SQLite files inside it (`streak_buddy.sqlite` plus `-journal`, `-wal`, and `-shm` sidecars, including files created after open) are excluded from iOS iCloud backup via directory-level exclusion applied after the database opens. Missing native channel (`MissingPluginException`) is degraded only for tests/unsupported embedders; native `PlatformException` failures propagate rather than silently allowing backup.
- **Data Integrity**: All multi-table mutations (entity write + `sync_outbox` + shield persistence + badge unlock) execute inside SQLite transactions; check-in + outbox commits in its own transaction before the idempotent reconciliation transaction.

## Approach and alternatives
- **Chosen architecture**:
  - Drift (SQLite) with UUID v4 keys, `local_date` uniqueness, soft-delete tombstones, and transactional `sync_outbox` ([ADR 001](decisions/001-local-persistence-with-drift-sqlite-sync-ready-schema.md)).
  - Device-bound Ed25519 cryptographic identity in OS secure storage with deterministic public handles and canonical JSON signing ([ADR 002](decisions/002-zero-pii-anonymous-cryptographic-identity.md)).
  - Feature-first Flutter architecture with Riverpod, GoRouter, and a pure-Dart domain layer ([ADR 003](decisions/003-flutter-modular-architecture-state-management.md)).
- **Rejected alternatives**:
  - Storing mutable streak counters directly on `habits` as the source of truth — rejected because timezone shifts, same-day undo, and Slice 2 union-of-dates merges would cause counter drift; instead, `StreakEngine` deterministically derives snapshots from `check_ins` + `shield_usages`.
  - Using Supabase Anonymous Auth in Slice 1 — rejected because Slice 1 must work 100% offline with zero backend dependency.

## Acceptance scenarios

- [x] **Happy path (Onboarding & Keypair):** Verified in `test/core/crypto/identity_service_test.dart`, `test/features/onboarding/onboarding_screen_test.dart`, and `test/integration/offline_core_flow_test.dart`.
- [x] **Happy path (Habit CRUD & Daily Check-in):** Verified in `test/features/habits/habit_repository_test.dart`, `test/features/habits/today_dashboard_test.dart`, and `test/integration/offline_core_flow_test.dart`.
- [x] **Happy path (Weekly Habit & Rest Days):** Verified in `test/domain/streak_engine/streak_engine_test.dart` and `test/features/habits/today_dashboard_test.dart`.
- [x] **Edge / boundary case (Daily Shield Auto-Protection & Replenishment):** Verified in `test/domain/streak_engine/streak_engine_test.dart`, `test/features/check_ins/check_in_repository_test.dart`, and `test/integration/offline_core_flow_test.dart`.
- [x] **Edge / boundary case (Same-Day Check-in Idempotency & Undo):** Verified in `test/features/check_ins/check_in_repository_test.dart` and `test/features/habits/today_dashboard_test.dart`.
- [x] **Edge / boundary case (Timezone / Future Check-in Guard):** Verified in `test/domain/streak_engine/streak_engine_test.dart`.
- [x] **Failure / recovery path (Validation & Storage Fault):** Verified in `test/features/habits/habit_repository_test.dart`, `test/core/crypto/identity_service_test.dart`, and `test/features/onboarding/onboarding_screen_test.dart`.
- [x] **Failure / recovery path (Signing Verification):** Verified in `test/core/crypto/identity_service_test.dart`.
- [x] **Edge / boundary case (Archive/Restore Pause Intervals & Reactive Snapshots):** Verified in `test/domain/streak_engine/streak_engine_test.dart`, `test/features/habits/habit_detail_screen_test.dart`, `test/features/profile/profile_restore_test.dart`, `test/features/habits/today_dashboard_test.dart`, and `test/features/check_ins/check_in_repository_test.dart`.
- [x] **Performance (Check-in → Today Dashboard Stream Update < 16 ms):** Verified in `test/features/check_ins/check_in_latency_test.dart` (median and average under 16 ms with 3 habits / 60+ days history; measured values printed by the test).

## Open questions and decisions log

| Question | Decision | Status (`confirmed` / `assumed` / `open`) |
| --- | --- | --- |
| Local database technology | Drift (SQLite) with UUID v4 keys and sync-ready outbox (ADR 001) | `confirmed` |
| UI design workflow | `Design tier: handoff` — Designer creates starter design system + Slice 1 handoff before UI build | `confirmed` |
| Starting shields, cap, and earn cadence | Start with 1 shield, max cap 3; earn +1 per 7 consecutive daily streak days or 2 consecutive completed weekly targets | `confirmed` |
| Retroactive check-ins for past days in Slice 1 | Disallowed in Slice 1 (today-only check-in/undo) to keep streak/shield rules simple and deterministic | `confirmed` |
| Badge revocation on undo/delete | Badges are monotonic (never revoked once unlocked) | `confirmed` |
| Local schema version | `schemaVersion = 3` (ADR 001's initial `schemaVersion = 1` pin was the Slice 1 starting baseline before pause-date columns); all migrated audit timestamps are validated with rollback on malformed data | `confirmed` |
| Android secure storage implementation | `flutter_secure_storage` v11 native Android KeyStore AES-GCM defaults with `resetOnError: false`; ADR 002's `EncryptedSharedPreferences` wording is historical | `confirmed` |
| History ordering on Habit Detail | Reverse-chronological (newest first), matching the approved design handoff | `confirmed` |

## Subtasks

1. **[x] `S1-1` — `Scaffold Flutter app, core primitives, and Drift SQLite schema`** *(checkpoint approved)*
2. **[x] `S1-2` — `Implement zero-PII Ed25519 identity service and GoRouter disclosure guard`** *(checkpoint approved, Pass 2)*
3. **[x] `S1-3` — `Implement pure-Dart Streak Engine and Milestone Badge Evaluator`** *(checkpoint approved)*
4. **[x] `S1-4` — `Build Habit CRUD, Daily Check-in, and Badge repositories with transactional outbox`** *(checkpoint approved)*
5. **[x] `S1-5` — `Implement Onboarding Gate, Today Dashboard, and Create/Edit Habit UI`** *(verified: analyze clean, 94/94 tests passing)*
6. **[x] `S1-6` — `Implement Habit Detail & History, Badges, and Anonymous Profile screens + integration tests`** *(verified: analyze clean, 95/95 tests passing)*

## Test plan
- **Unit / integration (`engineer`):**
  - `LocalDate` parsing, invalid calendar date rejection, ISO week Monday calculation across leap years and year boundaries (e.g., Dec 31 / Jan 1).
  - `StreakEngine` exhaustive matrix: daily streaks, weekly streaks (`1..6` target days), shield earn cadence (7 days / 2 weeks), shield cap at 3, multi-day misses exhausting shields, same-day open window (`atRisk` vs `protected`), future-date guard, empty check-in history, and pause-range behavior (daily/weekly `effectiveWeeklyTarget`, partial-pause weeks, fully paused current/past weeks, check-ins on paused dates).
  - `BadgeEvaluator` unlock criteria for all 7 badges and idempotency.
  - `IdentityService` keypair generation, deterministic handle/fingerprint derivation, Ed25519 sign/verify, tamper failure, secure-storage fault handling, and key-reconciliation disclosure reset.
  - Drift in-memory SQLite tests for schema creation, `UNIQUE(habit_id, local_date)`, soft-delete tombstones, resurrection on re-check-in with note preservation, transactional `sync_outbox` writes for all five entity types, and malformed migration timestamp rollback.
  - Controller/repository tests for archive-boundary reconciliation, immediate restore reconciliation, reactive pause streams, soft-delete pause closure, and check-in → Today Dashboard stream latency benchmark.
- **Black-box contract (`qa`):**
  - Verify public repository contracts, validation error codes, GoRouter disclosure gate enforcement, and canonical signing payload structure from outside implementation internals.
  - Verify `lib/domain/` has zero Flutter or Drift imports (including `dart:io` and `part`/`part of` directives).
  - Verify interactive Habit Detail check-in/note/undo, archive Undo snackbar after pop, Profile restore, iOS backup channel arguments, and unclipped `2.0x` text scaling across all five screens.
- **Widget / E2E UI (`qa`):**
  - Full Flutter widget integration tests driving `/onboarding` -> `/` -> `/habits/new` -> one-tap check-in + note + undo -> `/habits/:id` -> `/badges` -> `/profile` (copy fingerprint) using an in-memory Drift DB, fake secure storage, and `FakeLocalDateClock` advancing days across shield consumption.

## Documentation impact
- **Active domains to create/update on promotion:**
  - `.open-factory/domains/design-system.md` (created by `designer` prior to `S1-5`).
  - `.open-factory/domains/offline-core.md` (new living domain created upon Slice 1 completion covering Drift schema, anonymous cryptographic identity, Streak Engine rules, and Badge catalog).
- **Project context & repo docs:**
  - Update `README.md` with Flutter setup, `build_runner` codegen command, and `flutter test` instructions.
  - Update `.open-factory/context.md` roadmap status when Slice 1 completes.
  - ADRs `001`, `002`, `003` already recorded under `.open-factory/decisions/`.

## Rollout and rollback
- **Rollout:** Slice 1 is delivered on a feature branch via Conventional Commits and merged via PR after `flutter analyze`, `flutter test`, and black-box QA pass. No backend migrations or production infrastructure changes are deployed in Slice 1.
- **Rollback:** Because Slice 1 is a greenfield client-only foundation with no deployed backend state, rollback is a clean git revert of the Slice 1 PR(s) with zero user data migration impact.
