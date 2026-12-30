# Flows — 006-reflection-habit-unified-ritual-home

> **Layer 1 — Universal UX & User Flows** (platform- and visual-token-neutral). Authored before `screens/*.md` and `system-delta.md`. Covers **R5 — Reflection Habit & Unified Ritual Home** (Part 4 of the Social Pulse program; Phase 6 of 6): habit type selection, reflection habit check-in via the private Pulse editor, idempotent reflection activity/check-in recording, Unified Ritual Home (`/ritual`), and the Weekly Reset Card.

## Actors

- **Habit Owner / Local-Only User (`local_only`):** Tracks daily/weekly habits offline on one device with no cloud account. Can create a `reflection` habit, check in by writing an encrypted reflection, and review habits and reflections separately on `/ritual`.
  - **Job-to-be-done:** Pair habits with a private reflection ritual without turning wellbeing into one composite score; see each streak on its own terms and get one gentle weekly prompt.
  - **Success (observable):** Can choose `Standard` or `Reflection` when creating a habit; the type is immutable on edit; tapping the reflection habit check-in opens the private editor; saving a new or extended writing checks in today; `/ritual` shows distinct **Habit Streak** and **Reflection Streak** counters and one suggested question.
  - **Constraints:** Mobile-first (iOS & Android), local-first/offline-capable, routes behind the Device-Loss Disclosure guard, no network required for `/ritual`, no plaintext reflection text in habit tables or sync outbox.
- **Reflection Writer (`local_only`, `anonymous_cloud`, or `claimed`):** Writes and extends encrypted reflections in the Pulse editor (spec 003).
  - **Job-to-be-done:** Write or extend a reflection without leaving the ritual flow; expect saving to count as today's reflection habit check-in and to preserve the reflection streak.
  - **Success (observable):** A successful local create or extension records today's local activity date and checks in every active reflection habit idempotently. Deleting a writing removes neither the activity date nor the check-in. Autosaved drafts, sync pulls, and re-encryption record nothing.
  - **Constraints:** Existing encryption, quota (`3` new writings per local Mon–Sun week), drafts, and Delete Confirmation behavior from spec 003 are unchanged. Extension never consumes quota and still counts for today's activity and check-in.
- **Existing / Upgraded User (migrated habits):** Existing habits migrate to `habit_kind = 'standard'` with no behavior, streak, badge, or shield change.
  - **Job-to-be-done:** Keep using standard habits exactly as before; opt into `Reflection` only when creating a new habit.
  - **Success (observable):** Standard habit cards, direct one-tap check-in, streaks, shields, and `/ritual` habit rows behave unchanged.
- **Multi-Device User (duplicate reflection habits):** Creates a reflection habit on two devices before sync.
  - **Job-to-be-done:** Keep writing and not lose check-ins when the two habits merge.
  - **Success (observable):** Both reflection habits are kept and both are checked in on save; `/ritual` lists both; the type remains `Reflection` even if an older client updates the habit without `habit_kind`.

**Shared invariants (D10 and ADR 014):**

- **Separate counters, never blended:** **Habit Streak** (existing deterministic `StreakEngine`, daily or ISO Mon–Sun weekly habit cadence with shields) and **Reflection Streak** (pure-Dart `ReflectionStreakEngine`, consecutive local Monday–Sunday weeks with at least one activity date, no shields) are displayed and computed independently. There is **no composite score, total streak, or cross-effect** anywhere in UI copy, labels, semantics, or ordering.
- **Reflection cadence:** one create or extend in a local Monday–Sunday week counts that week; the current week stays open until it ends (no premature reset); a missed reflection never touches habit streaks or shields; a missed habit never touches the reflection streak.
- **Activity date log:** `reflection_activity_days` / `pulse_activity_days` store local dates only — no text, writing ID, or topic. `pulse_activity_sync` unions dates; claim merges; cloud-account deletion removes server dates and keeps local ones.
- **Habit kind:** chosen at creation only (`standard` default; `reflection` optional) and immutable thereafter. The app offers one `Reflection` habit-type option; if two devices create one each, both are kept and checked in.
- **Check-in path:** a reflection habit's check-in control opens the private Pulse editor instead of toggling directly. After a successful writing save commits, the app calls `CheckInController.checkInToday` for every active reflection habit. Archived habits are skipped. A check-in failure never fails or rolls back the writing. Undo works as for any check-in.
- **Unread question:** the first **active** question ordered by `sort_order ASC, id ASC` in the cached/bundled `pulse_questions` pool that has **no local `pulse_writings` row** (including soft-deleted rows) with that `question_id`. Drafts do not mark a question read; deleting a writing does not free it again.
- **Local-first:** `/ritual`, the Habit Form, the check-in hand-off, and the Weekly Reset Card all work offline; the Weekly Reset question pool comes from the bundled/cached catalog. Only a local database read error blocks `/ritual`.
- **Privacy:** reflection habit type/streak metadata never contains plaintext reflection content; the editor keeps `"Only you can ever read this"` and AES-256-GCM guarantees from spec 003.

## Journeys

> Primary journeys first, in exact user order, followed by recovery paths and state transitions.

### 1. Create a Habit and Choose Its Type (`/habits/new`)
1. From **Today** (`/`) tap **New Habit** (FAB) or the empty-state **Create your first habit**; or from `/ritual` tap **+ Add habit** / **Create habit**. The app pushes `/habits/new`.
2. The form opens in create mode with **HABIT TYPE** as the first section (before Title). Two option cards are shown:
   - **Standard** — subtitle *"One-tap check-in on Today."* Selected by default.
   - **Reflection** — subtitle *"Check-ins open the private Pulse editor. Completing a writing checks in today."*
   - Helper beneath the options: *"Habit type can't be changed after creation."*
3. If the user selects **Reflection**, the option card takes the selected treatment (selected radio + border + primary container) and a calm privacy card appears/refreshes below the form's description section: **Private by design** — *"Reflection writings are encrypted on-device. Only you can ever read them."*
4. The user completes the existing fields (Title, Description, Icon, Accent color, Frequency) and taps **Create Habit**.
5. The app writes the habit (with `habit_kind`) atomically; the form navigates back with the existing confirmation *"Habit created"*. On Today and `/ritual`, the new reflection habit appears with its reflection treatment.

### 2. Edit a Habit — Habit Type Is Immutable (`/habits/:id/edit`)
1. From Habit Detail (`/habits/:id`) tap **Edit** → `/habits/:id/edit`.
2. After hydration, the **HABIT TYPE** section renders as a read-only locked card containing the current type:
   - icon box (ocean pen for `Reflection`; the chosen habit icon treatment for `Standard`),
   - type title **Standard** or **Reflection**,
   - same explanation subtitle as create mode,
   - trailing **Locked** pill with a lock icon (icon + text, never color alone).
   - Helper beneath the card: *"Habit type can't be changed after creation."*
3. For a reflection habit, a calm guidance card explains how check-ins work: **Check-ins happen when you write** — *"Creating or extending a writing checks in today. Deleting a writing keeps the check-in."*
4. The locked type card is not focusable as an editable control and has no toggle radio action. Title, Description, Icon, Accent color, Frequency, Save Changes, Archive, and Delete remain editable/usable as before.
5. Tapping **Save Changes** sends an update that does not alter `habit_kind`. The app shows *"Changes saved"* and returns to Habit Detail / Today.

### 3. Reflection Habit Card on Today & Check-in Opens the Private Editor
1. On **Today** (`/`), the user sees the active habit list. A **Reflection** habit uses the reflection habit card:
   - ocean pen icon box (44x44, `radii.iconBox`), title,
   - reflection helper line **"Reflection · Write to check in"** when not completed today (with icon+text status chip such as **Active / At risk / Protected / Start fresh** from `StreakEngine`, the habit streak value, and shield pill),
   - a separate `>= 48x48dp` circular check-in control at the trailing edge with a **pen** icon (not a check), separated from the card tap target by `>= 12dp`.
   - Standard habit cards are unchanged.
2. The user taps the **pen check-in control** (not the card body). The app pushes the private Pulse editor at `/pulse/write` in create mode (free write). It does **not** check in immediately. Tapping the card body still opens `/habits/:id`.
3. In the editor, the user writes a reflection and taps **Save writing** (or extends an existing writing later from `/pulse/writings/:id`).
4. On a successful local create/extend commit:
   - the writing is encrypted and saved; today's local date is inserted into `reflection_activity_days` in the same Drift transaction (no-op if present);
   - after the save commits, `CheckInController.checkInToday` is called for every **active** `reflection` habit (idempotent; archived habits skipped);
   - the editor returns to the previous route (Today) and shows the combined confirmation **"Reflection saved · Checked in"** with **Undo** when at least one active reflection habit check-in succeeded. When no reflection habit was active, or the check-in failed, the existing confirmation **"Saved privately"** is shown and no check-in is claimed.
5. Back on Today, the reflection card now shows:
   - check-mark circular control filled with the ocean reflection accent (semantics: toggles today's check-in off),
   - helper **"Reflection · Checked in today"** and `Active` status when the engine evaluates today completed,
   - updated habit streak (e.g., `5 day streak`).
6. **Checked-in interaction:** tapping the checked reflection control undoes today's check-in exactly like any habit (`"Undid today's check-in"` snackbar); the writing, the activity date, and the reflection streak remain untouched. Tapping **Undo** on the save confirmation does the same.
7. **Check-in failure:** if the writing saved but the check-in hook failed, the writing and activity date remain saved; the reflection habit stays unchecked; feedback must stay calm (*"Saved privately"* or *"Writing saved · check-in wasn't updated"*); never roll back, never claim check-in. The user can retry by extending an existing writing or writing again (either re-runs the idempotent hook for today).
8. **Extension:** saving an extension of an existing writing (`/pulse/writings/:id`) records today's activity date (no-op if present), counts for the current week, and checks in every active reflection habit for today.

### 4. Unified Ritual Home (`/ritual`)
1. **Entry:** on **Today**, the header includes a **Ritual** pill (`calendar` icon + **Ritual** label, `>= 48dp` target, primary container/accent). Tapping it pushes `/ritual`. Back returns to Today. `/ritual` is behind the Device-Loss Disclosure redirect guard and has no bottom navigation tab (the existing three-tab `SbBottomNav` is unchanged).
2. The screen title is **Ritual** with subline **"Habits and reflections, tracked separately."**
3. The **Weekly Reset Card** renders at the top (see Journey 5).
4. **Habits section (distinct Habit Streak counter):**
   - Section header **Habits** with **+ Add habit** action → `/habits/new`.
   - **Habit Streak counter card** (`HABIT STREAK`): shows the leading active habit's current streak value (e.g., `8 days` or `3 weeks`) using `StreakEngine` only; trailing meta shows the active habit count (`3 active habits`) and best habit streak (`Best 21 days`). It never includes reflection weeks.
   - Compact **habit rows** for each active habit (including reflection habits): icon box, title, meta line, `SbStatusChip` (icon + text), trailing chevron. Reflection habit rows show ocean pen icon and meta **"Reflection habit · 4 day streak"**; standard daily rows show **"Daily · 8 day streak"**; weekly rows **"Weekly · 3 week streak"**. Tapping a row opens `/habits/:id`. `/ritual` rows do not host a second check-in control.
   - If there are no active habits, an empty card replaces the counter/rows: **"No habits yet"** — *"Create a habit or add a reflection habit to get started."* with an outlined **Create habit** button (`/habits/new`).
5. **Reflections section (distinct Reflection Streak counter):**
   - Section header **Reflections** with **My writings** action → `/pulse/writings`.
   - **Reflection Streak card** (`REFLECTION STREAK`): shows the weekly count from `ReflectionStreakEngine` as `N weeks` (`1 week` singular; `0 weeks` at start), period context `MON–SUN`, note `No shields`, a helper line, and a week-status pill:
     - when the current week already has an activity date: `This week counted` (active check-circle palette);
     - when the current week has no activity yet and streak >= 1: `This week open` (protected palette) with helper *"Write once by Sunday to keep it going."*;
     - when streak is 0 and the current week has no activity: `This week open` with helper *"Write once this week to start your streak."*;
     - when the current week is counted (streak >= 1): helper *"One writing each Mon–Sun week keeps it going."*
   - A **Free write** link/button in the card opens `/pulse/write`.
   - The reflection counter is never added to, subtracted from, or compared with the Habit Streak counter. No composite score or combined total is rendered.
6. **Empty `/ritual` state:** both sections show their empty/zero treatments; the Weekly Reset Card still proposes an unread question from the cached pool; a calm note at the bottom reads **Kept separate** — *"Your habit streaks and reflection streak are never combined."*
7. Tapping any row/CTA follows the route above; native back returns to Today; scroll position is preserved when returning from a habit detail.

### 5. Weekly Reset Card (`/ritual`)
1. The card is **Weekly reset** (`MON–SUN`), always part of `/ritual` once data loads. It is not a blocking modal and never auto-marks a question as read.
2. **Habit review line:** summarizes current habits before the prompt:
   - `N active habits` (singular/plural);
   - when at least one reflection habit exists, append ` · M reflection habit` / ` · M reflection habits`;
   - when no active habits exist: *"No active habits yet"*.
3. **Suggestion state (an unread question exists):**
   - Eyebrow row: **SUGGESTED QUESTION** on the left; family · topic label (e.g., `Self-reflection · Mindfulness`) on the right.
   - Nested prompt box shows the question prompt verbatim.
   - Primary button **Write about this** opens `/pulse/write?questionId=<id>` (editor create mode with question header).
   - Secondary text button **All questions** opens `/pulse/questions` (existing question browser).
4. **All-caught-up state (no unread question, or no active question in the pool):**
   - Eyebrow row: **WEEKLY RESET** on the left; **Question pool** on the right.
   - Nested box shows a check-circle icon, **All caught up**, and copy *"You've answered every question in the pool. Free write to keep your streak going."*
   - Primary **Free write** opens `/pulse/write`; secondary **My writings** opens `/pulse/writings` (extending an existing writing counts and is always available even when new-writing quota is full).
5. **Selection determinism:** compute first active question (`active == true`) ordered by `sort_order ASC, id ASC` where no local `pulse_writings` row (`deleted_at IS NULL` or not) has `question_id = q.id`. Questions and topics come from the cached `pulse_questions` / bundled catalog, so this works offline. Drafts (`pulse_drafts`) never mark questions read.
6. Saving a create or extension for the suggested question removes it from availability on the next evaluation; deleting that writing does **not** make it unread again.

## Recovery paths

- **Cancellation / back:**
  - Habit Form create/edit back with unsaved edits prompts the existing *"Discard changes?"* dialog (**Keep editing** / **Discard**); clean form pops immediately.
  - `/ritual` back returns to Today.
  - Leaving the Pulse editor without saving autosaves an encrypted draft (spec 003) and records **no** activity date and **no** check-in.
  - Canceling a delete confirmation in the editor leaves writing, activity date, and check-in untouched.
- **Undo semantics:**
  - Today check-in undo (control tap or snackbar **Undo**) removes today's habit check-in only. The writing and activity date remain; reflection streak remains.
  - Deleting a writing leaves both the activity date and the reflection habit check-in in place (spec invariant). The question stays answered.
  - Archiving a reflection habit skips it for future check-ins and excludes it from active counts; existing check-ins/dates remain for history; restoring it re-includes it in active lists and future check-ins.
- **Retry / transient failure:**
  - Writing save errors use existing spec 003 behavior (preserve text, inline retry).
  - Reflection check-in failure after a saved writing is non-destructive: writing/activity stay saved; no check-in claimed; extend or write again to retry idempotently.
  - `/ritual` local read error shows a retryable error card (`Retry`) and reassurance that local data is unchanged; acting on it is idempotent.
- **Offline / degraded connectivity:** all surfaces in this spec are local-first. `/ritual` does **not** show an offline placeholder and never requires cloud auth; the Weekly Reset question pool is cached/bundled; the habit form and editor are local. `habit_kind` and activity dates sync later through existing `sync_push` / `pulse_activity_sync`; failures to sync are handled by existing sync surfaces and never block the local ritual/check-in.
- **Empty / first-run:**
  - No habits: Habits section empty card with **Create habit**; Habit Streak counter omitted (no fake `0 days`).
  - No reflections: Reflection Streak `0 weeks` + **This week open** + *"Write once this week to start your streak."* + **Free write**.
  - No unread question: Weekly Reset all-caught-up actions. If the cached pool happens to have no active questions, the same all-caught-up actions render (Free write / My writings) without an empty-prompt box.
- **Overflow / long content:** long habit titles wrap up to 2 lines on cards and rows (never fixed-height); prompts wrap 2–3 lines inside the nested box; button groups wrap/stack at `2.0x` text scaling and long localized labels (+30–40% expansion); counts never truncate; `FontFeature.tabularFigures()` avoids jitter.
- **Duplicate reflection habits (multi-device):** both are kept; both are checked in on save; both appear as habit rows and count toward active habits; type remains immutable; one device updating with a client that omits `habit_kind` keeps `reflection`.
- **Auth / Device-Loss Disclosure guard:** all app routes (`/`, `/ritual`, `/habits/new`, `/habits/:id/edit`, `/pulse/*`) remain behind the existing GoRouter redirect guard. No credential prompts or cloud auth are introduced by `/ritual`.
- **Habit not found / archived race:** opening edit for a deleted habit shows the existing not-found error with **Back to Today**; check-in on a no-longer-active habit reports *"This habit is no longer active"* and refreshes lists (existing behavior).

## Exact Copy Rules

| Context | Exact copy |
| --- | --- |
| Habit Form section eyebrow | `HABIT TYPE` |
| Type option titles | `Standard` · `Reflection` |
| Standard explanation | `One-tap check-in on Today.` |
| Reflection explanation | `Check-ins open the private Pulse editor. Completing a writing checks in today.` |
| Type immutable helper (create + edit) | `Habit type can't be changed after creation.` |
| Edit locked pill | `Locked` |
| Create privacy card | Title `Private by design` · Body `Reflection writings are encrypted on-device. Only you can ever read them.` |
| Edit guidance card | Title `Check-ins happen when you write` · Body `Creating or extending a writing checks in today. Deleting a writing keeps the check-in.` |
| Form primary buttons | `Create Habit` (create) · `Save Changes` (edit) |
| Today header entry | `Ritual` |
| Today reflection helper | `Reflection · Write to check in` · `Reflection · Checked in today` |
| Today check-in semantics | `Write a reflection to check in <habit title>` (unchecked) · `Undo today's check-in for <habit title>` (checked) |
| Post-save confirmation | `Reflection saved · Checked in` + `Undo` (check-in recorded) · `Saved privately` (no active reflection habit or check-in failed) |
| Ritual title / subline | `Ritual` · `Habits and reflections, tracked separately.` |
| Weekly reset card | Title `Weekly reset` · Period `MON–SUN` · Suggestion eyebrow `SUGGESTED QUESTION` · Caught-up eyebrow `WEEKLY RESET` / `Question pool` |
| Weekly reset actions | `Write about this` · `All questions` · `Free write` · `My writings` |
| All-caught-up block | Title `All caught up` · Body `You've answered every question in the pool. Free write to keep your streak going.` |
| Habit review line | `<N> active habit(s)` + ` · <M> reflection habit(s)` when M > 0; `No active habits yet` when N = 0 |
| Sections | `Habits` · `Reflections` |
| Section actions | `+ Add habit` · `My writings` · `Free write` |
| Counter labels | `HABIT STREAK` · `REFLECTION STREAK` |
| Habit counter meta | `<N> active habit(s)` · `Best <N> day(s)` / `Best <N> week(s)` |
| Reflection counter meta | `MON–SUN` · `No shields` |
| Reflection week pills | `This week counted` · `This week open` |
| Reflection helper lines | `One writing each Mon–Sun week keeps it going.` · `Write once by Sunday to keep it going.` · `Write once this week to start your streak.` |
| Empty habits card | Title `No habits yet` · Body `Create a habit or add a reflection habit to get started.` · Button `Create habit` |
| Empty/separate note | Title `Kept separate` · Body `Your habit streaks and reflection streak are never combined.` |
| Loading caption | `Loading your ritual…` |
| Load error card | Title `Couldn't load your ritual` · Body `There was a problem reading your local habits and reflections. Nothing was changed — please try again.` · Button `Retry` · Reassurance `Your data is still on this device — nothing was changed.` |

**Grammar rules:**

- Weekly reflection value: `0 weeks`, `1 week`, `N weeks`; habit unit follows the leading habit frequency: `1 day`, `N days`, `1 week`, `N weeks`.
- `1 active habit` / `N active habits`; `1 reflection habit` / `N reflection habits`; `Best 1 day` / `Best N days`, `Best 1 week` / `Best N weeks`.
- Never render `score`, `total`, `combined streak`, `overall`, or any single number blending habit and reflection metrics.
- Never claim a check-in or save that did not commit; never show plaintext reflection content outside the editor; never show `0` for a missing/failed counter (empty habits omits the counter; reflection starts at `0 weeks` because zero weeks is a real weekly streak).

## State Transitions

| Surface | From State | Action / Event | To State | Visible Feedback |
| --- | --- | --- | --- | --- |
| Habit Form (create) | `initial` (Standard selected) | Select `Reflection` option | `reflection_selected` | Card takes selected radio/border; privacy callout visible; selection exposed via `selected` semantics. |
| Habit Form (create) | Any | Tap `Create Habit` | `submitting` → `success` / `error` | Inputs disable + button spinner; on success pop + `Habit created`; on error inline field/banner + focus to first invalid field. |
| Habit Form (edit) | `loading` | Habit hydrated | `locked_type_ready` | HABIT TYPE read-only locked card + `Locked` pill + immutable helper; fields populate. |
| Habit Form (edit) | `locked_type_ready` | Tap `Save Changes` | `submitting` → `success` | `habit_kind` omitted/unchanged; `Changes saved`; pop. |
| Today (`/`) | Reflection habit unchecked | Tap reflection pen check-in control | Route push `/pulse/write` | Editor opens in create mode; no check-in/date yet; Today remains unchanged until save. |
| Pulse Editor | Writing text saved (`create` or `extend`) | Local commit succeeds | `saved` + `activity_date` inserted | Editor returns to origin; `Reflection saved · Checked in` + `Undo` when an active reflection check-in succeeded; `Saved privately` otherwise. |
| Pulse Editor | Writing saved, check-in hook fails | Commit returns | `saved` (check-in unchanged) | Writing & activity date remain; no undo check-in claim; habit stays unchecked. |
| Today (`/`) | Reflection habit unchecked | Return from editor after successful check-in | `checked_in` | Card shows ocean check fill, `Reflection · Checked in today`, `Active` (if engine agrees), updated habit streak. |
| Today (`/`) | Reflection habit checked in | Tap checked control or snackbar `Undo` | `unchecked` | Snackbar `Undid today's check-in`; today's check-in removed; writing and activity date remain; reflection streak unchanged. |
| Pulse Editor / My Writings | Writing exists | Confirm Delete | `deleted` (metadata soft-delete) | Activity date and check-in remain; question remains answered; reflection streak unchanged. |
| `/ritual` | `initial` | Mount local data reads | `loading` | Skeleton card/rows + `Loading your ritual…`; no fake numbers. |
| `/ritual` | `loading` | Local reads succeed, unread question exists | `success_suggestion` | Separate Habit Streak + Reflection Streak; Weekly Reset suggestion card. |
| `/ritual` | `loading` | Local reads succeed, no unread question | `success_caught_up` | Separate counters; Weekly Reset all-caught-up actions (`Free write` / `My writings`). |
| `/ritual` | `loading` | Local reads fail | `error` | `Couldn't load your ritual` card + `Retry` + reassurance; no sections/reset card staged; no fake data. |
| `/ritual` | `success_*` | Tap `Write about this` / `Free write` / habit row | Route push | `/pulse/write?questionId=<id>` / `/pulse/write` / `/habits/:id`; returning re-evaluates counters and suggestion. |
| Weekly Reset | `suggestion` | Save the suggested question (create) or delete it | `caught_up` / remains `suggestion` with next unread | Next open of `/ritual` suggests next unread by `sort_order`; deleted question stays answered. |
| Reflection Streak | `week_open` with streak >= 1 | Save a create or extension in the current week | `week_counted` | Value preserved; pill changes `This week open` → `This week counted`; helper switches to weekly line. |
| Reflection Streak | `week_counted` | A full Mon–Sun week elapses with no activity | streak decreases by 1 (or `0 weeks`) | Re-evaluated on local date rollover; current week remains open. |
| Reflection Streak | Any | Missed reflection week while habits continue | Habit Streak / shields unchanged | Habit Streak counter and habit rows unchanged; only Reflection Streak reflects the weekly gap. |
| Habit Form / Today / `/ritual` | Unacknowledged disclosure | Any route entry | Redirect `/onboarding` | Existing GoRouter guard; no ritual data reachable before acknowledgement. |
