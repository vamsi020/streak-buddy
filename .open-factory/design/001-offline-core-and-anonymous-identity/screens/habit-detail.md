# Screen — habit-detail

## Purpose
- **Actor:** Returning Daily Tracker or Habit Manager inspecting a specific habit.
- **Job:** Review current and longest streak, shield balance, weekly progress, toggle today's check-in, write or edit today's reflection note (up to 280 chars), and audit chronological history distinguishing check-ins from shield-protected dates.
- **Entry point:** Tapping a habit card on `/` navigating to `/habits/:id` (or viewing an archived habit from `/profile`).
- **Observable success outcome:** User clearly sees deterministic streak/shield metrics, can check in or update today's note without clipping or overflow, and can distinguish past check-in dates from shield-used dates at a glance.

## Hierarchy and primary action
1. **Top App Bar:** Back button, habit title (truncated to 1 line in bar when scrolled; full title displayed cleanly in header below), and **Edit** icon/text action (`/habits/:id/edit`).
2. **Habit Identity & Metrics Summary Header:**
   - Habit icon badge (`icon_key` + `color_key`), full wrapped **Title** (up to 60 chars, no truncation), optional wrapped **Description** (up to 200 chars), and current `StreakStatus` badge (`Active`, `At risk`, `Protected`, `Start fresh`).
   - **4-Metric Grid (2x2 on compact, 4x1 on medium/wide):**
     1. **Current Streak** (`N days` or `N weeks`)
     2. **Longest Streak** (`N days` or `N weeks`)
     3. **Shields Remaining** (`X / 3` + concise earn-cadence caption: *"Earns +1 every 7 days"* or *"every 2 weeks"*)
     4. **Total Check-ins** (`N`)
   - **Weekly Progress Card (shown when `frequencyType == weekly`):** `X / Y days this week` + progress bar + rest-day reminder (*"Z rest days built in"*).
3. **Today's Check-In & Note Card (Primary Action Zone):**
   - Primary toggle button: **"Check in for today"** (unchecked) or **"Checked in today — Undo"** (checked), with immediate visual state change.
   - **Today's Note Editor:** Inline multi-line text field (`0/280` live counter, placeholder *"Add a note for today (optional)..."*) with a compact **"Save note"** button (shown when note differs from persisted value or always visible when checked in). Note editing is enabled when checked in today (or saving a note while unchecked checks in today with that note, clearly labeled *"Check in & save note"*).
   - If the habit is **archived**, replace the interactive Today check-in card with an informational banner (*"This habit is archived"*) and a **"Restore Habit"** action (`unarchiveHabit`).
4. **Chronological History Section:**
   - Section heading: **"History"** with subtle legend/filter clarity.
   - Reverse-chronological list interleaving:
     - **Active Check-In Rows:** Accent check icon, formatted local date (e.g., *"Fri, Dec 25, 2026"*), and full wrapped optional note (up to 280 chars, zero clipping).
     - **Shield-Protected Rows:** Shield teal/blue icon, formatted covered date (for `missed_day`: date; for `missed_week`: *"Week of <Monday date>"*), and explicit **"Shield used"** badge + reason subtitle (*"Protected missed day"* / *"Protected missed week"*).

## Responsive and platform behavior
- **Compact (Mobile Phone, `< 600dp`):** Single-column scrollable layout (`16dp` horizontal padding), 2x2 metric stat grid, full-width Today check-in/note card, and stacked history rows.
- **Medium (Tablet, `600dp..839dp`):** Centered single-column (`maxWidth: 680dp`) with 4x1 metric stat row and generous note reading measure.
- **Wide (Large Tablet Landscape, `>= 840dp`):** Two-column master layout (`maxWidth: 1040dp`): left sticky summary + Today check-in/note pane (`380dp`), right scrollable chronological History pane.
- **Touch targets and gestures:** Back, Edit, Today check-in toggle, Save note, and Restore buttons all meet `>= 48x48dp` with comfortable spacing; no gesture-only interactions are required.
- **Safe areas:** Respect top status bar and bottom gesture bar across orientations.
- **Virtual keyboard:** When editing today's note, `resizeToAvoidBottomInset: true` scrolls the Today card above the keyboard so the `0/280` counter and **Save note** button remain visible.
- **Orientation:** Preserves unsaved note draft and scroll offset across rotation.
- **Scroll behavior:** Single `CustomScrollView` (with `SliverList` for history rows) on compact/medium; independent right-pane history scroll on wide. No nested vertical scrollables.
- **Platform navigation:** Standard push route `/habits/:id` with native back navigation to `/`; Edit pushes `/habits/:id/edit` and refreshes live via Drift stream on return.
- **Offline & permissions:** 100% local Drift streams and `StreakEngine` evaluation.

## States
- **initial:** Displays app bar and skeleton blocks for summary header, Today card, and history rows while habit + check-ins + shield usages streams emit.
- **loading:** Brief skeleton on initial load; check-in toggle and note save execute inline without hiding history.
- **success:** Summary metrics, Today card, and interleaved check-in/shield history render accurately and reactively. Saving a note shows inline *"Saved"* confirmation or brief snackbar.
- **empty:** When a habit has zero check-ins and zero shield usages, the History section renders a calm empty card (*"No check-ins yet"* — *"Tap 'Check in for today' above to start your streak."*).
- **error:**
  - If `habitId` does not exist or was soft-deleted, show *"Habit not found"* with a **"Back to Today"** button.
  - If note exceeds 280 chars (`note_too_long`), show inline error below the note field and keep draft text intact.
  - If DB stream fails, show recoverable error banner with **"Retry"**.
- **disabled:** Today check-in and note editing are disabled/replaced with a restore banner when `habit.archivedAt != NULL` (enforcing `HabitStateException('habit_not_active')`). Note save button is disabled while saving or when note exceeds 280 chars.

## Component mapping
- **Existing project components and tokens reused:** Greenfield repository (`.open-factory/domains/design-system.md` not yet created); reuses standard Flutter Material 3 components (`Scaffold`, `AppBar`, `CustomScrollView`, `SliverList`, `TextFormField`, `FilledButton`, `OutlinedButton`, `LinearProgressIndicator`) and proposed shared Slice 1 primitives (`SbSurfaceCard`, `SbStatusChip`, `SbWeeklyProgressBar`).
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbMetricTile` — *Deviation rationale:* Standard M3 `Card`/`ListTile` does not standardize tabular-figure metric alignment (`28sp` bold value + caption) across 2x2 and 4x1 responsive grids.
  - `SbTodayCheckInCard` — *Deviation rationale:* Combines today's check-in toggle and inline `0/280` note editor in one cohesive surface without requiring a modal round-trip.
  - `SbHistoryRow` (`checkIn` vs `shieldUsed` variants) — *Deviation rationale:* Standard `ListTile` truncates or clips long 280-char notes and lacks explicit non-color distinction between active check-ins and shield-protected dates (`"Shield used"` pill + shield icon).
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - Semantic tokens (`surfaceCanvas`, `surfaceCard`, `borderHairline`, `textPrimary`, `textSecondary`), habit `color_key` accent/container tokens, `StreakStatus` tokens (especially `statusProtected` `#075985` / `#BAE6FD` for shield rows), `displayMetric` tabular typography, and `spacing.md`/`lg` / `radii.card`/`pill` — *Rationale:* Provides consistent Light/Dark distinction between check-ins and shield-protected history rows; see `system-delta.md` (provisional until promoted into `.open-factory/domains/design-system.md`).

## Interaction and accessibility
- **Focus:** Logical order: Back -> Edit -> Summary metrics -> Today check-in button -> Today note field -> Save note button -> History rows (newest to oldest).
- **Keyboard:** Full `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activates toggle, save, and Edit; multi-line note field supports standard text editing and keyboard dismissal.
- **Pointer/touch:** All interactive controls (Back, Edit, Check-in toggle, Save note, Restore) are `>= 48x48dp`.
- **Labels/semantics:**
  - Each metric tile merges label + value into one semantic node (e.g., `"Current streak: 7 days"`, `"Shields remaining: 2 of 3"`).
  - Shield-protected history rows announce explicitly: `"Shield used on <Date>, protected missed day"` (or `"Shield used for week of <Date>, protected missed week"`).
  - Check-in history rows announce date and full note text without truncation.
  - Note counter and validation error associate directly with the note input.
- **Contrast:** Check-in rows and shield-used rows are visually distinct by icon shape, explicit **"Shield used"** pill text, AND color token (`>= 4.5:1` contrast in Light & Dark modes).
- **Reduced motion:** Instant state transitions for check-in toggle and weekly progress bar updates when `MediaQuery.disableAnimations` is true.

## Acceptance checks
- [ ] Summary header displays current streak, longest streak, shields remaining (`X / 3`), total check-ins, and weekly progress bar (for `weekly` habits).
- [ ] Today's check-in toggle and note editor (`0/280` counter) work cleanly; empty/whitespace notes normalize to `NULL`; `> 280` chars displays inline validation error.
- [ ] Chronological history clearly distinguishes active check-ins from shield-protected dates (**"Shield used"** badge + shield icon).
- [ ] Long notes (up to 280 chars) wrap cleanly inside history rows without horizontal overflow or clipping, including at 200% text scaling.
- [ ] Viewing an archived habit disables check-in and offers **"Restore Habit"**; viewing a deleted/missing habit shows a safe recovery link to `/`.
