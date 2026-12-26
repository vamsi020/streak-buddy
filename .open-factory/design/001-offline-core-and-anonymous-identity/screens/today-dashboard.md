# Screen — today-dashboard

## Purpose
- **Actor:** Returning Daily Tracker (or First-Time User immediately after onboarding).
- **Job:** See all active habits for today's local date, log daily check-ins in a single tap, understand streak/shield/weekly progress at a glance, undo accidental taps, or jump into creating/inspecting habits.
- **Entry point:** Default root route `/` after onboarding disclosure is acknowledged.
- **Observable success outcome:** User taps a habit's check-in button and sees immediate (`< 16 ms`) completion feedback, updated streak & weekly `X/Y` counters, and non-blocking `"Add note"` / `"Undo"` affordances.

## Hierarchy and primary action
1. **Top App Bar / Header:**
   - Left: Greeting/title (**"Today"**) with today's formatted local calendar date subtitle (e.g., *"Sat, Dec 26"*).
   - Right: Two clearly labeled icon buttons (`>= 48x48dp` targets) for **Badges** (`/badges`) and **Profile** (`/profile`), plus optional compact summary pill on medium/wide viewports.
2. **Active Habits List (Primary Content):** Ordered by `created_at ASC` per `HabitRepository.watchActiveHabits()`. Each habit card prioritizes:
   - Leading: Accent-tinted habit icon badge (`icon_key` + `color_key` container).
   - Center: Habit **Title** (up to 60 chars, max 2 lines with ellipsis), **Streak metric** (`currentStreak` + unit `day`/`days` or `week`/`weeks`), **StreakStatus badge** (icon + label: `Active`, `At risk`, `Protected`, or `Start fresh`), **Shield pill** (`shieldsRemaining` shield icon + count `0..3`), and for `weekly` habits, a compact **Weekly progress** row (`X / Y days this week` + thin progress bar).
   - Trailing: Dedicated **One-Tap Check-In Button** (`>= 48x48dp` touch target, clearly separated from card tap area).
3. **Primary action:**
   - Per-card: One-tap **Check-In** toggle button.
   - Screen-level: **"New Habit"** Floating Action Button (FAB) on compact/medium, or prominent header/FAB button on wide viewports, routing to `/habits/new`.
4. **Secondary actions:**
   - Tapping a habit card body navigates to `/habits/:id`.
   - Post-check-in transient snackbar provides **"Add note"** (opens quick note bottom sheet for `todayLocalDate`) and **"Undo"** (`undoCheckInToday`).
   - Empty state displays secondary **"View archived habits"** link if `archivedHabits.isNotEmpty`.
5. **Destructive actions:** None directly on `/` (archive and delete live inside `/habits/:id/edit`).

## Responsive and platform behavior
- **Compact (Mobile Phone, `< 600dp`):** Single-column vertical `ListView` (`16dp` horizontal padding, `12dp` gap between cards), bottom padding `88dp` so the last card scrolls cleanly above the **"New Habit"** FAB.
- **Medium (Tablet / Small Landscape, `600dp..839dp`):** Two-column adaptive grid (`maxCrossAxisExtent: 420dp`, `16dp` gutters) or centered single column (`maxWidth: 680dp`) with consistent card heights and comfortable thumb/pointer spacing.
- **Wide (Large Tablet Landscape, `>= 840dp`):** Constrained two-column grid (`maxWidth: 960dp`) centered on canvas with persistent top navigation actions for Today, Badges, and Profile.
- **Touch targets and gestures:** Every check-in button, header icon button, and FAB meets `>= 48x48dp` with `>= 12dp` separation between card body tap and trailing check-in toggle; all actions are directly tappable with no swipe-only gestures.
- **Safe areas:** Respect top status bar and bottom gesture bar; FAB sits above bottom safe area inset.
- **Virtual keyboard:** When the quick **"Add note"** bottom sheet opens, `isScrollControlled: true` + `MediaQuery.viewInsets.bottom` pushes the sheet cleanly above the keyboard so the note field, `0/280` counter, and **Save** button remain visible.
- **Orientation:** Preserves scroll position and active sheet input across portrait/landscape rotation.
- **Scroll behavior:** Single vertical scroll container (`CustomScrollView` / `ListView.builder`) with pinned or clean-scrolling app bar; no nested vertical scrollers.
- **Platform navigation:** Root destination of GoRouter (`/`). Tapping Badges (`/badges`), Profile (`/profile`), New Habit (`/habits/new`), or Habit Detail (`/habits/:id`) pushes onto the navigation stack with native iOS swipe-back and Android predictive back support.
- **Offline & permissions:** Fully local reactive Drift streams; zero network dependency.

## States
- **initial:** Displays top header with today's local date and 3 card-shaped skeleton placeholders while `watchActiveHabits()` and streak snapshots emit their first event.
- **loading:** Brief skeleton shimmer (or static subtle surface blocks under reduced motion) on initial DB stream attach; individual check-in taps update optimistically/reactively within 1 frame without replacing the whole list with a spinner.
- **success:** Active habits list renders with live `StreakSnapshot` data. Tapping check-in toggles completion immediately, updates streak & weekly `X/Y` counters, fires light haptic feedback, and shows a dismissible snackbar (*"Checked in: <Title>"* + **"Add note"** + **"Undo"**). If a milestone badge unlocks, displays a concise celebratory banner/snackbar (*"Badge unlocked: <Badge Name>"* with **"View"** -> `/badges`).
- **empty:** When `activeHabits.isEmpty`, renders a centered zero-state card with an inviting illustration/icon, heading (*"Start your first streak"*), concise subtitle (*"Track daily routines or flexible weekly habits with built-in rest days and shields."*), primary **"Create your first habit"** filled button, and—only if `archivedHabits.isNotEmpty`—a text button **"View archived habits"** linking to `/profile`.
- **error:** If the Drift stream emits an error, replaces the list with a recoverable error view (*"Couldn't load your habits"* + **"Retry"** button that invalidates the stream provider). If a check-in mutation throws `HabitStateException('habit_not_active')`, shows a snackbar (*"This habit is no longer active"*) and refreshes.
- **disabled:** While a specific habit's check-in transaction is in flight (rare/sub-frame), ignore duplicate taps on that card's check-in control (`checkInToday` is also idempotent at the repository layer).

## Component mapping
- **Existing project components and tokens reused:** Greenfield repository (`.open-factory/domains/design-system.md` not yet created); reuses standard Flutter Material 3 components (`Scaffold`, `AppBar`, `FloatingActionButton.extended`, `IconButton`, `LinearProgressIndicator`, `ModalBottomSheet`, `SnackBar`) and standard M3 `ColorScheme` / `TextTheme` slots.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbSurfaceCard` + `SbHabitCard` + `SbCheckInButton` — *Deviation rationale:* Standard M3 `ListTile` / `CheckboxListTile` conflates row tap with toggle tap and lacks structured slots for tabular streak counts, weekly `X/Y` progress, and shield pills; separating card navigation from the `>= 48x48dp` `SbCheckInButton` prevents accidental navigation or missed check-ins.
  - `SbStatusChip`, `SbShieldPill`, `SbNoteBottomSheet`, `SbEmptyState`, `SbErrorState` — *Deviation rationale:* Reusable domain primitives needed across `/`, `/habits/:id`, and `/profile` to enforce non-color status indicators and consistent zero/error recovery.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - Semantic tokens (`surfaceCanvas`, `surfaceCard`, `borderHairline`, `brandPrimary`), 6 allowlisted habit accent `color_key` token triplets (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`), 4 `StreakStatus` token pairs (`active`, `atRisk`, `protected`, `broken`), and spacing/radii tokens (`spacing.md`/`lg`, `radii.card`/`pill`) — *Rationale:* Required by Spec `001` habit color allowlist and 4-state streak semantics that default M3 `ColorScheme` lacks; see `system-delta.md` (provisional until promoted into `.open-factory/domains/design-system.md`).

## Interaction and accessibility
- **Focus:** Logical order: App bar title/date -> Badges button -> Profile button -> Habit cards (card body -> check-in button per card) -> New Habit FAB. Closing the quick-note sheet restores focus to the triggering habit card.
- **Keyboard:** Full `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activates habit card navigation, check-in toggle, header buttons, and FAB; `Escape` dismisses the quick-note sheet.
- **Pointer/touch:** Trailing check-in button has `>= 48x48dp` hit area and `>= 12dp` separation from card edges so users do not accidentally open detail when checking in (and vice versa). No swipe-only actions; all actions are directly tappable.
- **Labels/semantics:**
  - Card body announces: `"<Title>, <N> day/week streak, status <Status>, <S> shields remaining[, <X> of <Y> days this week]. Open details."`
  - Check-in button is a distinct semantic button: `"Check in <Title> for today"` (unchecked) or `"Undo today's check-in for <Title>"` (checked), with `toggled: isCompletedToday`.
  - Snackbar announcements use platform accessibility live announcements without stealing focus from the list.
- **Contrast:** All 4 `StreakStatus` chips pair distinct icon + text label + `>= 4.5:1` foreground/background contrast in Light and Dark modes. Habit card titles (`onSurface`) exceed `7:1` contrast.
- **Reduced motion:** When `MediaQuery.disableAnimations` is true, check-in toggle swaps state immediately without scale bounce, and skeletons render as static muted placeholders.

## Acceptance checks
- [ ] Header displays today's local calendar date, Badges button, and Profile button.
- [ ] Active habit cards display icon, color accent, title (up to 60 chars wrapping up to 2 lines with ellipsis without pushing the check-in button off-screen), streak count + unit, `StreakStatus` badge (icon + text), shield count (`0..3`), and `X / Y days this week` for weekly habits.
- [ ] Tapping check-in toggles completion immediately, updates streak/weekly counts, and offers **"Add note"** and **"Undo"**; rapid double-tap never creates duplicate rows.
- [ ] Tapping **"Undo"** reverts today's completion and recalculates streak status without revoking any unlocked badge.
- [ ] Empty state renders **"Create your first habit"** CTA when no active habits exist (and **"View archived habits"** link when archived habits exist).
- [ ] Stream error state renders a recoverable **"Retry"** button.
