---
id: 006-reflection-habit-unified-ritual-home
title: Reflection Habit & Unified Ritual Home
status: done
created: 2026-12-29T23:47:11.247Z
updated: 2026-12-30T15:00:36.148Z
issue: 16
promoted: [context, domain:offline-core, domain:cloud-sync, domain:design-system]
---

# Reflection Habit & Unified Ritual Home

**Design tier:** handoff

> Part 4 of 4 for the Social Pulse program (Phase 6 of 6). Depends on **spec 003** (writing editor). Enforces **D10** (separate habit and reflection streaks).

## Problem

Users benefit from pairing daily habits with reflection in one cohesive ritual, but combining them into a single composite score would punish users on bad days and break Streak Buddy's deterministic `StreakEngine` invariants. We need a lightweight connection that links an optional `reflection` habit to the Pulse editor while keeping **habit streak** and **reflection streak** strictly independent.

## Goals

- Add an optional `habit_kind` (`'standard'` | `'reflection'`) on habits so a reflection habit's check-in opens the Pulse editor and completing a writing (new or extension) records today's check-in.
- Implement pure-Dart `ReflectionStreakEngine` completely independent of `StreakEngine` (D10).
- Deliver a **Unified Ritual Home** (`/ritual`) displaying Habits and Reflections as separate sections with separate streak counters (no composite score) and a weekly reset question suggestion.

## Non-goals

- Composite personal score blending habit and reflection streaks (D10).
- Modifying existing habit streak, pause, or shield rules for `standard` habits.
- Pulse encryption, quota, classification (spec **003**), heatmap/index (spec **004**), or habit groups (spec **005**).

## Data model and storage contract

- **`habits` extension (Drift and Supabase):** `habit_kind TEXT NOT NULL DEFAULT 'standard' CHECK (habit_kind IN ('standard','reflection'))`. Existing rows become `'standard'`.
- **`reflection_activity_days` (Drift):** `activity_date TEXT PK` (local `YYYY-MM-DD`), `synced_at TEXT NULL`. No text, writing ID or topic.
- **`pulse_activity_days` (Supabase):** `user_id uuid REFERENCES auth.users(id) ON DELETE CASCADE`, `activity_date date`, PK `(user_id, activity_date)`. Owner-only `SELECT`; writes only by RPC.
- **Migrations:** the next free Drift version (7 today; spec 003 took 6) and SQL migrations after spec 003's.
- **Pure-Dart domain:** `lib/domain/pulse/pulse_reflection_streak.dart`, computed only from activity dates and today's local date.
- **Route:** `/ritual`, behind the disclosure guard.

## Public contracts and boundaries

- **Activity recording:** a successful local create or extend inserts today's local date in the same Drift transaction (no-op if present). Delete, autosaved drafts, sync pulls and re-encryption record nothing.
- **Habit check-in hook:** after that save commits, call `CheckInController.checkInToday` for every active reflection habit. A check-in failure never fails or rolls back the writing.
- **RPC `pulse_activity_sync(p_device_public_key text, p_dates date[]) returns jsonb`** (`authenticated` execute only, `SECURITY DEFINER`, `SET search_path = ''`): auth and device checks run first via `_sync_require_auth_context` (same `auth_required` / `account_merged` / `device_key_not_bound` contract as `pulse_push`). Payload must be a non-NULL one-dimensional array of at most 1,000 dates with no NULL elements, no date later than `(now() AT TIME ZONE 'utc')::date + 1`, and no date before `0001-01-01`; violations reject with `invalid_payload`. Empty array is valid. Inserts the caller-scoped union (`ON CONFLICT DO NOTHING`, idempotent replay) and returns **all** caller dates sorted ascending and unique as `{"dates":["YYYY-MM-DD", ...]}` (empty `{"dates":[]}`), with no text, writing ID, topic, or other keys. Direct table writes remain denied.
- **Client activity sync:** `PulseRemoteGateway.pulseActivitySync` sends only local `reflection_activity_days` rows with `synced_at IS NULL` in chunks of ≤1,000 dates and performs at least one call per available-cloud sync cycle (including an empty list) so a fresh device restores server dates. Each response is applied in one Drift transaction: insert missing dates with `synced_at = now UTC ISO`, update `synced_at` on returned existing rows, preserve local dates absent from the response, and write no other tables. Failures are non-fatal and leave `synced_at` unchanged for retry. Activity sync runs before pulse push (also while `shouldHoldPushes` is true, since dates are key-independent) and is triggered from the real app lifecycle after session restore/device binding, claim/sign-in/cloud-enable, app resume, and pulse mutations. When cloud mode is unavailable or `cloud_account` is absent/`local_only`, the engine performs zero gateway calls.
- **Account lifecycle:** `claim_account_merge` unions dates (source inserted into target with conflict-ignore, source rows deleted, target-only preserved, replay-idempotent, `merged_counts` keys unchanged); `delete-cloud-account` removes server dates for `user_id` in both `cloud_copy` and `account` scopes and never touches local `reflection_activity_days`.
- **Habit sync:** the `habit` payload adds optional `habit_kind`. The server sets it on insert (absent = `'standard'`) and never changes it on update, so older clients cannot reset it.

## Behavioral invariants and state transitions

- **Independence (D10):** a missed reflection never touches habit streaks or shields; a missed habit never touches the reflection streak.
- **Reflection streak:** consecutive Monday–Sunday weeks with at least one activity date. The current week stays open until it ends. No shields.
- **Extension counts:** creating or extending satisfies both the week and a reflection habit's check-in for today.
- **Deletion:** deleting a writing removes neither its activity date nor the check-in.
- **Habit kind:** chosen at creation and immutable. The app offers one reflection habit; if two devices create one each, both are kept and both are checked in.
- **Check-in path:** a reflection habit's check-in control opens the editor. Archived habits are skipped. Undo works as for any check-in.
- **Compatibility:** existing habits default to `'standard'` with no behavior change.

## UX and interaction nuances

Design tier: handoff

**Penpot gate:** requires **Penpot** design handoff, PNG preview inspection, and user approval before Flutter UI code (per `design-system` domain).

**Handoff bundle:** `.open-factory/design/006-reflection-habit-unified-ritual-home/` (status: `approved` — **Approved by user** for R6 Flutter UI implementation; Penpot page `Refined - Slate Kinetic (Slice 5 — Reflection Ritual)` — `f4457407-fc3d-80df-8009-2cfa44541eb8`, 5 Light/Dark boards, 5 board-scoped PNG exports; universal flows + 4 screen contracts + system delta).

### Layer 1 — Universal UX & User Flows

- **Habit Form:** Optional toggle/choice for habit type (`Standard` vs `Reflection`) with plain explanation that check-ins open the private editor. Create-only; immutable on edit (locked read-only card: `Locked` pill + *"Habit type can't be changed after creation."*); default `Standard`. Create mode includes the *"Private by design"* privacy card when Reflection is selected.
- **Today reflection habit card:** ocean pen check-in control (`>= 48x48dp`) opens `/pulse/write`; no check-in/date is recorded until a writing save succeeds. A successful local create or extension records today's activity date and checks in every active reflection habit idempotently; combined confirmation `Reflection saved · Checked in` + `Undo` when recorded, otherwise `Saved privately`. Check-in failure never rolls back the writing; archived habits are skipped; undo removes today's check-in only; deleting a writing keeps the activity date and check-in. The same check-in routing applies to reflection habits on Habit Detail.
- **Unified Ritual Home (`/ritual`):** Entered from the Today header `Ritual` pill (approved user detail: keep 3-tab `SbBottomNav`, no 4th tab); guarded route. Two clearly distinct sections — **Habits** and **Reflections** — with separate **Habit Streak** (`StreakEngine`, leading active habit current streak + active count + best) and **Reflection Streak** (`ReflectionStreakEngine`, weekly Mon–Sun weeks, current week open, no shields) counters, never summed or blended and with **no composite score**. Empty state shows `No habits yet`, `0 weeks`, and `Kept separate` note; loading skeleton and local read error with `Retry` are specified in the handoff.
- **Weekly Reset Card:** Reviews current habits (`N active habits` + ` · M reflection habit(s)` when present, or `No active habits yet`) and suggests one unread question from the cached/bundled pool — first `active` question by `sort_order ASC, id ASC` with no local `pulse_writings` row (including deleted). All-caught-up state shows `All caught up` with `Free write` / `My writings`. `/ritual` is local-first/offline-capable with no offline placeholder.

### Layer 2 — Slate Kinetic Platform Proposals

- Reuse Material 3 (`package:material_ui/material_ui.dart`), `SbSurfaceCard`, `SbHeroCard`, `SbStatusChip`, `SbShieldPill`, `SbInfoBanner`, `SbErrorBanner`, dual Light/Dark/System themes, tabular numerals, `>= 48x48dp` targets, unclipped at `2.0x` text scaling.
- Proposed new components/deltas (see `system-delta.md`): `SbHabitTypeSelector`, `SbReflectionHabitCard`, `SbRitualEntryPill`, `SbHabitStreakCounter`, `SbReflectionStreakCard`, `SbRitualHabitRow`, `SbWeeklyResetCard`, `SbRitualHabitsEmptyCard`, reflection-kind `SbCheckInButton`, and Habit Form / Today / Pulse editor integration deltas.
- **Accessibility delta (approved user detail):** Light body-size action/link text uses existing `brandOnPrimaryContainer` (`#8C2D04`, 7.86–8.43:1) instead of `brandPrimary` (`#E85426`, 3.67:1 on white) to meet WCAG AA `>= 4.5:1`; `brandPrimary` stays for fills and non-text accents. Dark links use `brandPrimary`.
- **Post-save confirmation delta (approved user detail):** show `Reflection saved · Checked in` + `Undo` only when at least one active reflection habit check-in was recorded; `Undo` removes today's check-in only (writing and activity date remain); otherwise keep `Saved privately`.

## Non-functional requirements and security

- Pure-Dart `ReflectionStreakEngine` boundary verified; zero change to encryption/privacy guarantees of spec **003**; idempotent check-in hook never duplicates rows or emits plaintext into habit tables/outbox.

## Approach and alternatives

Kept as a small, focused spec (**006**) because it alters the existing `habits` table (`habit_kind`) and protects a strict regression invariant (**D10** streak independence). Makes that invariant independently auditable and verifiable.

## Acceptance scenarios

- [ ] Existing v5/Slice 2 habits migrate to `habit_kind = 'standard'` with zero streak/badge/shield changes.
- [ ] Completing a new writing or extension records today's check-in for an active `reflection` habit (idempotent).
- [ ] Missing reflections for a full week while completing normal habits leaves habit streak and habit shields completely unchanged while only the reflection streak resets.
- [ ] `/ritual` displays Habit Streak and Reflection Streak as distinct counters with no composite score and suggests one unread question on weekly reset.
- [ ] One create or extension in each of 3 consecutive weeks gives a reflection streak of 3; a current week with no activity yet does not reset it.
- [ ] Deleting a writing leaves the reflection streak and today's check-in unchanged.
- [ ] After sign-in on a new device, the reflection streak matches the synced dates.
- [ ] A habit update from a client that omits `habit_kind` keeps a reflection habit as `reflection`.
- [ ] If the habit check-in fails, the writing is still saved.
- [ ] `anon` and other users cannot read activity dates; `delete-cloud-account` removes them.

## Open questions and decisions log

| Question | Decision | Status |
| --- | --- | --- |
| Metric separation | Strictly separate `StreakEngine` and `ReflectionStreakEngine`; zero composite score (D10). | `confirmed` |
| Spec isolation | Separate spec **006** to isolate the `habits` schema extension and D10 regression gate. | `confirmed` |
| Reflection cadence | Weekly (ADR 014). | `confirmed` |
| Activity history | Synced date-only log (ADR 014). | `confirmed` |
| Reflection habit count and kind | One offered in the app; kind immutable. | `assumed` |
| Deleted writings | Activity date and check-in are kept. | `assumed` |
| "Unread question" | First active question by `sort_order` with no local writing, including deleted ones. | `assumed` |

## Subtasks

> The spec must be `approved` before implementation. "003 S*n*" means a spec 003 subtask.

### Dependencies and parallelism
- **R5** (design) can start now.
- After R1: **R2**, **R3** and **R4** can run in parallel (R4 also needs 003 S9).
- R6 after R2, R3, R5 and 003 S11. R7 last.
- R1, R2 and R4 add SQL migrations; R4 also edits `claim_account_merge`. Merge these one at a time.

## Ordered subtasks

- [ ] **R1 — Freeze schema and contracts**
  - **Scope:** `habit_kind`, both activity tables with RLS, Drift migration, domain types, wire types, `ReflectionStreakEngine` signature and vectors.
  - **Touchpoints:** `lib/core/database/`, `lib/domain/pulse/`, `lib/domain/sync/`, `supabase/migrations/`, `test/fixtures/`
  - **Dependencies:** 003 S1, S5
  - **Review checkpoint:** `yes (schema, RLS and shared contracts)`
  - **Done check:** Unit: `build_runner`, `flutter analyze`, `flutter test` (populated migration keeps habits and pulse rows), `./supabase/tests/run.sh`. Black-box: anon and other-user reads return nothing; direct writes denied. UI: N/A.

- [ ] **R2 — `habit_kind` through repository and sync**
  - **Scope:** Create with kind, immutability, outbox payload, merge rules, pull apply, `sync_push`/`sync_pull`, claim merge keeps kind.
  - **Touchpoints:** `lib/features/habits/data/`, `lib/domain/sync/`, `lib/features/sync/data/pull_store.dart`, `supabase/migrations/`
  - **Dependencies:** R1
  - **Review checkpoint:** `yes (changes existing sync and merge behavior)`
  - **Done check:** Unit: codec default, merge and SQL parity, omitted field preserved. Black-box: all Slice 2 sync and claim tests pass. UI: N/A.

- [ ] **R3 — Activity recording, streak engine and check-in hook**
  - **Scope:** Record dates in the save transaction, engine, streak provider, check-in after save.
  - **Touchpoints:** `lib/domain/pulse/pulse_reflection_streak.dart`, `lib/features/pulse/{data,application}/`, `test/`
  - **Dependencies:** R1, 003 S4
  - **Review checkpoint:** `yes (atomic write path and streak independence)`
  - **Done check:** Unit: week boundaries, open current week, delete and draft record nothing, repeat save is idempotent, check-in failure keeps the writing, no cross-effect with habit streaks. Black-box: repository scenarios offline. UI: N/A.

- [ ] **R4 — Activity date cloud sync and account lifecycle**
  - **Scope:** `pulse_activity_sync`, client sync call, claim union, cloud deletion.
  - **Touchpoints:** `supabase/migrations/`, `supabase/functions/delete-cloud-account/`, `lib/features/sync/`, `lib/features/pulse/data/`
  - **Dependencies:** R1, 003 S6, S9
  - **Review checkpoint:** `yes (security definer, merge and deletion)`
  - **Done check:** Unit: SQL and Deno tests for union, replay, limits, claim, deletion. Black-box: new device restores dates. UI: N/A.

- [ ] **R5 — Penpot design handoff: habit type, ritual home, weekly reset**
  - **Scope:** Type choice, reflection habit card, `/ritual` sections and counters, reset card, empty states, Light and Dark.
  - **Touchpoints:** Penpot, `.open-factory/design/006-*/`
  - **Dependencies:** none
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit/Black-box: N/A. UI: design audit passes, PNG exports inspected, user approves.

- [ ] **R6 — Habit form, habit card and `/ritual` UI**
  - **Scope:** Type selector (create only), check-in opens editor, two sections, reset card, route and entry point.
  - **Touchpoints:** `lib/features/habits/presentation/`, `lib/features/pulse/presentation/`, `lib/core/router/app_router.dart`
  - **Dependencies:** R2, R3, R5 (approved), 003 S11
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: widget tests. Black-box: tap, write, both counters update. UI: separate counters, 2.0x text, 48dp targets, Light/Dark, disclosure guard.

- [ ] **R7 — End-to-end regression and docs**
  - **Scope:** Extend local E2E; check habit behavior is unchanged; update docs and domains.
  - **Touchpoints:** `scripts/e2e-local-stack.ts`, `README.md`, `.open-factory/domains/`
  - **Dependencies:** R4, R6
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: `flutter analyze`, `flutter test`, SQL and Deno suites. Black-box: `./scripts/run-local-e2e.sh`. UI: walkthrough against the local stack.

## Test plan

- **Unit / pure-Dart:** `ReflectionStreakEngine` independence, habit `habit_kind` codec default/round-trip.
- **Migration / sync tests:** Additive `habit_kind` migration on populated `habits` table; idempotent `checkInToday` trigger from editor.
- **Flutter widget / regression:** `/ritual` separate counters, weekly reset card, habit form type selector, `2.0x` text scaling, Light/Dark themes, regression test proving zero cross-impact between habit and reflection streaks.

## Documentation impact

- **Active domains:** `offline-core` (`habits.habit_kind`, `reflection_activity_days`, `ReflectionStreakEngine`, activity recording/check-in hook, providers, `/ritual` UI), `cloud-sync` (`pulse_activity_days`/`pulse_activity_sync`, immutable `habit_kind` sync/merge/claim, client activity sync + lifecycle triggers, claim union, cloud deletion), `design-system` (Penpot Slice 5 Ritual Home boards, implemented components, Light AA link delta).
- **Other docs:** `context.md` (schema v7/14 tables, Spec 006 complete), `README.md` (commands, routes, counts, tests/E2E), `test/fixtures/README.md` (Spec 006 fixtures/verification), approved design handoff bundle `.open-factory/design/006-reflection-habit-unified-ritual-home/`.

## Rollout and rollback

- Additive nullable/defaulted column (`habit_kind DEFAULT 'standard'`) and standalone `/ritual` route; rollback ignores `habit_kind` and hides `/ritual` with zero data loss.
