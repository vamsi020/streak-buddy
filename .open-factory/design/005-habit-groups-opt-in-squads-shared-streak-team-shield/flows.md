# Flows — 005-habit-groups-opt-in-squads-shared-streak-team-shield

> **Layer 1 — Universal UX & User Flows** (platform- and visual-token-neutral). Authored before `screens/*.md` and `system-delta.md`. Covers **G5 — Penpot design handoff: groups** for Habit Groups (opt-in squads, shared streak, team shield): create/join with habit choice, group overview, invite controls, relink, leave, and every required state in Light and Dark.
>
> **Design tier:** `handoff`. **Zero coupling to private reflections:** no reflection content, no reflection habit linking, no Pulse references anywhere in group UI copy.

## Actors

- **Group Creator / Owner (`anonymous_cloud` or `claimed`):** A user with cloud sync enabled who wants gentle accountability with 2–7 trusted friends around one shared habit cadence.
  - **Job-to-be-done:** Start a small habit-only squad without public feeds, chat, rankings, or risking their personal streak; invite friends with a revocable code.
  - **Success (observable):** Creates a group (name 1–48, shared habit title 1–60, `daily` or `weekly` with `weekly_target`), links one of their own linkable personal habits, receives an 8-character invite code, and can share/revoke it and pass ownership when leaving.
  - **Constraints:** Mobile-first; creating/managing requires a connection and cloud sync (anonymous cloud is enough); cannot see others' habit titles, IDs, or notes.
- **Joining Member (`anonymous_cloud` or `claimed`):** A user who received a 7-day invite code from a friend.
  - **Job-to-be-done:** Join with their own personal habit in as few steps as possible, knowing exactly what the group can and cannot see.
  - **Success (observable):** Enters a valid code, chooses one linkable personal habit, sees a plain privacy statement, joins, and lands on the group overview; their next check-in on that linked habit appears in the group after sync.
  - **Constraints:** Rate-limited to 10 join attempts per 10 minutes (`rate_limited`); a mid-period joiner is not required until the next period; no second check-in is ever requested.
- **Active Member (`owner` or `member`):** Any participant reviewing their shared streak and team shield pool.
  - **Job-to-be-done:** See whether everyone has checked in for the current open period, understand when a period becomes final, and manage only their own link and membership.
  - **Success (observable):** Overview shows the shared all-members streak and shield pool with tabular numerals, per-handle check-in dates (never titles, ranks, or chat), an explicit `Waiting for the day/week to end everywhere` state for open periods, and a calm, blame-free result once the period has ended in every time zone.
  - **Constraints:** Cached groups are viewable offline with a truthful last-update time; management requires connection + cloud sync; group results never write to personal habits, streaks, or shields.
- **Local-Only / Cloud-Sync-Off User:** A user who has not enabled cloud sync.
  - **Job-to-be-done:** Understand why groups cannot be created or joined yet without losing trust in their offline personal habits.
  - **Success (observable):** Sees a calm `Cloud sync is off` explanation with a real `Turn on cloud sync` action; personal habit tracking continues unchanged; no dead buttons.
- **Member With a Relink Needed:** A member whose linked personal habit was archived or deleted.
  - **Job-to-be-done:** Restore their group contribution without changing their personal habits or resetting the group unfairly.
  - **Success (observable):** Overview explains that their linked habit is no longer active and offers `Choose a habit`; they remain a required member until they relink, and past check-in dates stay.

**Shared invariants (spec 005 + ADR 015):**

- **Personal streaks are untouched:** no group outcome, missed period, shield use, group streak reset, relink, or leave ever writes to personal habits, check-ins, personal streaks, or personal shields.
- **One check-in, derived:** group check-ins are derived by a server trigger from check-ins on each member's linked personal habit (ADR 015). Undoing a personal check-in removes the group check-in. No separate group check-in button exists.
- **Privacy:** pseudonymous `display_handle` from the server profile only. Members see handles and group check-in dates. No habit title, habit ID, notes, private writing, or reflection content appears anywhere in group surfaces; `habit_group_links` are readable only by their owner.
- **Tone:** non-competitive, no rankings or ordinal positions, no leaderboards, no chat, no shame/loss-framed nudges, no blame for a missed period. Per-handle progress is listed in stable alphabetical handle order with no performance sorting.
- **Period finality:** each member uses their own local date. A daily or weekly (Mon–Sun) period is judged only once it has ended everywhere (12:00 UTC on the day after its last date). Until then the period is **open** and its status is `Waiting for the day to end everywhere` / `Waiting for the week to end everywhere`; late syncs can correct a derived streak/shield state.
- **Required members:** members who were active for the entire period (`joined_date` before its first date, not left by its last). Mid-period joiners count from the next period. A period with no required member is skipped.
- **Completion & shields:** daily needs a check-in from every required member; weekly needs `weekly_target` dates from each. Shields start at 1, cap at 3, and +1 after 7 consecutive completed daily or 2 consecutive completed weekly periods. A missed period uses one shield and keeps the streak without advancing it; with none left the streak resets to 0 (shown as `Start fresh`); either way the earning run restarts.
- **Derived state:** streak and shields are computed from history on each device, so late syncs can correct them. No stored streak value is displayed as authoritative if a newer pull changes it.
- **Size & invites:** 3–8 suggested, max 8 active members; 8-char Crockford Base32 owner-only revocable invite codes expiring after 7 days.
- **Ownership:** passes to the longest-standing active member when the owner leaves; an empty group is deleted.
- **Routes & navigation:** `/groups` and `/groups/:id`, both behind the Device-Loss Disclosure guard. No 4th `SbBottomNav` tab.

## Journeys

> Primary journeys first, in exact user order, followed by recovery paths and state transitions.

### 1. Create a Group (`/groups` → Create sheet/route)

1. From **Profile** (`/profile`) the user taps the **Habit Groups** entry card (or opens `/groups` directly) behind the Device-Loss Disclosure guard. `SbBottomNav` remains the three real tabs (`Today`, `Badges`, `Profile`).
2. `/groups` shows the privacy framing (**"Habit-only squads — Others see only your handle and the days you complete your linked habit."**), the list of cached groups (or empty state), and two actions: **Create a group** and **Join with a code**.
3. If cloud sync is off, the user sees the `Cloud sync is off` banner and **Turn on cloud sync** instead of actionable create/join controls; nothing is claimed as saved.
4. Tapping **Create a group** opens the create flow:
   - **Group name** (1–48), **Shared habit title** (1–60), **Frequency** (`Daily` / `Weekly`) and, for weekly, **Weekly target** (1–6 days; daily is fixed at 7 and shown read-only).
   - **CHOOSE YOUR LINKED HABIT** — a selectable list of the user's own linkable personal habits (own, synced, active, not a private writing/reflection habit). Each option shows habit icon, title, cadence, and a selection indicator; the shared habit title is descriptive and does **not** replace or reveal the user's personal habit title to others.
   - Plain privacy statement directly above the habit list: **"Others see only your handle and the days you complete your linked habit. They never see your habit's name or notes."**
   - Helper: **"Your personal streak and shields are never affected by the group."**
5. The user taps **Create group** (`>= 48dp`). A short inline progress state disables duplicate taps.
6. On success the app pushes `/groups/:id` and shows **"Group created"**. The group has one member (owner), an open current period, an active invite code (8-char code), and the owner's linked habit. A member joining mid-period is not required until the next period, so the overview explains **"Waiting for at least 3 members · Invite friends with your code"**.
7. Failure paths show calm inline error copy with the entered values preserved and **Retry** (see Recovery paths).

### 2. Join With an Invite Code (`/groups` → Join sheet/route)

1. From `/groups` tap **Join with a code**. The join flow asks for the **8-character invite code** (uppercase Crockford Base32, auto-uppercased, monospace, paste-friendly; no hyphens).
2. The user taps **Continue** to validate the code (connection + cloud sync required). Loading shows inline progress; no membership is claimed until the RPC succeeds.
3. On a valid code, the next step shows the group's **name**, **shared habit title**, **frequency / weekly target**, and current member count (`3 of 8 members`), plus the same **CHOOSE YOUR LINKED HABIT** selector and plain privacy statement as create. The user picks one of their own linkable personal habits.
   - If no linkable habit exists, the selector shows an empty card **"No habits you can link yet"** with body **"Create an active personal habit first, then come back to join."** and a **Create a habit** action; Join stays disabled with the reason stated.
4. The user taps **Join group**. On success the app pushes `/groups/:id` with **"You joined <Group name>"** and an explanation: **"You'll count from the next period. Checking in your linked habit adds your days automatically."**
5. Failure paths:
   - `invite_not_found` → **"We couldn't find that invite code. Check the 8 characters and try again."**
   - `invite_expired` (expired or revoked) → **"This invite code has expired or was revoked. Ask the group owner for a new one."**
   - `group_full` → **"This group already has 8 members. Ask the owner if they can make room."**
   - `habit_not_linkable` → **"That habit can't be linked to a group. Choose a different personal habit."**
   - `rate_limited` → **"Too many join attempts. Please wait a few minutes and try again."**
   - `not_member` (stale/removed membership) → **"You're no longer a member of this group."** with **Back to groups**.
   - Transient connection failure → **"Couldn't join right now. Your personal habits are unchanged."** + **Retry**; retry is safe/idempotent for already-active members.

### 3. Check In Through the Linked Habit (no group check-in button)

1. On **Today**, the user checks in their personal habit as usual (or undoes it).
2. The server projection trigger records or tombstones the group check-in date for active links on or after `joined_date`, using the member's local date.
3. After the next `groups_pull` / sync refresh, `/groups/:id` shows the member's handle as checked in for that date. No extra tap is requested inside the group, and no group result changes the personal streak or shield count.
4. If the projection trigger fails, personal sync still succeeds; the group check-in simply does not appear until a later successful pull, and no error is blamed on the user's personal habit.

### 4. Group Overview (`/groups/:id`)

1. Entry from a group card on `/groups`, from a create/join confirmation, or via deep link. Behind the Device-Loss Disclosure guard; no bottom-nav tab.
2. Header: Back, group name, compact metadata line (`Owner · 4 members · Daily` or `Member · 3 members · Weekly · 4-day target`). Owner actions **Invite** and **Edit** (owner-only) and overflow for **Leave group** are reachable from the header/action area (`>= 48dp`).
3. **Shared streak hero card** (`SbHeroCard`-style): eyebrow `SHARED STREAK`, large tabular value (`12 days` / `3 weeks`) with icon + text status chip (`On track`, `Shield used`, `Start fresh`, `Waiting for the day to end everywhere`), and a **Team shields** pill (`2 / 3 shields` + shield icon + text). A caption explains **"Shared streak and team shields are calculated for the whole group."** No personal streak or shield is shown or mixed in.
4. **Open period / progress card:** shows the current daily or Mon–Sun weekly period with plain outcome-first copy:
   - Daily open: **"Waiting for the day to end everywhere"** + **"Results are final after 12:00 UTC the next day."**
   - Weekly open: **"Waiting for the week to end everywhere"** + **"Results are final after 12:00 UTC the next day."**
   - Period result (final): **"Everyone completed the period"**, **"A team shield covered the missed period"**, or **"Start fresh"** — always with the matching icon + text chip and no blame, no named "culprit", no ranking.
   - Below, **"Current period · <date range>"** and a per-handle list in stable alphabetical order: handle, link/check state (`Checked in today` with check icon, `Not yet` with neutral clock icon, `Relink needed` with link icon), and for weekly a tabular `2 of 4 days` count. No ordinal ranks, percentages framed as scores, or sorted-by-performance ordering.
   - A neutral footer: **"Your personal streak is tracked separately and never changes here."**
5. **Your linked habit card:** shows only the viewer's own linked habit icon + title, cadence, `Change habit` action, and privacy note **"Other members don't see this habit's name — only your handle and the days you check in."** When relink is needed, this card becomes the `Relink needed` banner (Journey 6).
6. **Invite controls (owner only):** see Journey 5. Non-owners see a compact **"3–8 people suggested · max 8"** line with no invite code access.
7. **Leave group:** see Journey 7.
8. If cached offline, the whole overview is readable with a truthful **"Offline · showing cached details · Last updated …"** banner and management actions withheld with an explicit explanation (no dead buttons).

### 5. Invite Controls (Owner Only)

1. On `/groups/:id` the owner taps **Invite** (or the invite card shows inline when no active invite exists).
2. If an active invite exists, the card shows:
   - Eyebrow `INVITE CODE`, the 8-char Crockford Base32 code in monospace with tabular characters,
   - **Copy code** (`>= 48dp`, clipboard feedback **"Code copied"**),
   - **"Expires in 7 days"** (icon + text) and **Revoke** (`>= 48dp`),
   - Helper **"Anyone with this code can join until it expires or you revoke it. They choose their own habit to link."**
3. Tapping **Revoke** opens a confirmation sheet: **"Revoke this invite code?"** — **"The code stops working immediately. People who already joined stay in the group."** Actions: **Keep code** (cancel) and **Revoke code** (destructive style, `>= 48dp`).
4. After revoking (or when no active invite exists), the card offers **Create new invite code** (`>= 48dp`) with the 7-day expiry stated before generation.
5. Non-owners never see an invite code, Copy, Revoke, or Create action (`not_owner` enforced by RPC and UI).

### 6. Relink Needed

1. When a member's linked habit is archived or deleted, the server removes the active link while keeping the member required. On `/groups/:id`, a calm banner replaces the normal linked-habit card:
   - **Relink your habit** (icon + text),
   - **"The habit you linked is no longer active. You're still part of this group and your personal streak is untouched. Choose another habit so your check-ins count again."**
   - **Choose a habit** (`>= 48dp`) opens the same linkable-habit picker used in create/join.
2. Until relinking, the member's progress row shows `Relink needed` with icon + text; the current period may be judged from available check-ins (shield or `Start fresh`), with no blame directed at the member.
3. Selecting a new habit calls `set_habit_group_link`; past check-in dates stay unchanged, today's existing linked check-in is recorded, and the banner resolves to the normal linked-habit card. **"Habit updated · Past check-ins stay."**
4. A member with no linkable habit sees **"No habits you can link yet"** and **Create a habit**, with the relink banner still visible so the requirement is never hidden.

### 7. Leave Group

1. From `/groups/:id` the member taps **Leave group** (header overflow or bottom action, `>= 48dp`).
2. A confirmation sheet appears: **"Leave <Group name>?"**
   - Member body: **"Your personal habit, streak and shields stay exactly as they are. The group continues for the other members."**
   - Owner with other members: **"You're the owner. Ownership passes to <longest-standing handle>, the longest-standing member."** followed by the personal-streak reassurance.
   - Sole member: **"You're the only member. This group will be removed for everyone."** followed by the personal-streak reassurance.
   - Actions: **Stay** (cancel, default) and **Leave group** (destructive style, `>= 48dp`). No guilt or loss-framed wording.
3. On confirm, `leave_habit_group` ends membership; the app returns to `/groups` with **"You left <Group name> · Your personal streak is unchanged."** The user's cached group rows are cleared for that account. If the user later receives a new invite, rejoining adds a fresh membership row; old history stays with the group.
4. On failure (offline / `not_member`), no membership is claimed to have ended: show **"Couldn't leave right now. Try again when you're online."** + **Retry**, or **"You're no longer a member of this group."** and refresh `/groups`.

## Recovery paths

- **Cancellation / back:** Create, Join, Invite Revoke, Relink, and Leave sheets/pages dismiss without side effects; typed group name, title, and code are preserved only for the in-session form; dismissed destructive sheets leave membership and invites intact. Native back returns to `/groups` (or Profile entry).
- **Retry / transient failure:** Create/Join/Invite/Relink/Leave show inline progress and disable duplicate submission; retries reuse the same idempotent inputs. Join is a no-op for already-active members; link updates are idempotent. Entered values are never cleared on network failure.
- **Permission / auth denied:** `not_member` and `not_owner` show a plain explanation and return to `/groups`; no secrets or IDs are exposed. Group management cannot proceed without cloud sync (anonymous is sufficient); `Turn on cloud sync` leads to the existing cloud setup rather than a dead control.
- **Offline / degraded connectivity:** Cached `/groups` and `/groups/:id` remain readable with a truthful **"Offline · showing cached details · Last updated <time>"** banner. Create, Join, Invite generate/revoke, Change/relink habit, Edit, and Leave are withheld with the reason **"Available when you're back online and cloud sync is on"** (no interactive-looking dead buttons). Reconnecting triggers a fresh `groups_pull` and re-enables management automatically.
- **Cloud sync off:** `/groups` shows **"Cloud sync is off"** with **"Groups need optional anonymous cloud sync to create, join, or update. Your personal habits still work on this device."** and a real **Turn on cloud sync** action; cached group details stay viewable read-only.
- **Empty / first-run:** `/groups` empty state explains what a group is and offers **Create a group** and **Join with a code**; empty linkable-habit picker explains how to create a linkable habit; owner overview with fewer than 3 members explains the 3–8 suggested range and how to invite.
- **Overflow / long content:** 48-char group names and 60-char shared habit titles wrap without clipping; 8 handles at `2.0x` text scaling scroll vertically in one column; 8-char codes wrap never (monospace, tabular); error messages wrap; no horizontal scrolling.

## State transitions

| Trigger | From | To | Visible feedback |
| --- | --- | --- | --- |
| Tap Profile → Habit Groups | Profile / guarded deep link | `/groups` loading | Skeleton cards + `Loading your groups…` |
| Local cache resolves | loading | success (populated) or empty | Group cards or `No groups yet`; last-update time if offline |
| Local cache read fails | loading | error | `Couldn't load your groups` + `Retry` + `Your personal habits are untouched.` |
| Cloud sync off | success / empty | cloud-sync-off banner | `Cloud sync is off` + `Turn on cloud sync`; management withheld |
| Go offline with cached groups | success | offline cached | `Offline · showing cached details · Last updated …`; read-only |
| Create group success | create submitting | `/groups/:id` | `Group created`; open period + active invite code |
| Join success | join submitting | `/groups/:id` | `You joined <Group name>`; required from next period |
| Invite error (`invite_not_found`, `invite_expired`, `group_full`, `rate_limited`, `habit_not_linkable`) | join validating/submitting | inline error | Exact calm copy above; entered code/habit preserved |
| Personal check-in / undo syncs | overview open | overview refreshed | Handle's check-in date appears/disappears; shared streak derived from history |
| Period open (before 12:00 UTC next day) | any | waiting state | `Waiting for the day/week to end everywhere`; no premature result |
| Period final after 12:00 UTC | waiting | final result | `Everyone completed…`, `A team shield covered…`, or `Start fresh`; no blame |
| Linked habit archived/deleted | overview | relink needed | `Relink your habit` banner + `Choose a habit` |
| `set_habit_group_link` success | relink needed | linked | `Habit updated · Past check-ins stay.` |
| Owner revokes invite (confirmed) | invite active | no active invite | `Invite code revoked`; existing members stay |
| Leave confirmed (member) | overview | `/groups` | `You left <Group name> · Your personal streak is unchanged.` |
| Owner leaves with members | overview | `/groups` | Ownership passed to longest-standing member; personal streak unchanged |
| Owner leaves sole group | overview | `/groups` | Group deleted; personal streak unchanged |

## Copy and feedback rules

- Lead with the user-visible outcome, never with table/RPC names (`invite_not_found`, `groups_pull`) or raw UUIDs. Invite codes are the only machine-formatted string shown, in monospace with tabular figures.
- Use verb-first action labels: `Create a group`, `Join with a code`, `Create group`, `Join group`, `Copy code`, `Create new invite code`, `Revoke code`, `Choose a habit`, `Change habit`, `Leave group`, `Stay`, `Turn on cloud sync`, `Retry`.
- Pair destructive actions (`Revoke code`, `Leave group`) with an explicit consequence statement and confirmation sheet; never shame or threaten loss of personal progress.
- Feedback timing: instant pressed/selected state; inline progress for create/join/revoke/relink/leave (all network-bound); confirmation snackbar on return to `/groups` or `/groups/:id`; `liveRegion` announcements for loading, errors, and completion without spamming.
