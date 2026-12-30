# Design Handoff — 006-reflection-habit-unified-ritual-home

> **Status:** `approved` — **Approved by user** for R6 Flutter UI implementation (all 5 Slice 5 boards and board-scoped PNG exports inspected by designer and Orchestrator and approved by the user, including: Today header `Ritual` pill entry point with 3-tab `SbBottomNav` unchanged; post-save `Reflection saved · Checked in` + `Undo` only when a reflection check-in succeeded, otherwise `Saved privately`, with Undo removing today's check-in only; Light-mode body-size link/outlined-label text using `brandOnPrimaryContainer` `#8C2D04` for WCAG AA contrast).
> **Tier chosen:** `handoff` — required by Spec `006-reflection-habit-unified-ritual-home` (GitHub Issue #16) because the slice adds a new habit type choice (create-only, immutable on edit), a reflection habit check-in path into the Pulse editor, a new guarded route `/ritual` with two separate metric sections (Habit Streak vs Reflection Streak, no composite score), a Weekly Reset suggestion card with all-caught-up state, and new empty/loading/error states across Light and Dark themes.

## Scope

This two-layer UX/UI design handoff covers **R5 — Penpot design handoff: habit type, reflection habit card, ritual home and weekly reset**:

- **Universal UX (Layer 1 — authored first):** [flows.md](flows.md) — actors, journeys in user order (Habit Form type selection → Today reflection habit card → check-in opens Pulse editor → write/extend → idempotent activity/check-in → Unified Ritual Home → Weekly Reset Card), recovery paths, exact-copy rules, and state transitions.
- **Layer 2 System Delta:** [system-delta.md](system-delta.md) — proposed reuse-or-deviation deltas grounded in Slate Kinetic v1.0.0 (no new color tokens or packages), proposed `Sb*` components, route/entry-point proposals, accessibility baseline, contrast table, and exact living-profile promotion notes.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/habit-form.md](screens/habit-form.md) — `/habits/new` and `/habits/:id/edit`: `HABIT TYPE` selector (Standard default / Reflection) at creation only; locked read-only type on edit; privacy/guidance cards; existing fields and states.
  2. [screens/habit-card.md](screens/habit-card.md) — Today (`/`) reflection habit card + check-in opens `/pulse/write`, post-save check-in/idempotency, combined confirmation + Undo, check-in failure behavior, standard habit cards unchanged, Today header `Ritual` entry.
  3. [screens/ritual-home.md](screens/ritual-home.md) — `/ritual`: separate **Habits** and **Reflections** sections, distinct **Habit Streak** and **Reflection Streak** counters (never summed/blended, no composite score), populated/empty/loading/error states, week-status copy, `Kept separate` note.
  4. [screens/weekly-reset.md](screens/weekly-reset.md) — Weekly Reset Card suggestion and all-caught-up states, deterministic first-unread-question rule, cached/bundled offline pool, `2.0x` wrapping, semantics.

**Out of scope / Non-goals (unchanged):** composite personal score blending habit and reflection streaks (D10), modifying standard habit streak/pause/shield rules, Pulse encryption/quota/classification (spec 003), heatmap/index (spec 004), habit groups (spec 005), a fourth bottom-navigation tab, real browser/device screenshot verification (deferred to R6 widget tests).

## Resolved interpretation notes

1. **“Unread question” (spec assumed open question):** first **active** question ordered by `sort_order ASC, id ASC` in the cached/bundled `pulse_questions` pool that has **no local `pulse_writings` row** with `question_id == question.id`, **including soft-deleted** rows. Drafts (`pulse_drafts`) never mark a question read; deleting a writing does not make its question unread again. If none qualifies (all answered or no active questions), the card shows the **All caught up** state with `Free write` / `My writings`.
2. **Reflection habit check-in opens the editor:** the Today check-in control for a reflection habit is a `48dp` pen-icon circular button; tapping pushes `/pulse/write` in create mode (free write) and records **nothing** by itself. Question-specific writing is available from Weekly Reset’s `Write about this` (`/pulse/write?questionId=<id>`) or the existing question browser; extensions happen from `/pulse/writings/:id`.
3. **When check-in/activity are recorded:** on a successful local create **or extension**, today’s local date is inserted into `reflection_activity_days` in the same Drift transaction (idempotent) and, after commit, `CheckInController.checkInToday` is called for every **active** `reflection` habit. Archived habits are skipped. A check-in failure never fails/rolls back the writing; the confirmation then stays `Saved privately` (no check-in claim). Deleting a writing keeps both the activity date and today’s check-in.
4. **Undo works as any check-in:** tapping the checked reflection control or the snackbar `Undo` removes today’s check-in only. The writing and activity date remain, so the Reflection Streak is unchanged. Saving a writing never creates a reflection habit or checks in an archived one.
5. **Habit type is create-only and immutable:** the form offers exactly two options, `Standard` (default) and `Reflection`; the type is persisted on create and rendered in edit mode as a read-only locked card (`Locked` pill + lock icon + `"Habit type can't be changed after creation."`), with no toggle/radio action. Updates from older clients that omit `habit_kind` keep the existing `reflection` kind. The app offers one `Reflection` option; duplicate reflection habits created on two devices are both kept, both listed, and both checked in.
6. **Separate counters — definitions (no composite score):**
   - **Habit Streak** (`HABIT STREAK`) = leading active habit’s current `StreakEngine` streak (highest `currentStreak`, first in Today’s ordering on ties) with its frequency unit (`days`/`weeks`); right meta = `<N> active habits` and `Best <N> days/weeks` (`max(longestStreak)`). Archived habits excluded. Reflection weeks are never included.
   - **Reflection Streak** (`REFLECTION STREAK`) = `ReflectionStreakEngine` consecutive local Mon–Sun weeks with at least one activity date; current week stays open until it ends; **no shields**; displayed as `N weeks`. Week-status pill is `This week counted` when the current week has an activity date, otherwise `This week open`. Empty value is a real `0 weeks`; the empty habits state omits the habit counter instead of showing a fake `0 days`.
   - **Never blended:** no total, combined score, averaged progress, or cross-effect copy/visual exists anywhere (D10).
7. **Entry point for `/ritual`:** Today header gains a **`Ritual`** pill (`calendar` icon + label, `>= 48dp`) that pushes `/ritual`. Existing `SbBottomNav` remains the three real Slice 1 tabs (`Today`, `Badges`, `Profile`); no fourth tab is proposed (that would be a broader navigation change outside R6 touchpoints). Confirm this entry point during approval.
8. **Confirmation copy after save:** an existing editor shows `Saved privately` after saving. When at least one active reflection-habit check-in succeeds, the post-save confirmation on the destination Today screen uses **`Reflection saved · Checked in`** with **`Undo`**; otherwise (no reflection habit, archived-only, or check-in failure) it keeps **`Saved privately`**. This is a small conditional copy delta in the R6 editor integration, no encryption/quota change. Confirm during approval.
9. **Offline behavior:** `/ritual`, the Habit Form, the check-in hand-off, and the Weekly Reset Card are fully local-first and work offline. `/ritual` has **no offline placeholder**; the Weekly Reset pool comes from the bundled/cached catalog. Cloud sync of `habit_kind` and activity dates happens later without blocking UI; only a local DB read error shows the `/ritual` error state with `Retry`.
10. **Weekly Reset Card is always on `/ritual`:** not a blocking modal, never auto-marks a question read; it shows the suggestion state whenever an unread question exists (including when there are no habits yet) and the all-caught-up state otherwise.
11. **Light-mode link/action text accessibility delta:** Light `brandPrimary` (`#E85426`) on white is **3.67:1** and on canvas **3.42:1**, below WCAG AA 4.5:1 for 12.5–14px text. The Penpot mockups use the existing `brandOnPrimaryContainer` token (`#8C2D04`) for Light text links/outlined labels (`8.43:1` on white; `7.86:1` on canvas; `7.45:1` on `surfaceSubtle`). `brandPrimary` remains for filled buttons, progress fills, and icon accents (`>= 3:1` non-text). Dark keeps `brandPrimary` (`5.63:1` on surface). This is a proposed reuse-or-deviation delta for new ritual/habit surfaces; see [system-delta.md](system-delta.md).
12. **No composite score / no mirrored reflection metric on Today:** Today shows habit-level streak/status only; `/ritual` owns the separate Reflection Streak card. Weekly Reset Card’s habit review line shows counts only (`N active habits · M reflection habit(s)` or `No active habits yet`).

## Penpot source and exports

- **Penpot file:** `streak-app-designs` — file ID `6dc54a08-32ae-8112-8009-288afd111cfa`
- **Existing approved pages (referenced, not modified):** `Refined - Slate Kinetic` (`9297c3a8-3dfe-8025-8009-290b27f24c65`), Slice 1 (`9297c3a8-3dfe-8025-8009-29b4c138f04a`), Slice 2 (`e186197b-8246-8025-8009-2aa0de5728fd`), Slice 3 (`f4457407-fc3d-80df-8009-2c54fce012ae`), Slice 4 (`f4457407-fc3d-80df-8009-2cdee57ea5db`).
- **New page:** **`Refined - Slate Kinetic (Slice 5 — Reflection Ritual)`** — page ID **`f4457407-fc3d-80df-8009-2cfa44541eb8`**
- **Boards (all 5 are Light + Dark, 4 phone frames each, 390×900 frames, exported board-scoped — never page-scoped):**
  1. **Board 1 — `Slate Kinetic Slice 5 — Habit Form Type & Reflection Habit Card (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cfc72c410ce`
     - Frames: `1A New Habit — Type Selector (Dark)` (`f4457407-fc3d-80df-8009-2cfc72e5ccc5`), `1B New Habit — Type Selector (Light)` (`f4457407-fc3d-80df-8009-2cfc74ab0261`), `1C Today — Reflection Habit Card (Dark)` (`f4457407-fc3d-80df-8009-2cfc76806b8c`), `1D Today — Reflection Habit Card (Light)` (`f4457407-fc3d-80df-8009-2cfc78c53cf9`)
     - Export: [prototype/exports/board-1-habit-form-and-habit-card.png](prototype/exports/board-1-habit-form-and-habit-card.png)
  2. **Board 2 — `Slate Kinetic Slice 5 — Edit Type Locked & Reflection Checked In (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cfc7b3298a4`
     - Frames: `2A Edit Habit — Type Locked (Dark)` (`f4457407-fc3d-80df-8009-2cfc7b4dbd5f`), `2B Edit Habit — Type Locked (Light)` (`f4457407-fc3d-80df-8009-2cfc7c865f16`), `2C Today — Reflection Checked In (Dark)` (`f4457407-fc3d-80df-8009-2cfc7dcb2db5`), `2D Today — Reflection Checked In (Light)` (`f4457407-fc3d-80df-8009-2cfc8078e271`)
     - Export: [prototype/exports/board-2-edit-type-and-checked-in.png](prototype/exports/board-2-edit-type-and-checked-in.png)
  3. **Board 3 — `Slate Kinetic Slice 5 — Unified Ritual Home (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cfcb150c7f6`
     - Frames: `3A Ritual Home — Populated (Dark)` (`f4457407-fc3d-80df-8009-2cfcb181b61f`), `3B Ritual Home — Populated (Light)` (`f4457407-fc3d-80df-8009-2cfcb4220239`), `3C Ritual Home — Empty (Dark)` (`f4457407-fc3d-80df-8009-2cfcb6beead5`), `3D Ritual Home — Empty (Light)` (`f4457407-fc3d-80df-8009-2cfcb895b0c3`)
     - Export: [prototype/exports/board-3-unified-ritual-home.png](prototype/exports/board-3-unified-ritual-home.png)
  4. **Board 4 — `Slate Kinetic Slice 5 — Weekly Reset Card: Suggestion & All Caught Up (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cfcd6f125ad`
     - Frames: `4A Weekly Reset — Suggestion (Dark)` (`f4457407-fc3d-80df-8009-2cfcd72cedc7`), `4B Weekly Reset — Suggestion (Light)` (`f4457407-fc3d-80df-8009-2cfcda373181`), `4C Weekly Reset — All Caught Up (Dark)` (`f4457407-fc3d-80df-8009-2cfcdd30f92e`), `4D Weekly Reset — All Caught Up (Light)` (`f4457407-fc3d-80df-8009-2cfce03ccd54`)
     - Export: [prototype/exports/board-4-weekly-reset-states.png](prototype/exports/board-4-weekly-reset-states.png)
  5. **Board 5 — `Slate Kinetic Slice 5 — Ritual Loading & Error States (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cfd1a50e67f`
     - Frames: `5A Ritual — Loading Skeleton (Dark)` (`f4457407-fc3d-80df-8009-2cfd1a97eb38`), `5B Ritual — Loading Skeleton (Light)` (`f4457407-fc3d-80df-8009-2cfd1c4c53e7`), `5C Ritual — Load Error (Dark)` (`f4457407-fc3d-80df-8009-2cfd1deb9060`), `5D Ritual — Load Error (Light)` (`f4457407-fc3d-80df-8009-2cfd1ea04185`)
     - Export: [prototype/exports/board-5-ritual-loading-and-error.png](prototype/exports/board-5-ritual-loading-and-error.png)

## Visual inspection performed

All five board PNGs were exported individually with **board-scoped `export_shape`** calls (no page-scoped export) and visually inspected, along with selected full-resolution light/dark frame exports (`1B`, `1C`, `1D`, `2B`, `2C`, `3A`, `3B`, `3C`, `3D`, `4A`, `4C`, `4D`, `5A`, `5C`, `5D`). A containment scan across all 20 phone frames reported **0 out-of-frame shapes**. Every text uses Space Grotesk / DM Sans / Space Mono; all icons are inline SVG paths (no emoji/tofu glyphs); pills use DM Sans; there are no raster assets.

**Polish fixes applied during inspection:**

1. **Status chip icon/text overlap:** `penpot.createShapeFromSvg` returns a `24x24` group regardless of the SVG `width`/`height`; the first render had 24px pill glyphs overflowing 12px slots and hiding shield numerals. Fixed the icon helper to resize SVG groups to the requested size, widened computed status chip widths, and rebalanced text positions.
2. **Shield pills:** widened header/standard shield pills slightly (`46`/`40`) so the numeral is clearly visible beside the shield icon.
3. **Reflection radio check:** corrected from 24px to 14px so the check sits inside the 22px selected radio circle.
4. **Edit `Locked` pill:** label wrapped as “Locke / d”; widened the pill from 66px to 78px, repositioned the lock icon, and constrained the subtitle width to 180px so no text collides.
5. **All-caught-up layout shift:** a coordinate fix initially moved the caught-up body/actions to card-relative values inside the frame header; restored correct frame-relative coordinates (nested box y=208, h=136; body y=248; actions y=290/306) and re-exported/re-inspected `4C`/`4D` and Board 4.
6. **Slice 1 fidelity:** Today bottom-nav selected icon corrected to the existing home icon (was a calendar placeholder) to match `SbBottomNav`.
7. **Light-mode link contrast:** switched 19 light-frame link/outlined-label text shapes from `brandPrimary #E85426` (3.67:1 on white) to `brandOnPrimaryContainer #8C2D04` (7.86–8.43:1), including `+ Add`, `+ Add habit`, `All questions`, `My writings`, `Free write`, `Create habit`. Re-exported and inspected light frames.

**No clipping, overlap, or missing glyphs remain** in the final five board PNGs.

## Accessibility and contrast notes

- **Targets:** all interactive elements are designed `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`), including the reflection check-in circle, type option cards, habit rows, Weekly Reset actions, `Create habit`, `Retry`, `Undo`, and Today header `Ritual` pill. Habit card tap target and check-in control keep `>= 12dp` separation.
- **Text scaling:** boards show 1.0x geometry; contracts require intrinsic heights/`Wrap` so content is unclipped at `TextScaler.linear(2.0)` in Light and Dark, with Weekly Reset actions wrapping/stacking and habit rows wrapping status chips when needed.
- **Non-color encoding:** selected radio/check, status chips (`SbStatusChip` icon + text), reflection pen vs check, `Locked` lock icon + text, `This week counted` check-circle vs `This week open` clock, `No shields` text, and card/row semantics never rely on color alone.
- **Contrast (computed from the Light/Dark token values used in the boards):**

| Pair | Light | Dark |
| --- | --- | --- |
| `textPrimary` on `surfaceCard` / `surfaceCanvas` | `#161920` on `#FFFFFF` **17.59:1** / on `#F6F7F9` **16.41:1** | `#F3F4F6` on `#1E222B` **14.47:1** / on `#161920` **15.98:1** |
| `textSecondary` on `surfaceCard` / `surfaceSubtle` | `#525A69` on `#FFFFFF` **6.94:1** / on `#EFF1F5` **6.14:1** | `#A1A8B5` on `#1E222B` **6.66:1** / on `#262B37` **5.92:1** |
| Primary filled action (`brandOnPrimary` on `brandPrimary`) | `#161920` on `#E85426` **4.80:1** | `#161920` on `#FF6B3D` **6.22:1** |
| Light link/action text delta (`brandOnPrimaryContainer`) | `#8C2D04` on `#FFFFFF` **8.43:1** / on `#F6F7F9` **7.86:1** | Dark links use `brandPrimary #FF6B3D` on `#1E222B` **5.63:1** |
| On primary container (`brandOnPrimaryContainer` on `brandPrimaryContainer`) | `#8C2D04` on `#FDEEE8` **7.45:1** | `#FFD6C4` on `#2E1E19` **11.91:1** |
| `statusActive` check/Active chip | `#0D5C40` on `#EAF7F2` **7.28:1** | `#34D399` on `#132B24` **7.81:1** |
| `statusProtected` (shields / This week open) | `#085475` on `#EAF6FC` **7.53:1** | `#4CC3F7` on `#162936` **7.44:1** |
| `statusAtRisk` / At risk chip | `#8C2D04` on `#FDEEE8` **7.45:1** | `#FF6B3D` on `#2E1E19` **5.64:1** |
| Streak family (`onWarningContainer` on streak container) | `#7A4B00` on `#FEF6E6` **6.89:1** | `#FDE68A` on `#2B2416` **12.34:1** |
| Error card (`onErrorContainer` on `errorContainer`) | `#7F1D1D` on `#FEF2F2` **9.16:1** | `#FECACA` on `#3F1515` **10.92:1** |
| Error button (`onError` on `error`) | `#FFFFFF` on `#C81E1E` **5.74:1** | `#1A0505` on `#F87171` **7.11:1** |
| `brandPrimary` on white (NOT used for body text) | `#E85426` on `#FFFFFF` **3.67:1** — below AA, replaced by delta above | n/a |
| UI borders (`borderStrong` on surface) | `#858E9E` on `#FFFFFF` **3.30:1** | `#6E7787` on `#1E222B` **3.53:1** |
| `textMuted` (not used for essential copy) | `#858E9E` on `#FFFFFF` **3.30:1** | `#6E7787` on `#1E222B` **3.53:1** |

- **Reduced motion:** respects `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; skeleton blocks become static; state changes remain clear.
- **Semantics:** headings (`Ritual`, `Habits`, `Reflections`, `Weekly reset`), separate merged counter labels, separate card vs check-in targets, `liveRegion` on loading/error/snackbar, decorative icons excluded, no composite value announced. Full details per screen contract.

## Platforms

- **Primary:** Native Mobile — Flutter (Dart), iOS & Android, Material 3 (`package:material_ui/material_ui.dart`), Light / Dark / System themes.
- **Breakpoints:**
  - Compact `< 600dp`: single-column `/ritual`, Habit Form sticky-footer scroll, Today single-column.
  - Medium `600..839dp`: `/ritual` centered `maxWidth: 720dp`; Habit Form centered `maxWidth: 600dp`; Today existing adaptive 2-column up to `960dp`.
  - Wide `>= 840dp`: `/ritual` centered `maxWidth: 1040dp` with two columns (Weekly Reset + Habits left, Reflections right); Habit Form centered `maxWidth: 600dp`.
- **Guard:** `/ritual`, `/habits/new`, `/habits/:id/edit`, `/pulse/write`, `/pulse/writings/:id` all remain behind the existing Device-Loss Disclosure GoRouter guard.

## Tool fallbacks

- **Penpot MCP:** Connected to `streak-app-designs` (`6dc54a08-32ae-8112-8009-288afd111cfa`). Built the new page via `execute_code`; exported every board with board-scoped `export_shape` (never page-scoped) and inspected PNGs. No existing approved page was modified.
- **Visual/browser verification:** No Flutter emulator or browser was run in this read-only design session. WCAG AA contrast ratios were computed mathematically from the exact token hex values in `slate-kinetic-tokens.json` / `streak_buddy_tokens.dart`; `2.0x` text scaling, soft-keyboard insets, TalkBack/VoiceOver traversal, real dynamic type, and device rendering must be verified in R6 Flutter widget tests. This is a documented degraded-assurance note, not a blocker to the text-first handoff.
- **No raster/illustration/prototype dependencies:** all visuals are native Penpot shapes/vectors with Space Grotesk, DM Sans, and Space Mono and inline SVG icon paths; no scripts, remote fetches, or new packages. The only generated assets are the five board PNG exports in `prototype/exports/`.

## Living profile updates

`.open-factory/domains/design-system.md` is intentionally **left untouched** in this design-only task. Once the user approves the boards and R6 ships, promote the exact entries in [system-delta.md](system-delta.md) → `## Living profile updates`:

1. Add Slice 5 page (`f4457407-fc3d-80df-8009-2cfa44541eb8`) and the 5 board IDs (+ frame IDs) listed above.
2. Add `/ritual` to Navigation (behind the Device-Loss Disclosure guard) and record the Today header `Ritual` pill entry point; keep `SbBottomNav` at three real tabs.
3. Add the implemented `Sb*` components (`SbHabitTypeSelector`, `SbReflectionHabitCard`, `SbRitualEntryPill`, `SbHabitStreakCounter`, `SbReflectionStreakCard`, `SbRitualHabitRow`, `SbWeeklyResetCard`, `SbRitualHabitsEmptyCard` — subset as built) and component deltas (`SbCheckInButton` reflection mode, `HabitFormScreen`, `TodayDashboardScreen`, `PulseWritingEditorScreen`).
4. Record invariants: reflection habit type create-only/immutable; `/ritual` separate **Habit Streak** vs **Reflection Streak** counters with no composite score and weekly reflection cadence (Mon–Sun, current week open, no shields); reflection check-in opens `/pulse/write`; idempotent date/check-in on create/extend; delete keeps both; check-in failure never rolls back writing; archived skipped; undo works as any check-in; Weekly Reset unread rule and all-caught-up actions; `/ritual` local-first/offline-capable with no offline placeholder; Light body-size link labels use `brandOnPrimaryContainer` (`#8C2D04`) for AA contrast instead of `brandPrimary` (`#E85426`, 3.67:1 on white).
5. Record Pitfalls learned: Penpot `createShapeFromSvg` returns `24x24` groups regardless of width/height (resize before positioning); compute pill/chip widths for icon + label + padding; avoid `brandPrimary` for Light body-size link text.

## Approval record — approved by user

- Approved: all 5 Slice 5 boards and their exported PNGs for R6 Flutter implementation.
- Confirmed: Today header `Ritual` pill as `/ritual` entry point (no fourth bottom-nav tab).
- Confirmed: post-save confirmation copy delta (`Reflection saved · Checked in` + `Undo` when a reflection habit check-in is recorded; `Saved privately` otherwise) and that Undo removes the check-in only while keeping the writing/activity date.
- Confirmed: Light-mode link/action color delta (`brandOnPrimaryContainer #8C2D04`) for new ritual/habit surfaces; global `TextButton` theme promotion optionally later.
