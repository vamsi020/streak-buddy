---
id: offline-core
title: Offline-First Core, Identity & Streak Engine
status: active
paths: [lib/core/clock/, lib/core/crypto/, lib/core/database/, lib/core/router/, lib/domain/, lib/features/onboarding/, lib/features/habits/, lib/features/check_ins/, lib/features/badges/, lib/features/profile/]
updated: 2026-12-27T22:45:00.000Z
---

## Purpose
Owns Streak Buddy's offline-first local foundation: Drift (SQLite) persistence with a sync-ready transactional outbox, zero-PII device-bound Ed25519 anonymous identity, pure-Dart deterministic Streak Engine and Milestone Badge Evaluator, flexible habit CRUD, and idempotent daily check-ins.

## Contracts
- **Local Storage (ADR 001 — `lib/core/database/`):**
  - Drift SQLite (`schemaVersion = 3`, `PRAGMA foreign_keys = ON`) with 7 tables: `identity_profile`, `habits`, `habit_pause_periods`, `check_ins` (`UNIQUE(habit_id, local_date)`, index `idx_check_ins_habit_date`), `shield_usages` (`UNIQUE(habit_id, covered_date)`), `badge_unlocks`, and `sync_outbox`. `habit_pause_periods` stores inclusive `start_date` / `end_date` local calendar dates plus immutable `started_at` / `ended_at` UTC audit instants. Archive and restore capture `LocalDateClock.todayLocalDate()`; timezone travel cannot rewrite an interval. v2->v3 deterministically backfills those dates with UTC timestamp date substrings; v1->v3 creates the table directly and backfills open archived habits. Both upgrade paths validate all migrated audit timestamps (`habits.created_at`, `updated_at`, nullable `archived_at`/`deleted_at`; pause `started_at`, nullable `ended_at`, `created_at`) before any DDL and roll back the schema transaction on malformed values.
  - Primary-key conventions: user-authored syncable tables (`habits`, `check_ins`, `shield_usages`, `sync_outbox`) use client-generated UUID v4 strings; `identity_profile.id` is fixed `'local'`; `badge_unlocks.badge_id` uses catalog keys; migrated pause rows use deterministic `migration-archive-<habitId>`. Dates use local-timezone ISO `YYYY-MM-DD` (`LocalDate`); deletions use `deleted_at` UTC ISO-8601 tombstones.
  - `sync_outbox.entity_type` has exactly five values: `'habit'`, `'check_in'`, `'shield_usage'`, `'badge_unlock'`, and `'habit_pause_period'`. `habit_pause_period` payload keys are `id`, `habit_id`, `start_date`, nullable `end_date`, `started_at`, nullable `ended_at`, `created_at` (snake_case), emitted as `upsert` on archive (open), restore (close), and soft-delete close.
  - iOS backup exclusion covers a dedicated `<Documents>/streak_buddy/` database directory plus `streak_buddy.sqlite` and its `-journal`/`-wal`/`-shm` sidecars. Dart creates the directory and argues `[directory, db, db-journal, db-wal, db-shm]` over `streak_buddy/database_backup`; directory-level exclusion covers sidecars created after open (SQLite uses DELETE journal mode). Only `MissingPluginException` is degraded for tests/unsupported embedders; native `PlatformException` failures propagate.
- **Anonymous Cryptographic Identity (ADR 002 — `lib/core/crypto/`):**
  - Ed25519 seed stored exclusively in OS secure storage (`flutter_secure_storage`, key `streak_buddy.identity.ed25519_seed_v1`, iOS `first_unlock_this_device`, Android KeyStore AES-GCM with `resetOnError: false`).
  - Deterministic public identifiers from `sha256(publicKeyBytes)`: `anonymous_id` (`anon_` + 16 lower hex), `public_key_b64` (43-char unpadded base64url), `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`), `display_handle` (`<Adjective>-<Noun>-<4 UPPER HEX>`).
  - `ensureIdentity()` reconciles `identity_profile` from the secure-storage keypair without regenerating; if the derived public key differs from the stored profile it resets `disclosure_acknowledged_at` to `NULL` so the Device-Loss Disclosure Gate is re-acknowledged for the new identity, while same-key metadata drift preserves the existing acknowledgment.
  - Recursive lexicographical JSON canonicalization + Ed25519 sign/verify (`signCanonicalPayload` / `verifyCanonicalPayload`) ready for Slice 2 Claim Account.
  - Mandatory Device-Loss Disclosure Gate enforced by GoRouter redirect guard until `identity_profile.disclosure_acknowledged_at != NULL`.
- **Pure-Dart Domain Layer (ADR 003 — `lib/domain/`):**
  - Zero imports from `package:flutter`, `package:material_ui`, `package:drift`, Riverpod, GoRouter, or platform plugins; the boundary test also forbids `dart:io`, `dart:ffi`, `dart:ui`, and scans `part`/`part of` directives.
  - `StreakEngine.evaluate` input: `habit`, `activeCheckInDates`, `existingShieldUsages`, `todayLocalDate`, optional `pauseRanges = const []`. Deterministic daily & ISO Mon–Sun weekly calculation. Starting shields `1`, max cap `3`, earn `+1` every `7` consecutive daily streak days or `2` consecutive completed weekly targets. Missed past days/weeks auto-consume a shield if available; today / current week stays open without premature penalty. Statuses: `active`, `atRisk`, `protected`, `broken`.
  - Pause contract: paused dates are exempt from penalties (no shield consumption, no streak reset, no earn-cadence change); check-ins on paused dates still count normally. `effectiveWeeklyTarget = min(weeklyTarget, 7 - pausedDaysInCurrentIsoWeek)` for both `daily` (`weeklyTarget = 7`) and `weekly`, including the empty-history return path; `0` means fully paused “Week paused”. Weekly `weeklyProgressCount` always equals distinct active check-ins in the current ISO week. A fully paused past week freezes progression; a fully paused current week freezes streak/shields and resolves `active` (`progress >= 0`).
  - `BadgeCatalog` (7 monotonic badges): `first_checkin`, `streak_3`, `streak_7`, `streak_14`, `streak_30`, `streak_100`, `shield_saver`.
- **Repositories & Outbox (`lib/features/{habits,check_ins,badges}/`):**
  - All writes to `habits`, `check_ins`, `shield_usages`, `badge_unlocks`, and `habit_pause_periods` commit inside Drift SQLite transactions alongside their `sync_outbox` entry (`upsert` / `delete`).
  - Today-only check-in & undo in Slice 1: idempotent `checkInToday` preserves existing note on `note: null`/blank (including resurrection of a previously undone same-day row), updates note when supplied, and resurrects soft-deleted same-day rows cleanly.
  - `CheckInController.checkInToday` commits the check-in + outbox transaction before yielding a microtask for reactive streams and then running idempotent reconciliation in its own transaction, so visible check-in state emits promptly while shield/badge reconciliation completes.
  - `HabitRepository.watchPauseRanges` is a reactive Drift stream; `pauseRangesForHabitProvider` is a `StreamProvider.family` so archive/restore immediately refreshes dependent streak evaluations.
  - `archiveHabit` and `unarchiveHabit` are idempotent no-ops when already in the target state. `CheckInController.archiveHabit` reconciles pre-archive shield usage/badges at the boundary before archiving; `CheckInController.unarchiveHabit` reconciles immediately after restore. `reconcileAllHabits` evaluates only active (non-archived, non-deleted) habits. Soft-deleting an archived habit closes any open pause (`end_date = todayLocalDate`, `ended_at = nowUtc`) in the same transaction and emits its outbox event.
  - Archived streak snapshots use the latest open pause `start_date` as their stable evaluation date (fallback to `archived_at` local date only during transient stream convergence). Archived detail's “Shield used” rows come from the deterministic evaluation and match persisted `shield_usages` because the archive boundary reconciles first.
  - Habit Detail reconciles and invalidates date-dependent providers on mount, app resume, and a `DayRolloverTimer` midnight rollover (Today Dashboard uses the same lifecycle/timer refresh).

## Invariants
- Ed25519 private key seed never enters SQLite, logs, or exception strings (malformed seed `FormatException` is never attached as `cause`).
- Empty string in secure storage throws `IdentityStorageException` rather than silently regenerating a keypair.
- Concurrent `ensureIdentity()` calls coalesce in-flight and reconcile `identity_profile` inside a transaction; a changed public key resets disclosure acknowledgment.
- Badge unlocks are monotonic: undoing a check-in or deleting a habit never revokes an unlocked badge.
- `lib/domain/` remains 100% pure Dart.
- `StreakSnapshot.effectiveWeeklyTarget` equals `min(weeklyTarget, 7 - pausedDaysInCurrentIsoWeek)` for both frequencies; UI progress and “Week paused” use this value. No-shield/no-reset exemption and current-week progress report apply as above.
- `sync_outbox` emits only the five documented entity types; `habit_pause_periods` rows always have a bounded interval after restore or soft-delete.

## Pitfalls
- `flutter_secure_storage` v11 removed `encryptedSharedPreferences: true` in favor of native Android KeyStore AES-GCM defaults; keep `resetOnError: false` so keystore faults surface loudly instead of wiping identity keys.
- In Riverpod 3, guard `state = ...` assignments after `await` with `if (!ref.mounted) return;`, and trigger `CheckInController.reconcileAllHabits()` on mount/resume, day rollover, archive boundary, and restore; never cache pause ranges in a one-shot `FutureProvider` because archive/restore would go stale.
- SQLite uses DELETE journal mode so the rollback journal is `$path-journal`; iOS native backup exclusion must operate on the dedicated database directory (created before open, excluded by resource value) rather than only `fileExists` filtering on sidecars.
- Do not `await` a Drift `Stream.first` inside `testWidgets` fake async before pumping: Drift's stream cleanup timers can stall the next `pump`/`pumpAndSettle`. Use one-shot repository reads (`getPauseRanges`, `getHabitById`) in widget setup and keep reactive stream tests in non-widget tests.
- Always import `package:material_ui/material_ui.dart` in Flutter 3.50+ UI files to avoid deprecated `package:flutter/material.dart` warnings.
