---
id: 005-habit-groups-opt-in-squads-shared-streak-team-shield
title: Habit Groups — Opt-In Squads, Shared Streak & Team Shield
status: done
created: 2026-12-29T23:47:11.245Z
updated: 2026-12-31T01:20:00.000Z
issue: 17
promotion:
  targets:
    - .open-factory/context.md
    - .open-factory/domains/cloud-sync.md
    - .open-factory/domains/offline-core.md
    - .open-factory/domains/design-system.md
    - .open-factory/decisions/015-group-check-ins-are-derived-from-a-linked-personal-habit.md
---

# Habit Groups — Opt-In Squads, Shared Streak & Team Shield

**Design tier:** handoff

> Part 3 of 4 for the Social Pulse program (Phase 4 of 6). **Zero schema or domain coupling to Pulse writings.** Reuses Slice 2/003 sync outbox conventions and can run in parallel with **spec 004**.

## Problem

Users want lightweight, low-pressure accountability with trusted friends without public feeds, competitive leaderboards, chat moderation burden, or exposing private reflections. Streak Buddy currently has only solo habits.

## Goals

- Opt-in habit-only squads (3–8 suggested, max 8) joined by 7-day revocable invite codes.
- Each member links a personal habit; checking it in counts for the group, and the group never breaks a personal streak.
- A shared all-members streak with a team shield pool.
- Membership-scoped access, and no reflection content anywhere.

## Non-goals

- Topic groups, topic channels, public discovery feeds, anonymous matching, or squad chat (D8).
- Global public rankings, shame/loss-framed nudges, or Realtime chat/leaderboards.
- Linking or exposing `pulse_writings`, `pulse_classifications`, or any reflection content in group surfaces.

## Data model and storage contract

- **Drift (next free version):** `habit_groups`, `habit_group_members`, `habit_group_checkins` (server cache), `habit_group_invites` (owner only), `habit_group_links` (own links). No new `sync_outbox` types.
- **Supabase (RLS on all, `REVOKE ALL` first, writes by RPC or trigger only):**
  - `habit_groups`: `id uuid PK`, `name` (1..48), `shared_habit_title` (1..60), `frequency` (`daily`|`weekly`), `weekly_target` (7 for daily, else 1..6), `max_members` (8), `created_at`, `updated_at`, `deleted_at`.
  - `habit_group_members`: `id uuid PK`, `group_id`, `user_id`, `display_handle`, `role` (`owner`|`member`), `joined_at`, `joined_date`, `left_at`, `left_date`; one active row per `(group_id, user_id)`. Rejoining adds a row.
  - `habit_group_links`: `(group_id, user_id) PK`, `habit_id`. Readable only by its owner.
  - `habit_group_checkins`: `(group_id, user_id, local_date) PK`, `updated_at`, `deleted_at`.
  - `habit_group_invites`: `code PK` (8-char Crockford Base32), `group_id`, `created_by`, `expires_at` (+7 days), `revoked_at`. Owner only.
  - `habit_group_join_attempts`: rate-limit counter, `service_role` only.
- Active members may read their group, its members and check-ins. No column or foreign key references Pulse tables. A personal habit's title, ID and notes are never visible to other members.
- **Pure Dart (`lib/domain/groups/`):** `group_models.dart`, `group_streak_engine.dart`.
- **Routes:** `/groups`, `/groups/:id`, behind the disclosure guard.

## Public contracts and boundaries

All RPCs are `authenticated`, `SECURITY DEFINER`, `SET search_path = ''`, and use the same device checks as `sync_push`. The display handle comes from the server profile, never the caller.

| RPC | Effect |
| --- | --- |
| `create_habit_group(key, name, title, frequency, target, habit_id, local_date)` | Creates the group, owner membership and link |
| `join_habit_group(key, code, habit_id, local_date)` | Adds member and link; no-op if already active |
| `set_habit_group_link(key, group_id, habit_id)` | Changes own link; past check-ins stay |
| `leave_habit_group(key, group_id, local_date)` | Ends membership, passes ownership or deletes an empty group |
| `update_habit_group(key, group_id, name, title)` | Owner only; frequency and target are immutable |
| `create_habit_group_invite` / `revoke_habit_group_invite` | Owner only |
| `groups_pull(key)` | Full snapshot of the caller's groups, members, check-ins and own links |

- **Errors:** `invite_not_found`, `invite_expired` (also revoked), `group_full`, `habit_not_linkable`, `not_member`, `not_owner`, `rate_limited` (over 10 join attempts per 10 minutes).
- **Linkable habit:** the caller's own, synced, active, and not a reflection habit (spec 006).
- **Check-in projection:** a trigger on `check_ins` upserts or tombstones group check-ins for active links, for dates on or after `joined_date`. Linking also records an existing check-in for today. A projection error must not fail the personal sync.
- **Account lifecycle:** claim moves memberships, links and check-ins (union if both accounts are members). Cloud deletion leaves every group and removes the caller's group rows.
- Creating, joining and managing need a connection and cloud sync (anonymous is enough). Cached groups are viewable offline.

## Behavioral invariants and state transitions

- **Personal streaks are untouched:** no group result ever writes to personal habits, check-ins, streaks or shields. Leaving or a group reset changes nothing personal.
- **Check-ins:** only the linked habit counts. Undo removes the group check-in.
- **Dates:** each member's local date. A period is judged once it has ended everywhere (12:00 UTC on the day after its last date). Until then it is open.
- **Required members:** those who were members for the whole period (`joined_date` before its first date, not left by its last). Joiners count from the next period. A period with no required member is skipped.
- **Completion:** daily needs a check-in from every required member; weekly (Monday–Sunday) needs `weekly_target` dates from each.
- **Shields:** start 1, cap 3, +1 per 7 completed daily or 2 completed weekly periods in a row. A missed period uses one (only when the current streak is > 0, matching the personal streak engine) and keeps the streak without advancing it; with none or a streak of 0, the streak resets to 0. Either way the earning run restarts.
- **Derived state:** streak and shields are computed from history on each device, so late syncs can correct them.
- **Ownership:** passes to the longest-standing active member; an empty group is deleted.
- **Unlinked member:** if the linked habit is archived or deleted, the member stays required and is prompted to link another.
- **Privacy:** members see only handles and group check-in dates. No reflection content anywhere.

## UX and interaction nuances

Design tier: handoff

> Two-layer handoff bundle: `.open-factory/design/005-habit-groups-opt-in-squads-shared-streak-team-shield/` (authored universal `flows.md` first, then `screens/*.md` contracts, `system-delta.md`, `README.md`, and Penpot Light/Dark boards). **User visually approved the simplified single-title header hierarchy, the /profile Habit Groups entry point, and the no-4th-bottom-nav proposal on 2026-12-30.**

### Layer 1 — Universal UX & User Flows
- **Create:** choose which personal habit counts (own, synced, active, non-reflection), with a plain statement that others see only your handle and the days you completed it; no second check-in (ADR 015).
- **Join (approved implementation adjustment):** a single final-action form accepts the invite code and linked personal habit together, then commits exactly once via `join_habit_group`. No pre-join server preview is shown because G6/G3 expose no invite-preview/read contract; existing frozen RPC errors remain the authoritative recovery path.
- **Group overview:** shared all-members streak, team shield pool (start 1, cap 3), today's or this week's progress by pseudonymous handle in stable alphabetical order (no rankings), owner invite controls, change linked habit, leave.
- **States:** cloud sync off, offline cached (with last update time), waiting for the day/week to end everywhere (final after 12:00 UTC next day), relink needed, empty, loading/error, and exact calm RPC error copy.
- **Tone:** non-competitive, no rankings, no blame for a missed period, no chat, zero reflection content, no Pulse references.

### Layer 2 — Slate Kinetic Platform Proposals
- Existing `Sb*` components, Light/Dark/System, `FontFeature.tabularFigures()` on shared streak/shields/counts, status never color-only, 48dp targets, 2.0x text scaling unclipped, WCAG AA.
- **Routes:** `/groups`, `/groups/:id` behind the Device-Loss Disclosure guard; approved `/profile` `Habit Groups` entry card; **no 4th `SbBottomNav` tab** (`Today`, `Badges`, `Profile` unchanged).
- Approved app-header simplification: one contextual title per pushed screen; no duplicated route title and no repeated micro-subtitle.
- **Penpot source:** file `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 6 — Habit Groups)` (`f4457407-fc3d-80df-8009-2d455c3018b7`); 5 board-scoped exports under the design bundle.

## Non-functional requirements and security

Membership-scoped RLS, RPC-only writes, rate-limited joins, pseudonymous handles only, no Pulse references. The projection trigger must not change Slice 2 sync results.

## Approach and alternatives

Group check-ins are derived on the server from a linked personal habit (ADR 015), so groups need no outbox types or merge rules. Kept separate from Pulse specs: no schema link to writings.

## Acceptance scenarios

- [ ] Owner creates a group and invite; 7 more join; a 9th gets `group_full`.
- [ ] Unknown code gives `invite_not_found`; expired or revoked gives `invite_expired`.
- [ ] Checking in the linked habit shows in the group after sync; undo removes it.
- [ ] In a 3-member group, all completing adds 1; one miss uses a shield; a miss with none resets the group streak.
- [ ] A group reset or leaving leaves every member's personal streak and shields unchanged.
- [ ] A day is not judged before 12:00 UTC the next day; a late sync corrects the streak.
- [ ] A member joining mid-period is not required until the next period.
- [ ] When the owner leaves or deletes cloud data, ownership passes to the oldest member.
- [ ] A failed projection does not fail personal sync.
- [ ] Non-members read nothing; members cannot read others' links or habits.
- [ ] Reflection habits cannot be linked, and no group data references writings.

## Open questions and decisions log

| Question | Decision | Status |
| --- | --- | --- |
| Group size & invites | 3–8 suggested (max 8), 7-day revocable 8-char Crockford Base32 invite code. | `confirmed` |
| Shared streak rule | All active members complete + shared team shield pool (start 1, max 3). | `confirmed` |
| Spec isolation | Separate spec **005** — zero coupling to Pulse writings/aggregates. | `confirmed` |
| Check-in source | Linked personal habit; group never affects personal streaks (ADR 015). | `confirmed` |
| Time zones | Each member's local date. | `confirmed` |
| Owner leaves | Passes to the longest-standing member. | `confirmed` |
| Cloud requirement | Cloud sync required; management needs a connection. | `assumed` |
| Joiners, shielded periods, relink, cloud deletion removes own history | As written in invariants and contracts. | `assumed` |

## Subtasks

> The spec must be `approved` before implementation. "003 S*n*" means a spec 003 subtask.

### Dependencies and parallelism
- **G5** (design) can start now.
- After G1: **G2** (streak engine) and **G3** (server RPCs) run in parallel.
- G3 → G4 → G6 (G6 also needs G2). G7 after G5 and G6. G8 last.
- Spec 006 also adds a Drift version and edits claim merge and cloud deletion. Merge those changes one at a time.

## Ordered subtasks

- [ ] **G1 — Freeze schema, RLS and contracts**
  - **Scope:** Server tables and RLS, Drift migration, models, RPC wire types, engine signature and vectors.
  - **Touchpoints:** `supabase/migrations/`, `lib/core/database/`, `lib/domain/groups/`, `test/fixtures/`
  - **Dependencies:** 003 S1, S6
  - **Review checkpoint:** `yes (schema, permissions and shared contracts)`
  - **Done check:** Unit: `build_runner`, `flutter analyze`, `flutter test` (populated migration), `./supabase/tests/run.sh`. Black-box: non-members read nothing; direct writes denied. UI: N/A.

- [ ] **G2 — Group streak and shield engine**
  - **Scope:** Pure-Dart evaluation from membership and check-in history.
  - **Touchpoints:** `lib/domain/groups/`, `test/domain/groups/`
  - **Dependencies:** G1
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: daily, weekly, joiners, leavers, shields, open periods, late data, domain boundary. Black-box: shared vectors. UI: N/A.

- [ ] **G3 — Group management and invite RPCs**
  - **Scope:** Create, join, link, leave with ownership transfer, update, invites, rate limit.
  - **Touchpoints:** `supabase/migrations/`, `supabase/tests/`
  - **Dependencies:** G1
  - **Review checkpoint:** `yes (security definer and concurrent joins)`
  - **Done check:** Unit: every error code, idempotent join, two concurrent joins for the last place. Black-box: real sessions. UI: N/A.

- [ ] **G4 — Check-in projection, pull and account lifecycle**
  - **Scope:** Trigger, `groups_pull`, claim merge, cloud deletion.
  - **Touchpoints:** `supabase/migrations/`, `supabase/functions/delete-cloud-account/`, tests
  - **Dependencies:** G3
  - **Review checkpoint:** `yes (trigger on personal sync path, merge and deletion)`
  - **Done check:** Unit: SQL and Deno tests for projection, undo, failure isolation, claim, deletion. Black-box: all Slice 2 tests pass. UI: N/A.

- [ ] **G5 — Penpot design handoff: groups**
  - **Scope:** Create/join with habit choice, overview, invite, leave, every state, Light and Dark.
  - **Touchpoints:** Penpot, `.open-factory/design/005-*/`
  - **Dependencies:** none
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit/Black-box: N/A. UI: design audit passes, PNG exports inspected, user approves.

- [ ] **G6 — Client data and controllers**
  - **Scope:** RPC gateway, pull cache, controllers, own status shown from the local linked check-in, cache cleared on sign-out or user switch.
  - **Touchpoints:** `lib/features/groups/{data,application}/`, `lib/features/sync/`
  - **Dependencies:** G2, G4
  - **Review checkpoint:** `yes (cached state across account changes)`
  - **Done check:** Unit: fake transport for errors, offline cache, user switch. Black-box: pull after check-in. UI: N/A.

- [ ] **G7 — Groups UI**
  - **Scope:** List, create, join, overview, relink, leave, routes and entry point.
  - **Touchpoints:** `lib/features/groups/presentation/`, `lib/core/router/app_router.dart`
  - **Dependencies:** G5 (approved), G6
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: widget tests per state. Black-box: create to check-in flow. UI: 2.0x text, 48dp targets, Light/Dark, disclosure guard.

- [ ] **G8 — End-to-end, isolation checks and docs**
  - **Scope:** Multi-user E2E, personal-streak and privacy regressions, docs and domains.
  - **Touchpoints:** `scripts/e2e-local-stack.ts`, `README.md`, `.open-factory/domains/`
  - **Dependencies:** G7
  - **Review checkpoint:** `batch-to-final`
  - **Done check:** Unit: `flutter analyze`, `flutter test`, SQL and Deno suites. Black-box: `./scripts/run-local-e2e.sh`. UI: two-account walkthrough.

## Test plan

- **Unit:** streak engine (required members, weekly target, shields, open periods, late data).
- **SQL/RLS:** isolation, RPC errors, projection and undo, projection failure, ownership transfer, claim, deletion, no Pulse references.
- **Deno:** cloud deletion.
- **E2E:** multi-user create, join, check in, shared streak; Slice 2 sync unchanged.
- **Widget:** each state, 2.0x text, 48dp targets, Light/Dark.

## Documentation impact

Promote to `cloud-sync` (tables, RPCs, trigger, lifecycle), `offline-core` (Drift tables, routes) and `design-system` (Groups boards). ADR 015.

## Rollout and rollback

- Completely decoupled additive tables and routes; rollback disables group UI/RPC without affecting habits, Slice 2 sync, or Social Pulse.
