# Screen — create-group

> **Route:** Pushed from `/groups` via **Create a group** (proposed `/groups/new`; exact route shape to be confirmed by G7/router). Behind the Device-Loss Disclosure guard. Requires connection + cloud sync (anonymous is enough).
> **Primary action:** `Create group`. **No separate group check-in button** — group check-ins are derived from the linked personal habit (ADR 015).

## Purpose

- **Actor:** Cloud-synced user creating an opt-in habit-only squad.
- **Job:** Name the group and shared habit cadence, choose which of their own personal habits counts for the group, and understand exactly what others can see before inviting anyone.
- **Observable success outcome:** `create_habit_group` succeeds; the app pushes `/groups/:id` with **"Group created"**, one active owner membership, the owner's link, an open current period, and an active 7-day invite code. No personal streak or shield changes.

## Hierarchy and primary action

1. **Top App Bar:** Back, title **`Create a group`** (`Semantics(header: true)`).
2. **Plain privacy statement (first, before habit choice):** `SbInfoBanner` **`Habit-only squads`** — *"Others see only your handle and the days you complete your linked habit. They never see your habit's name, notes, or anything private."*
3. **GROUP DETAILS:**
   - **Group name** (text field, 1–48 chars, counter `0 / 48`, wraps; validation for empty/over-limit).
   - **Shared habit title** (text field, 1–60 chars, counter `0 / 60`; descriptive group goal, not the member's personal habit title).
   - **Frequency** (`Daily` / `Weekly`, `SegmentedButton` or equivalent `>= 48dp` segments). **Weekly target** (1–6 days, e.g. `4 days a week`, only when `Weekly`); for `Daily` show a read-only line **`Every day · 7-day target`**.
   - Immutable-once-created helper: *"Frequency and weekly target can't be changed after you create the group."*
4. **CHOOSE YOUR LINKED HABIT:**
   - Selectable list of the caller's own **linkable** personal habits (own, synced, active, not a private writing/reflection habit). Each row shows habit icon box, personal habit title, cadence (`Daily` / `Weekly`), and a non-color selection indicator (radio circle + check).
   - Helper: *"Only your active personal habits can be linked. Checking it in on Today counts for the group automatically — you never check in twice."*
   - Reassurance: *"Your personal streak and shields are never affected by the group."*
   - If no linkable habit exists: **`No habits you can link yet`** empty card with *"Create an active personal habit first, then come back to create a group."* and **`Create a habit`** (`/habits/new`); `Create group` stays disabled with the stated reason.
5. **Primary action (sticky footer):** **`Create group`** (filled primary, `>= 48dp`, disabled until name, title, frequency/target, and a linked habit are valid). Cancel/back discards unsaved input with the existing dirty-form confirmation.
6. **Destructive actions:** None.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scroll with sticky `Create group` footer above the home indicator; text fields and habit rows full width; `20dp` side padding.
- **Medium (`600..839dp`):** Centered column `maxWidth: 600dp`; same single-column vertical order; sticky footer constrained to the column.
- **Wide (`>= 840dp`):** Centered `maxWidth: 720dp`; two-column option: left column group details, right column habit choice + privacy statement; reading/semantics order remains privacy → group details → linked habit → `Create group`; footer spans the centered column.
- **Mobile & Native:**
  - **Phone vs tablet:** pushed form on phone; centered constrained form (or two-column at wide) on tablet; back preserves `/groups` scroll.
  - **Touch targets and gestures:** back, frequency segments, weekly-target control, every habit option row, `Create a habit`, and `Create group` are `>= 48x48dp`; no swipe-only selection.
  - **Safe areas:** `SafeArea` top/bottom; sticky CTA clears the home indicator and keyboard inset.
  - **Virtual keyboard:** `Scaffold(resizeToAvoidBottomInset: true)`; focused field scrolls into view; CTA remains visible above keyboard; keyboard dismiss via native back does not close the screen.
  - **Orientation:** preserves typed name/title, frequency, target, and selected habit on rotation; scroll position preserved.
  - **Scroll behavior:** one vertical scroll owner; habit options are not independently scrollable horizontally.
  - **Platform navigation:** native back triggers dirty-form confirmation if inputs changed; no stack duplicate on CTA tap.
  - **Offline & permissions:** no OS permissions; if offline or cloud sync off, show the `Cloud sync is off` / `Offline` banner at top and disable `Create group` with an explicit reason (no dead button). Do not let the user type a full form only to fail at submit — surface the requirement early.
- **Dynamic type:** Unclipped at `TextScaler.linear(2.0)` in Light and Dark: field labels and counters wrap to separate lines, habit option titles wrap to 2+ lines with the radio fixed at the leading edge, helper lines wrap, CTA grows in height.

## States

- **initial:** Privacy banner, empty fields with counters, `Daily` selected by default, linked-habit options hydrated from local habits (or loading options), `Create group` disabled until valid.
- **loading:** On entry, habit options show compact skeleton rows while local habits resolve; form fields stay visible so no layout jump occurs. During submission, `Create group` shows a progress indicator, all inputs and Back are disabled to prevent duplicate writes; caption **`Creating your group…`** (`liveRegion: true`).
- **success:** RPC succeeds → push `/groups/:id` and show **`Group created`** snackbar; the destination overview renders the owner's open period, shared streak `0 days`, `1 / 3` shields, `Relink needed` absent, and the active invite code.
- **empty:** Zero linkable personal habits → **`No habits you can link yet`** card in the habit section with **`Create a habit`**; `Create group` disabled and labeled with the reason in semantics.
- **error:** Inline `SbErrorBanner` above the CTA with exact-copy mappings:
  - `habit_not_linkable` → **"That habit can't be linked to a group. Choose a different personal habit."**
  - `not_member` / auth or device-check failure → **"Couldn't create the group. Check your cloud connection and try again."**
  - transient network → **"Couldn't create the group right now. Your personal habits are unchanged."** + **`Retry`** (`>= 48dp`).
  - Field validation → inline text under the field (**"Enter a group name (1–48 characters)."** / **"Enter a shared habit title (1–60 characters)."**) with `liveRegion` and focus moved to the first invalid field.
  - All typed values and selected habit are preserved on error.
- **disabled:** `Create group` disabled (visually muted, `onPressed: null`, semantic disabled reason) when required fields are empty/invalid, no linkable habit is selected, cloud sync is off, or offline; `Daily`'s target row is read-only; duplicate submission ignored while in flight.
- **offline / cloud-sync-off (surface-specific):** Calm banner (**`Cloud sync is off`** + `Turn on cloud sync`, or **`Offline`** + *"Creating a group needs a connection and cloud sync."*) and disabled CTA with explicit reason; entered text is preserved for when connectivity returns.

## Component mapping

- **Reused project components and tokens:** `SbSurfaceCard`, `SbInfoBanner` (privacy statement, cloud/offline banner), `SbErrorBanner` (validation + RPC errors), `SbStatusChip`/non-color selection pattern from `SbHabitTypeSelector`, existing form field styles, counters, and sticky-footer pattern from `HabitFormScreen`, `AppTheme.tabularFigures` (counters `0 / 48`, `0 / 60`, weekly target), `context.sbLinkColor`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandOnPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `error`/`errorContainer`/`onErrorContainer`, `AppTheme.tabularFigures`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbLinkableHabitPicker` (shared by create, join, and relink flows; single-select habit rows with radio/check indicator, empty state, and privacy helper), `SbGroupPrivacyBanner`, `SbCloudSyncRequiredBanner`. **Rationale:** reuse-or-deviation decision — extend existing form/banner primitives with one shared linkable-habit selector so create, join, and relink cannot drift on linkability or privacy disclosure.

## Interaction and accessibility

- **Focus:** Back → privacy banner (non-focusable) → Group name → Shared habit title → Frequency segments → Weekly target (if Weekly) → linkable habit options in order → `Create a habit` (if empty) → `Create group`. On wide two-column, focus follows the documented reading order. Visible focus ring `>= 3:1`; on error, focus moves to the first invalid field or error banner.
- **Keyboard:** Full `Tab`/`Shift+Tab`; `Enter`/`Space` activate segments, options, and buttons; arrow keys move within the frequency segmented control; `Escape`/native back triggers the dirty-form confirmation; no traps.
- **Pointer/touch:** Pressed/selection states via fill, border, and radio+check (never hover-only); `>= 48x48dp` targets; no gesture-only controls.
- **Labels/semantics:**
  - **`Create a group`** is `Semantics(header: true)`; `GROUP DETAILS` and `CHOOSE YOUR LINKED HABIT` are section headers.
  - Fields expose labels, character counters, and validation error descriptions via `Semantics(label, hint, errorMessage)`.
  - Each habit option announces *"`<habit title>`, `<cadence>`. Double tap to select. Selected/Not selected."* Selection uses radio + check + border + container, never color alone.
  - Privacy banner announces its full plain-language statement; `Create group` disabled state exposes *"Disabled: choose a linked habit and turn on cloud sync."* as appropriate.
  - Progress caption and error banner use `liveRegion: true`.
- **Contrast:** WCAG AA `>= 4.5:1` text and `>= 3:1` UI borders in Light and Dark; Light link/label text uses `brandOnPrimaryContainer` (`#8C2D04`), `brandPrimary` only for filled CTA and non-text accents; `textMuted` never used for essential copy.
- **Reduced motion:** Progress, selection transitions, and route push respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; no essential information depends on motion.

## Acceptance checks

- [ ] Privacy statement appears before the habit choice and states that others see only handle + completion days, never habit name/notes/private content.
- [ ] Group name enforces 1–48 and shared habit title 1–60 with tabular counters; Daily fixes target at 7; Weekly allows 1–6; frequency/target immutable-after-create helper shown.
- [ ] Only the user's own, synced, active, non-reflection habits are selectable; selection uses icon + radio/check, not color alone.
- [ ] No linkable habit shows `No habits you can link yet` + `Create a habit` and a disabled `Create group`.
- [ ] Success pushes `/groups/:id` with `Group created`, an open period, and an active invite code; personal streaks and shields unchanged.
- [ ] Each RPC error (`habit_not_linkable`, `not_member`, transient failure) shows calm exact copy with inputs preserved and `Retry`; validation focuses the invalid field.
- [ ] Cloud-off / offline state is surfaced before submission with `Create group` disabled and a real `Turn on cloud sync` action.
- [ ] All targets `>= 48x48dp`, content unclipped at `2.0x` text in Light/Dark, WCAG AA contrast, full keyboard traversal, and `liveRegion` on progress/errors.
