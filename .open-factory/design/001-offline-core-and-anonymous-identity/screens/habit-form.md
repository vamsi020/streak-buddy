# Screen — habit-form

## Purpose
- **Actor:** First-Time User creating their first habit, or Habit Manager creating/editing/archiving/deleting a habit.
- **Job:** Configure a habit's title, optional description, icon, semantic accent color, and frequency (`Daily` or `Weekly` with derived rest-day allowance), or safely archive/delete an existing habit.
- **Entry point:** `/habits/new` (from `/` FAB or empty-state CTA) or `/habits/:id/edit` (from `/habits/:id` top bar Edit button).
- **Observable success outcome:** Valid form persists atomically to `habits` + `sync_outbox` and navigates back to `/` (on create/archive/delete) or `/habits/:id` (on edit) with immediate live updates.

## Hierarchy and primary action
1. **Top App Bar:** Back/Close button (triggers unsaved-changes confirmation if dirty), title (**"New Habit"** or **"Edit Habit"**).
2. **Core Identity Fields:**
   - **Title** (`TextFormField`, required, `1..60` chars, live counter `0/60`, autofocus on create).
   - **Description** (`TextFormField`, optional, `0..200` chars, multi-line 2–4 lines, live counter `0/200`).
3. **Visual Customization Pickers:**
   - **Icon Picker:** 12 allowlisted `icon_key` options (`flame`, `run`, `book`, `water`, `meditate`, `gym`, `code`, `sleep`, `bike`, `walk`, `music`, `journal`) rendered in a clean wrap/grid (`>= 48x48dp` tiles) with clear selected ring + checkmark/border.
   - **Color Picker:** 6 allowlisted semantic `color_key` options (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`) rendered as labeled/accessible swatches (`>= 48x48dp` touch targets) with selected checkmark icon (not color alone).
4. **Frequency & Rest-Day Configuration:**
   - **Frequency Segmented Selector:** `Daily` vs `Weekly` (`SegmentedButton`).
   - **Daily helper text:** *"Every day (7 days/week) — starts with 1 streak shield."*
   - **Weekly Target Selector (shown when `Weekly` selected):** Discrete `1..6` selectable day chips (`>= 48x48dp` targets) with live derived rest-day helper text: e.g., *"4 days/week — 3 rest days built in"* (singular grammar when 1: *"6 days/week — 1 rest day built in"*, *"1 day/week — 6 rest days built in"*).
5. **Primary action:** Sticky bottom full-width filled button (**"Create Habit"** in create mode; **"Save Changes"** in edit mode).
6. **Lifecycle / Destructive actions (Edit mode only, separated at bottom below a divider in a distinct "Manage Habit" section):**
   - **"Archive Habit"** (secondary outlined button): explains *"Hides from Today without deleting history."*
   - **"Delete Habit"** (destructive text/outlined error-styled button): opens mandatory destructive confirmation dialog (*"Delete '<Title>'?"* — *"This removes the habit from your active and archived lists. Past data is soft-deleted locally."* with **"Cancel"** and **"Delete"**).

## Responsive and platform behavior
- **Compact (Mobile Phone, `< 600dp`):** Single-column scrollable form (`20dp` horizontal padding), 6-column or 4-column icon grid (sizing tiles to `>= 48dp`), 6-item color row, sticky bottom Save/Create CTA.
- **Medium & Wide (Tablet, `>= 600dp`):** Centered form container (`maxWidth: 600dp`) so inputs, pickers, and buttons maintain comfortable reading/scanning width without stretching edge-to-edge.
- **Touch targets and gestures:** All 12 icon tiles, 6 color swatches, frequency segments, `1..6` weekly target chips, and Save/Archive/Delete buttons meet `>= 48x48dp` with `>= 8dp` spacing; destructive Delete is separated from Save to prevent accidental taps; no gesture-only inputs.
- **Safe areas:** Respect top status bar and bottom home indicator; sticky footer sits above bottom safe area.
- **Virtual keyboard:** `Scaffold(resizeToAvoidBottomInset: true)` ensures the active text field scrolls into view above the keyboard (`scrollPadding`), `TextInputAction.next` advances from Title to Description, and tapping outside text inputs dismisses the keyboard.
- **Orientation:** Form controller state (draft title, description, icon, color, frequency, weekly target) is preserved across rotation.
- **Scroll behavior:** Single `SingleChildScrollView` for form fields above the pinned bottom CTA bar.
- **Platform navigation:** `PopScope` intercepts system/app-bar back when form is dirty and prompts *"Discard changes?"* (**"Keep editing"** / **"Discard"**). Clean form pops immediately.
- **Offline & permissions:** 100% local validation and SQLite writes.

## States
- **initial:**
  - Create mode: Title/Description empty (`0/60`, `0/200`), sensible defaults pre-selected (`icon_key: flame`, `color_key: ember`, `frequency_type: daily`, `target_days_per_week: 7`).
  - Edit mode: Populated with existing habit values; `"Save Changes"` enabled (or enabled once valid).
- **loading:** In edit mode while loading the existing habit record, show centered skeleton/progress state; during submit (`createHabit`, `updateHabit`, `archiveHabit`, `softDeleteHabit`), disable form inputs and show inline spinner in the primary button.
- **success:** Mutation commits atomically (`habits` + `sync_outbox`), closes screen, and shows concise confirmation snackbar on destination screen (e.g., *"Habit created"*, *"Changes saved"*, *"Habit archived"* + *"Undo"*, or *"Habit deleted"*).
- **empty:** N/A — form always initializes with defaults (create) or existing habit data (edit). If edit route receives an unknown/deleted `habitId`, transition to the `error` state.
- **error:**
  - Validation errors (`DomainValidationException` — `title_empty`, `title_too_long`, `description_too_long`, `invalid_target_days`, `invalid_icon_key`, `invalid_color_key`): displayed inline directly beneath the offending field on blur or submit; zero rows written; focus moves to the first invalid field.
  - Missing habit (edit mode) or DB write error: non-technical inline error banner with **"Retry"** (or **"Back to Today"** if habit no longer exists).
- **disabled:** Primary button disabled while submitting; archive/delete buttons disabled while any mutation is in flight.

## Component mapping
- **Existing project components and tokens reused:** Greenfield repository (`.open-factory/domains/design-system.md` not yet created); reuses standard Flutter Material 3 components (`Scaffold`, `AppBar`, `TextFormField`, `SegmentedButton<FrequencyType>`, `ChoiceChip`, `FilledButton`, `OutlinedButton`, `TextButton`, `AlertDialog`) and M3 `ColorScheme` / `TextTheme` slots.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbIconPickerGrid`, `SbColorPickerRow`, and `SbWeeklyTargetSelector` — *Deviation rationale:* Flutter M3 has no built-in semantic icon/color allowlist picker or rest-day-derived weekly target control; dedicated widgets guarantee `>= 48x48dp` touch targets, accessible labels for all 12 `icon_key`s and 6 `color_key`s, non-color selection checkmarks, and live `7 - targetDaysPerWeek` helper text.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - Semantic tokens (`surfaceCanvas`, `surfaceCard`, `borderStrong`, `error`, `brandPrimary`), 6 allowlisted `color_key` accent/container tokens (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`), typography tabular counters (`labelMedium`), and `radii.control` (`12dp`) / `spacing.lg` (`16dp`) — *Rationale:* Maps Spec `001`'s allowlisted habit colors and form density consistently across Light and Dark themes; see `system-delta.md` (provisional until promoted into `.open-factory/domains/design-system.md`).

## Interaction and accessibility
- **Focus:** Top-to-bottom form order: Back -> Title -> Description -> Icon picker -> Color picker -> Frequency selector -> (Weekly target `1..6` if weekly) -> Primary Save/Create CTA -> (Archive -> Delete in edit mode). Dialogs trap focus and restore focus to trigger on dismiss.
- **Keyboard:** Full keyboard navigation; `Tab`/`Shift+Tab` moves between controls; arrow keys or `Tab` traverse icon/color/day options; `Space`/`Enter` selects options and submits; `Escape` closes dialogs.
- **Pointer/touch:** Every icon tile, color swatch, frequency segment, and weekly target chip is `>= 48x48dp` with `>= 8dp` spacing. Archive and Delete buttons are separated from Save Changes to prevent accidental taps.
- **Labels/semantics:**
  - Every `icon_key` has a human-readable semantic label (e.g., `"Flame icon"`, `"Running icon"`, `"Book icon"`, etc.) with `selected: true/false`.
  - Every `color_key` has a human-readable semantic label (`"Ember orange"`, `"Ocean blue"`, `"Forest green"`, `"Sunset amber"`, `"Violet purple"`, `"Slate gray"`) with `selected: true/false`.
  - Live helper text for rest days (`"4 days/week — 3 rest days built in"`) announces updates politely (`Semantics(liveRegion: true)`).
  - Inline validation errors are programmatically associated with their `TextFormField` via `errorText`.
- **Contrast:** Input borders, labels, counters, error messages, and selected picker rings meet `>= 4.5:1` contrast (and `>= 3:1` for non-text UI boundaries) in both Light and Dark themes. Selected color swatch always displays a high-contrast checkmark icon so selection never relies on color alone.
- **Reduced motion:** Expanding/collapsing the `Weekly` target selector switches instantly without height-bounce animation when `MediaQuery.disableAnimations` is true.

## Acceptance checks
- [ ] Title shows live `0/60` counter; whitespace-only or `> 60` chars triggers inline validation error and writes zero rows to `habits` or `sync_outbox`.
- [ ] Description shows live `0/200` counter; empty/whitespace normalizes to `NULL`; `> 200` chars triggers inline validation error.
- [ ] Icon picker exposes all 12 allowlisted `icon_key`s and Color picker exposes all 6 allowlisted `color_key`s with non-color selected indicators.
- [ ] Switching Frequency to `Weekly` reveals `1..6` target selector and updates derived rest-day helper text accurately (`7 - targetDaysPerWeek`).
- [ ] Edit mode provides **"Archive Habit"** (hides from Today without deleting history) and **"Delete Habit"** gated behind an explicit destructive confirmation dialog.
- [ ] Backing out with unsaved edits prompts a discard confirmation dialog.
