# Screen — habit-card

> **Surface:** Today habit card for `habit_kind = reflection` on `/` (`TodayDashboardScreen`), plus the reflection check-in hand-off into `/pulse/write` and the completion/Undo feedback on return.
> **Entry points:** Today (`/`) is the authenticated/acknowledged root screen; reflection check-in opens `/pulse/write` (create mode). Extensions open via `/pulse/writings/:id` from `/pulse/writings`.
> **Behaves offline:** Yes — check-in, writing save, and activity recording are local-first; sync is deferred.

## Purpose

- **Actor:** Habit Owner reviewing today's habits on Today and checking in a reflection habit by writing.
- **Job:** Recognize a reflection habit among normal habits, open the private Pulse editor from its check-in control, and see that saving a new or extended writing checked in today — while keeping reflection and habit metrics distinct.
- **Observable success outcome:** Tapping the reflection check-in control opens the Pulse editor (no premature check-in); saving a create/extend returns to Today with the reflection card checked and the combined confirmation *"Reflection saved · Checked in"* + **Undo**. Standard habit cards retain their direct one-tap check-in behavior unchanged.

## Hierarchy and primary action

1. **Top App Bar / Header (Today):**
   - Date subline (`Sat, Dec 26`) and title **Today** (`Semantics(header: true)`).
   - Right actions: existing shield pill, **new `Ritual` entry pill** (`calendar` icon + `Ritual`, primary container/accent, `>= 48dp`) pushing `/ritual`, existing Badges icon, existing Profile avatar. The Ritual entry is a route affordance, not a bottom-nav tab.
2. **Today Hero + Week Strip:** Existing `SbHeroCard` streak summary (derived from active habits only); existing week strip with today marker. No composite reflection value is added to the hero.
3. **Habits section header:** **Habits** + existing **+ Add** (`/habits/new`).
4. **Reflection habit card (`SbReflectionHabitCard`, primary surface of this contract):**
   - **Card body (tap opens `/habits/:id`):** ocean pen icon box (`44x44`, `radii.iconBox`), title (<= 2 lines, wrap/ellipsis per existing card), status row with `SbStatusChip` (icon + text from `StreakEngine`) + habit streak value (`4 day streak` tabular numerals from `StreakEngine`) + `SbShieldPill` (if shown for the habit card), and helper line:
     - unchecked: **`Reflection · Write to check in`**
     - checked: **`Reflection · Checked in today`**
   - **Check-in control (primary action, physically separated `>= 12dp` from the card tap target):** `>= 48x48dp` circular button in reflection ocean treatment:
     - **unchecked:** ocean container fill + ocean border + **pen** icon; semantics **"Write a reflection to check in `<habit title>`"**; tapping pushes `/pulse/write` (create mode, free write). It does **not** record a check-in or activity date.
     - **checked (completed today):** ocean accent fill + **check** icon; semantics toggled **"Undo today's check-in for `<habit title>`"**; tapping calls existing undo check-in today (writes nothing to reflection activity, writing stays).
   - Card border uses reflection ocean hairline (`shieldBorder` equivalent token from `colors.habitAccent('ocean')`/shield tone) when reflection; no reflection streak value or weekly language appears on Today.
5. **Standard habit cards (`SbHabitCard`):** Render exactly as before, with direct one-tap check-in/undo, status chip, shield pill, and existing streak semantics. Never alter their behavior, height rules, or icon semantics.
6. **FAB (`New Habit`), `SbBottomNav` (3 tabs):** Unchanged; Ritual is accessed from the header pill.
7. **Editor hand-off & return (not a Today card visual, but the completion contract):**
   - Reflection check-in pushes `/pulse/write` (existing editor; privacy badge *"Only you can ever read this"*, quota, drafts, and Save/Delete unchanged).
   - On successful local create or extension, the app records today's local date in `reflection_activity_days` inside the save transaction and, **after commit**, calls `CheckInController.checkInToday` for every **active** reflection habit (idempotent; archived habits skipped).
   - On return to Today: when at least one active reflection check-in succeeded, the floating confirmation shows **`Reflection saved · Checked in`** with **`Undo`**; otherwise the existing **`Saved privately`** confirmation is shown. Check-in failure never rolls back the writing or activity date and never claims a check-in.
   - **Undo** (snackbar or tapping the checked control later) calls the same undo-as-any-check-in path; the writing and today's activity date remain, so the reflection streak is unchanged.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Today remains a single-column vertical `ListView` with `SafeArea`; reflection card spans content width; title wraps up to 2 lines; check-in target sits at trailing edge with `>= 12dp` gap from card text/tap area; FAB clearance (`spacing.fabClearance = 88`) preserved above bottom nav.
- **Medium (`600..839dp`) & Wide (`>= 840dp`):** Existing Today adaptive 2-column habit row layout (`maxWidth: 960dp`) applies; `SbReflectionHabitCard` uses the same card layout/growth rules as `SbHabitCard` in its column cell (no fixed heights); header `Ritual` pill and actions remain reachable.
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** single-pane push to editor on both; tablet keeps the centered/2-column adaptive layout.
  - **Touch targets and gestures:** check-in control, card body, `Ritual` pill, `+ Add`, FAB, bottom-nav tabs, snackbar **Undo** all `>= 48x48dp`; card tap target and check-in control separated by `>= 12dp`; no swipe/drag-only action.
  - **Safe areas:** `SafeArea` top/bottom; snackbar floats above bottom nav / FAB clearance without covering the card controls.
  - **Virtual keyboard:** N/A — Today has no text input; the editor handles keyboard insets per spec 003.
  - **Orientation:** portrait/landscape reflow; card text wraps; scroll position preserved on return where feasible.
  - **Scroll behavior:** existing single vertical list owner; FAB clearance keeps the last card clearable.
  - **Platform navigation:** card body → `/habits/:id`; check-in → `/pulse/write`; `Ritual` pill → `/ritual`; native back from editor returns to Today only when pushed from Today (or to prior route); routes guarded by Device-Loss Disclosure.
  - **Offline & permissions:** all actions local; no permissions requested; network unavailable never blocks check-in/writing; sync is deferred by existing pipelines.
- **Dynamic type:** card title/helper/status row wrap and grow at `TextScaler.linear(2.0)` without clipping; check-in control stays `>= 48dp` and does not overlap text; status chip + streak row moves to a wrapped second line if needed (use `Wrap`, never a fixed-height `Row`). Dates/streak numbers use tabular numerals.

## States

- **initial:** Today loads active habits; reflection habit card shows unchecked pen control, helper `Reflection · Write to check in`, current habit streak/status from `StreakEngine`; no reflection streak shown here; `Ritual` pill available.
- **loading:** Today uses existing `_TodayLoadingSkeleton` while local data resolves; on tapping reflection check-in, navigation push shows editor loading per spec 003; while a busy flag is set (during undo) the control disables and ignores repeat taps; writing save's own loading/spinner behavior is spec 003.
- **success:** After a saved create/extend, the reflection habit is checked in idempotently for today; on Today the card shows ocean check-filled control, helper `Reflection · Checked in today`, `Active` status when `StreakEngine` evaluates completed today, updated streak count; confirmation **`Reflection saved · Checked in`** + **Undo** appears (floating snackbar); activity date recorded; both habit streak and reflection streak reflect their independent updates.
- **empty:** If there are no active habits, Today's existing empty state (*"Start your first streak"*, **Create your first habit**) is shown unchanged; there is no separate reflection empty card (a reflection habit is a habit; creating one surfaces it in the list). If no reflection habit exists, Today simply shows no reflection card; check-ins are ordinary habits.
- **error:**
  - **Check-in hook failure after write:** writing saved, activity date recorded, habit remains unchecked; confirmation stays `Saved privately` (or calm `"Writing saved · check-in wasn't updated"` variant); never rolls back or claims check-in; user can retry via extension or another writing.
  - **Editor save failure:** existing spec 003 inline error inline banner preserves text; no activity/check-in recorded.
  - **Undo failure:** existing error snackbar *"Could not undo this check-in"*; card remains checked; no data loss.
  - **Local DB read error:** existing Today error banner *"Couldn't load your habits"* + **Retry**; no card rendered.
  - **Archived habit race:** existing *"This habit is no longer active"* snackbar + list refresh; archived habits are not checked in.
- **disabled:** While a check-in/undo request is busy, the check-in control disables (busy visual + `enabled: false` semantics) and ignores taps; archived or deleted habits are absent from the active list; no dead/interactive-looking controls; standard direct check-in behavior unchanged for standard habits.

## Component mapping

- **Reused project components and tokens:**
  - `TodayDashboardScreen`, `_StreakHeroCard`, `_WeekStrip`, `_HabitsSectionHeader`, `SbBottomNav`, `SbHabitCard`, `SbStatusChip`, `SbShieldPill`, `SbSurfaceCard`, `SbErrorBanner`, existing check-in/undo controller and snackbar style (floating snackbar theme; `inverseSurface` / `inversePrimary` colors).
  - `SbCheckInButton` geometry/border/semantics pattern; extended for reflection icon variation.
  - Tokens: `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `borderStrong`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `habitAccent('ocean')` (accent/container/onContainer/onAccent), `statusActive` palette, `textPrimary`, `textSecondary`, `spacing.*`, `spacing.touchMin`, `spacing.fabClearance`, `radii.card`/`iconBox`/`pill`, `AppTheme.tabularFigures`.
- **Proposed new components/deltas (provisional — see `system-delta.md`):**
  - **`SbReflectionHabitCard`** — **Deviation:** reflection-specific card rather than changing `SbHabitCard` behavior. **Rationale:** keeps standard one-tap check-in path untouched (spec non-goal), renders pen check-in/reflection helper line, and guarantees `>= 12dp` separation and `2.0x` wrapping.
  - **`SbCheckInButton` reflection mode** — **Reuse-with-delta:** optional pen icon unchecked + check icon checked + reflection semantics; same 48dp geometry.
  - **`SbRitualEntryPill`** — **Proposed new widget:** Today header `Ritual` entry (calendar icon + label) to reach `/ritual`.
  - **`PulseWritingEditorScreen` post-save hook** — **Reuse-with-delta:** after successful create/extend call reflection activity/check-in hook; confirmation copy variant; no encryption/quota changes.

## Interaction and accessibility

- **Focus:** Today order: header `Ritual` → Badges → Profile → hero content → week strip → `+ Add` → each habit card body → its trailing check-in control (standard direct; reflection opens editor) → FAB → bottom nav. Return focus after editor pop stays on the reflection check-in control or equivalent Today scroll position; a11y state announcement reflects checked-in confirmation.
- **Keyboard:** Tab/Shift+Tab traverses header pill, icons, section `+ Add`, habit card bodies, and check-in controls; `Enter`/`Space` activates; `Escape` not hijacked; full task completion (open editor, save, return, undo) without pointer where the platform keyboard/screen reader supports it.
- **Pointer/touch:** Card body and check-in control are separate hit targets with `>= 12dp` separation; pressed states via `InkWell`/`AnimatedContainer`; no hover-only affordance; check-in control `>= 48x48dp`; snackbar **Undo** padded to `>= 48dp`.
- **Labels/semantics:**
  - Reflection card body (merged): **"`<title>`, reflection habit, `<N> day(s)` streak, status `<status>`, `<N>` shield(s) remaining. Double tap to open details."** (if shield pill shown) — never includes reflection weeks.
  - Check-in control: **button**, `toggled` reflects completed-today state; unchecked label **"Write a reflection to check in `<title>`"**; checked **"Undo today's check-in for `<title>`"**.
  - `Ritual` entry pill: **button**, label **"Ritual home"** (or **"Open Ritual"**); tooltip matches.
  - Snackbar confirmation uses `liveRegion: true`; **Undo** is a distinct button with label **"Undo"**; do not announce the writing body or private reflection content anywhere on Today.
  - Standard habit card semantics unchanged; reflection and standard cards remain distinguishable by icon, verb (`Check in` vs `Write a reflection to check in`), and helper text — not color alone.
  - Loading/navigation state protects against double taps: check-in busy state disables and announces through the button's disabled semantics; no duplicate check-in rows.
- **Contrast:** Uses approved Slate Kinetic token pairs (see `system-delta.md`): reflection check button in Light is white check on `#0E7AA8` (4.81:1) and Dark is `#161920` check on `#4CC3F7` (8.76:1); status chips `>= 5.64:1`; helper/meta `textSecondary` on `surfaceCard` >= 6.66:1; header `Ritual` pill text/icon `onPrimaryContainer` on `primaryContainer` 7.45:1 Light / 11.91:1 Dark. Never color alone: icon changes pen→check, helper string changes, semantics toggles.
- **Reduced motion:** Check-in fill/scale transition (`140ms`, `0.94` check-in scale token) respects `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; haptics remain optional (`HapticFeedback.lightImpact` on successful check-in per Slice 1) and never carry meaning; snackbar appears instantly under reduced motion.

## Acceptance checks

- [ ] Reflection habit card renders ocean pen icon box, title, `Reflection · Write to check in`, status chip (icon+text), habit streak + shield pill, and a `48dp` pen check-in control separated from the card tap target by `>= 12dp`.
- [ ] Tapping the card body opens `/habits/:id`; tapping the pen check-in control pushes `/pulse/write` and does **not** create a check-in or activity date by itself.
- [ ] Saving a new writing or extension records today's activity date, checks in every active reflection habit idempotently, returns to Today with `Reflection · Checked in today` + ocean check control, and shows `Reflection saved · Checked in` + `Undo` when a check-in was recorded.
- [ ] If the reflection check-in fails after the writing saves, the writing and activity date remain, no check-in is claimed, and the habit stays unchecked; retrying via extension/writing is idempotent.
- [ ] Tapping the checked control or snackbar `Undo` removes today's check-in only; writing and activity date remain; reflection streak unchanged.
- [ ] Deleting a writing leaves the reflection streak and today's check-in unchanged; archived reflection habits are skipped for check-in.
- [ ] Standard habit cards keep direct one-tap check-in/undo, status chips, shield pills, and unchanged streak math.
- [ ] Today header `Ritual` pill is reachable, `>= 48dp`, opens `/ritual`, and bottom nav remains the three real tabs (`Today`, `Badges`, `Profile`).
- [ ] No composite/blended value appears on Today; card and controls are unclipped at `TextScaler.linear(2.0)` in Light and Dark; all targets `>= 48dp`; route guard applies.
