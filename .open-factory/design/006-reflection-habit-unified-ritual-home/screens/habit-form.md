# Screen — habit-form

> **Routes:** `/habits/new` (create mode) and `/habits/:id/edit` (edit mode), both behind the existing Device-Loss Disclosure GoRouter guard.
> **Entry points:** Today FAB **New Habit** or empty-state **Create your first habit**; `/ritual` **+ Add habit** / **Create habit**; **Edit** from `/habits/:id`.
> **Behaves offline:** Yes — 100% local validation and SQLite writes (plus existing outbox enqueue); no network required.

## Purpose

- **Actor:** Habit Owner creating a habit (including an optional **Reflection** habit) or editing an existing habit.
- **Job:** Choose the habit's type at creation (`Standard` or `Reflection`) with a plain explanation that Reflection check-ins open the private Pulse editor; configure the existing habit fields; or edit an existing habit while seeing its type is immutable.
- **Observable success outcome:** Create persists `habit_kind` with the habit atomically and returns with *"Habit created"*; edit saves changes without changing `habit_kind` and returns with *"Changes saved"*. Standard habits behave exactly as before.

## Hierarchy and primary action

1. **Top App Bar:** Back button (dirty form prompts *"Discard changes?"* / **Keep editing** / **Discard**); title **New Habit** or **Edit Habit**.
2. **`HABIT TYPE` section (first section, before Title):**
   - Section eyebrow **`HABIT TYPE`** (monospace labelSmall-weight eyebrow treatment used by the form).
   - **Create mode — two selectable option cards (`SbHabitTypeSelector`):**
     - **Standard** (default selected): radio circle, title **`Standard`**, subtitle **`One-tap check-in on Today.`**
     - **Reflection**: radio circle, title **`Reflection`**, subtitle **`Check-ins open the private Pulse editor. Completing a writing checks in today.`**
     - Selected option uses selected radio/check + border + `brandPrimaryContainer` fill (never color alone); unselected uses `surfaceCard` + `borderHairline`.
     - Helper beneath options: **`Habit type can't be changed after creation.`** with a lock icon.
   - **Edit mode — read-only locked card (`SbHabitTypeSelector` locked variant):**
     - `surfaceSubtle` card with `borderHairline`; ocean pen icon box for **Reflection** (or the habit's icon treatment for Standard); type title; same explanation subtitle; trailing **Locked** pill with lock icon + text.
     - Helper beneath: **`Habit type can't be changed after creation.`**
     - The locked card is not focusable as an editable control and has no radio toggle; no way exists in the UI to change `habit_kind`.
   - **Create mode, Reflection selected — privacy card (`SbInfoBanner` statusActive, lock icon):** title **`Private by design`**, message **`Reflection writings are encrypted on-device. Only you can ever read them.`**
   - **Edit mode, Reflection type — guidance card (`SbInfoBanner` neutral, pen icon):** title **`Check-ins happen when you write`**, message **`Creating or extending a writing checks in today. Deleting a writing keeps the check-in.`**
3. **Existing Core Fields:** Title (`1..60`, live counter `N / 60`), Description (optional, `0..200`, multi-line, live counter `N / 200`), Icon picker (12 allowlisted `icon_key`s), Accent color picker (6 allowlisted `color_key`s), Frequency (`Daily` / `Weekly` with derived rest-day allowance and weekly target `1..6`). Unchanged from Slice 1.
4. **Primary action:** Sticky footer full-width filled button **`Create Habit`** (create) or **`Save Changes`** (edit), `>= 48dp` height, `radii.control`.
5. **Edit-only Manage Habit section:** below a divider, **Archive Habit** (*"Hides from Today without deleting history."*) and **Delete Habit** (existing destructive confirmation dialog), unchanged.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scrollable form (`spacing.xl` horizontal padding), centered max-width `600dp` at larger sizes; option cards span full form width; option cards grow with wrapped subtitles (no fixed heights); sticky Save/Create footer above the safe area.
- **Medium (`600..839dp`):** Centered form column `maxWidth: 600dp`; same single-column option-card stack; padding and rhythm unchanged.
- **Wide (`>= 840dp`):** Centered `maxWidth: 600dp`; touch- and reading-width stays comfortable; no multi-column option cards.
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** same form layout; tablet centers the `600dp` column.
  - **Touch targets and gestures:** option cards, radio circles, icon tiles, color swatches, frequency segments, weekly target chips, sticky CTA, Archive/Delete are all `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`) with `>= 8dp` spacing; no hover-only state.
  - **Safe areas:** `SafeArea` top/bottom; sticky footer sits above the home indicator; keyboard respects `MediaQuery.viewInsets.bottom`.
  - **Virtual keyboard:** `Scaffold(resizeToAvoidBottomInset: true)`; active fields scroll into view; `TextInputAction.next` advances from Title to Description; tapping outside dismisses the keyboard; the locked type selector and privacy card remain reachable by scrolling.
  - **Orientation:** drafted field values, selected type, and validation errors survive rotation.
  - **Scroll behavior:** one vertical scroll owner for form content above the pinned CTA; no nested vertical scroll.
  - **Platform navigation:** existing `PopScope` discard prompt when dirty; clean form pops immediately; routes guarded by Device-Loss Disclosure.
  - **Offline & permissions:** no permissions or network; everything local.
- **Dynamic type:** option titles/subtitles, helper text, locked pill, and guidance cards wrap and grow at `TextScaler.linear(2.0)` without clipping; locked card does not use a fixed height; labels/counters use tabular numerals on counters.

## States

- **initial:**
  - Create: HABIT TYPE visible with **Standard** selected by default; Title/Description empty (`0/60`, `0/200`); defaults `icon_key: flame`, `color_key: ember`, `frequency_type: daily`; **Create Habit** visible; no validation errors; helper *"Habit type can't be changed after creation."* visible.
  - Edit: loading state resolves the habit; HABIT TYPE renders as locked card showing the persisted type (`Standard` or `Reflection`) with **Locked** pill; fields populate; for Reflection, guidance card *"Check-ins happen when you write"* is visible; **Save Changes** enabled once loaded.
- **loading:**
  - Edit hydration: centered progress/skeleton while the habit record loads; form not interactive until hydrated; title **Edit Habit** visible.
  - Submit: all inputs/options/locked card/Manage buttons disabled; primary button shows inline spinner and remains `>= 48dp`; no double-submit.
- **success:** Create commits habit + `habit_kind` atomically (and outbox entry) and pops with *"Habit created"*; Edit commits update without altering `habit_kind` and pops with *"Changes saved"*; reflection habit appears on Today and `/ritual` with reflection treatment.
- **empty:** N/A — the form always initializes with defaults (create) or the persisted habit (edit). Missing habit on edit uses the error state.
- **error:**
  - Validation (`title_empty`, `title_too_long`, `description_too_long`, `invalid_target_days`, `invalid_icon_key`, `invalid_color_key`): inline beneath the offending field; focus moves to first invalid field; zero rows written.
  - General save failure: `SbErrorBanner` / general inline error text (no stack trace), form stays intact; retry allowed.
  - Edit hydrate failure: existing `SbErrorBanner` with **Retry**; habit not found: **Back to Today**.
- **disabled:** While submitting, all form inputs, type options, pickers, frequency controls, and Manage buttons are disabled; locked type card is read-only in all states (not just disabled); primary button disabled with visible progress while in-flight; no interactive-looking dead controls.

## Component mapping

- **Reused project components and tokens:**
  - Existing `HabitFormScreen` structure, `TextFormField`, `SegmentedButton<FrequencyType>`, `FilledButton`, `OutlinedButton`, Icon/Color picker grids, weekly target selector, discard/delete dialogs, snackbars, existing validation and dirty-tracking.
  - `SbSurfaceCard` (locked card and form sections), `SbInfoBanner` (privacy card / check-in guidance; statusActive + neutral variants), `SbErrorBanner`.
  - Tokens: `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `borderStrong`, `brandPrimary`, `brandOnPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `statusActive` palette, `textPrimary`, `textSecondary`, `spacing.xs..xxxl`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`/`pill`, `AppTheme.tabularFigures`, `AppTheme.codeMono` label pattern.
- **Proposed new component (provisional — see `system-delta.md`):**
  - **`SbHabitTypeSelector`** — **Deviation:** dedicated option-card selector with `create` and `locked` modes rather than overloading the frequency `SegmentedButton` or M3 `RadioListTile`. **Rationale:** `Standard` vs `Reflection` requires explanatory subtitles, non-color selected radio/check, a non-editable locked read-only treatment, `>= 48dp` targets, and unclipped `2.0x` wrapping. Reuses `radii.control`, `surfaceCard`, `surfaceSubtle`, `brandPrimaryContainer`, `brandPrimary`, and `brandOnPrimaryContainer`; no new tokens.

## Interaction and accessibility

- **Focus:** Logical order: Back → `HABIT TYPE` Standard → Reflection → (privacy card, non-focusable) → Title → Description → Icon picker → Accent color → Frequency → weekly target days (when Weekly) → Primary CTA → (Archive → Delete in edit mode). In edit mode the locked type card is skipped in focus order; focus starts at Title (or Back). Dialogs trap focus and restore it to the trigger on dismiss.
- **Keyboard:** Full traversal via `Tab`/`Shift+Tab`; arrow keys move between the Standard/Reflection option group and segmented/picker options; `Space`/`Enter` select options and activate buttons; `Escape` dismisses confirmation dialogs; no traps or hijacked shortcuts.
- **Pointer/touch:** Every option card, radio circle, picker tile/swatch, segment, target chip, CTA, Archive, and Delete has an effective target `>= 48x48dp` with `>= 8dp` separation; selected state is visible without hover; destructive Delete remains separated from Save.
- **Labels/semantics:**
  - `HABIT TYPE` section label is decorative/heading context; each option card is a selectable control with merged label, e.g. **"Standard habit type. One-tap check-in on Today."** and **"Reflection habit type. Check-ins open the private Pulse editor. Completing a writing checks in today."**, exposed with selected state and `button`/`radio` semantics. The option group exposes a group label **"Habit type"**.
  - Locked edit card announces **"Habit type: Reflection. Locked. Check-ins open the private Pulse editor. Habit type can't be changed after creation."**; it is not announced as an actionable toggle. The **Locked** pill pairs lock icon + text and is not color-only.
  - Helper *"Habit type can't be changed after creation."* and validation errors are programmatically associated/announced; privacy/guidance cards announce as one label (`title. message`).
  - Title/Description counters announce `"15 of 60 characters"` etc.; tabular numerals avoid jitter.
- **Contrast:** All text pairs meet WCAG AA `>= 4.5:1` in Light and Dark (see `system-delta.md` table). Selected type subtitle uses `onPrimaryContainer` on `primaryContainer` (7.45:1 Light / 11.91:1 Dark); unselected subtitle `textSecondary` on surfaceCard (6.94:1 Light / 6.66:1 Dark); helper/placeholder guidance uses `textSecondary`, never `textMuted` for essential text. Locked pill text uses `textSecondary` on `surfaceCard` (>= 6.66:1). Input borders/focus rings `>= 3:1` (`borderStrong` 3.30:1 Light / 3.53:1 Dark; focus ring `brandPrimary` 1.5dp with contrast kept distinct against fill).
- **Reduced motion:** Option selection border/fill transitions and frequency reveal respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; instant state change when reduced motion is enabled.

## Acceptance checks

- [ ] Create mode shows `HABIT TYPE` first with `Standard` (default) and `Reflection` option cards plus the exact explanation copy and *"Habit type can't be changed after creation."*
- [ ] Selecting `Reflection` shows selected state via radio/check + border/fill (not color alone) and shows the *"Private by design"* card with exact copy.
- [ ] Creating a Reflection habit persists `habit_kind = 'reflection'`; creating a Standard habit persists `'standard'`; existing standard habits are unchanged.
- [ ] Edit mode renders the type as a read-only **Locked** card with lock icon + `Locked` text and the immutable helper; no control can change `habit_kind`.
- [ ] Edit save updates allowed fields only; an update missing `habit_kind` from an older client leaves a reflection habit as `reflection`.
- [ ] For a reflection habit edit, the guidance card states *"Creating or extending a writing checks in today. Deleting a writing keeps the check-in."*
- [ ] Form validation, dirty-discard dialog, archive/delete flows, and snackbars behave exactly as before; no rows written on validation error.
- [ ] All interactive targets `>= 48x48dp`; form unclipped at `TextScaler.linear(2.0)` in Light and Dark; keyboard insets keep the footer/fields reachable; route is behind the disclosure guard.
