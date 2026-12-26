---
id: offline-core
title: Offline-First Core, Identity & Streak Engine
status: active
paths: [lib/core/clock/, lib/core/crypto/, lib/core/database/, lib/core/router/, lib/domain/, lib/features/onboarding/, lib/features/habits/, lib/features/check_ins/, lib/features/badges/, lib/features/profile/]
updated: 2026-12-26T19:38:49.438Z
---

## Purpose
Owns Streak Buddy's offline-first local foundation: Drift (SQLite) persistence with a sync-ready transactional outbox, zero-PII device-bound Ed25519 anonymous identity, pure-Dart deterministic Streak Engine and Milestone Badge Evaluator, flexible habit CRUD, and idempotent daily check-ins.

## Contracts
- **Local Storage (ADR 001 — `lib/core/database/`):**
  - Drift SQLite (`schemaVersion = 3`, `PRAGMA foreign_keys = ON`) with 7 tables: `identity_profile`, `habits`, `habit_pause_periods`, `check_ins` (`UNIQUE(habit_id, local_date)`, index `idx_check_ins_habit_date`), `shield_usages` (`UNIQUE(habit_id, covered_date)`), `badge_unlocks`, and `sync_outbox`. `habit_pause_periods` stores inclusive `start_date` / `end_date` local calendar dates plus immutable `started_at` / `ended_at` UTC audit instants. Archive and restore capture `LocalDateClock.todayLocalDate()`; timezone travel cannot rewrite an interval. v2->v3 deterministically backfills those dates with UTC timestamp date substrings; v1->v3 creates the table directly and backfills open archived habits.
  - Primary keys are client-generated UUID v4 strings; dates use local-timezone ISO `YYYY-MM-DD` (`LocalDate`); deletions use `deleted_at` UTC ISO-8601 tombstones.
- **Anonymous Cryptographic Identity (ADR 002 — `lib/core/crypto/`):**
  - Ed25519 seed stored exclusively in OS secure storage (`flutter_secure_storage`, key `streak_buddy.identity.ed25519_seed_v1`, iOS `first_unlock_this_device`, Android KeyStore AES-GCM with `resetOnError: false`).
  - Deterministic public identifiers from `sha256(publicKeyBytes)`: `anonymous_id` (`anon_` + 16 lower hex), `public_key_b64` (43-char unpadded base64url), `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`), `display_handle` (`<Adjective>-<Noun>-<4 UPPER HEX>`).
  - Recursive lexicographical JSON canonicalization + Ed25519 sign/verify (`signCanonicalPayload` / `verifyCanonicalPayload`) ready for Slice 2 Claim Account.
  - Mandatory Device-Loss Disclosure Gate enforced by GoRouter redirect guard until `identity_profile.disclosure_acknowledged_at != NULL`.
- **Pure-Dart Domain Layer (ADR 003 — `lib/domain/`):**
  - Zero imports from `package:flutter`, `package:material_ui`, `package:drift`, Riverpod, GoRouter, or platform plugins.
  - `StreakEngine.evaluate`: deterministic daily & ISO Mon–Sun weekly streak calculation. Starting shields `1`, max cap `3`, earn `+1` every `7` consecutive daily streak days or `2` consecutive completed weekly targets. Missed past days/weeks auto-consume a shield if available; today / current week stays open without premature penalty. Statuses: `active`, `atRisk`, `protected`, `broken`.
  - `BadgeCatalog` (7 monotonic badges): `first_checkin`, `streak_3`, `streak_7`, `streak_14`, `streak_30`, `streak_100`, `shield_saver`.
- **Repositories & Outbox (`lib/features/{habits,check_ins,badges}/`):**
  - All writes to `habits`, `check_ins`, `shield_usages`, and `badge_unlocks` commit inside Drift SQLite transactions alongside their `sync_outbox` entry (`upsert` / `delete`).
  - Today-only check-in & undo in Slice 1: idempotent `checkInToday` preserves existing note on `note: null`, updates note when provided, and resurrects soft-deleted same-day rows cleanly.
  - `archiveHabit` and `unarchiveHabit` are idempotent no-ops when already in the target state. Pause dates are inclusive, so a same-day archive/restore pauses that day; check-in remains forbidden while archived.
  - Archived streak snapshots use the latest open pause `start_date` as their stable evaluation date. Native database files are excluded from iOS backup after Drift opens successfully; failure is degraded to a documented local-only policy on unsupported embedders.

## Invariants
- Ed25519 private key seed never enters SQLite, logs, or exception strings (malformed seed `FormatException` is never attached as `cause`).
- Empty string in secure storage throws `IdentityStorageException` rather than silently regenerating a keypair.
- Concurrent `ensureIdentity()` calls coalesce in-flight and reconcile `identity_profile` inside a transaction.
- Badge unlocks are monotonic: undoing a check-in or deleting a habit never revokes an unlocked badge.
- `lib/domain/` remains 100% pure Dart.
- `StreakSnapshot.effectiveWeeklyTarget` is the current ISO week target after inclusive paused days are removed; UI progress and “Week paused” use this value instead of the configured target.

## Pitfalls
- `flutter_secure_storage` v11 removed `encryptedSharedPreferences: true` in favor of native Android KeyStore AES-GCM defaults; keep `resetOnError: false` so keystore faults surface loudly instead of wiping identity keys.
- In Riverpod 3, guard `state = ...` assignments after `await` with `if (!ref.mounted) return;`, and trigger `CheckInController.reconcileAllHabits()` on mount/resume and after cadence edits so cached `shields_remaining` and newly earned badges stay fresh.
- Always import `package:material_ui/material_ui.dart` in Flutter 3.50+ UI files to avoid deprecated `package:flutter/material.dart` warnings.
