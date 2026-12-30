# Screen — ritual-home

> **Route:** `/ritual` (`AppRoutes.ritual`), behind the existing Device-Loss Disclosure GoRouter guard.
> **Entry points:** Today (`/`) header **`Ritual`** pill (`calendar` icon + `Ritual`, `SbRitualEntryPill`); native back returns to Today. No fourth bottom-navigation tab (`SbBottomNav` remains `Today`, `Badges`, `Profile`).
> **Behaves offline:** Yes — fully local-first. Reads local habits/streaks, `reflection_activity_days`, and the cached/bundled `pulse_questions` pool. No network call is required and there is no offline placeholder; only a local read failure shows the error state with **Retry**.

## Purpose

- **Actor:** Habit Owner reviewing their ritual on `/ritual`.
- **Job:** See **Habits** and **Reflections** as two clearly distinct sections with separate streak counters — never summed or blended — review the weekly reset suggestion/prompt, and move to adding a habit, opening a habit detail, writing/extending a reflection, or reviewing My Writings.
- **Observable success outcome:** **Habit Streak** (habit engine only) and **Reflection Streak** (weekly reflection engine only) are rendered as distinct counters in separate sections; the Weekly Reset Card shows either one unread cached-pool question or an all-caught-up state; there is no composite score anywhere; empty, loading, and local-error states are truthful and usable.

## Hierarchy and primary action

1. **Top App Bar:** Back (`/`), title **`Ritual`** (`Semantics(header: true)`), subline **`Habits and reflections, tracked separately.`** No account/credential controls.
2. **Weekly Reset Card (`SbWeeklyResetCard`, top hero):** Weekly reset (`MON–SUN`), habit review line (`<N> active habits` + ` · <M> reflection habit(s)` when M > 0, or **`No active habits yet`**), and either the suggestion state or all-caught-up state. Full behavior contract: [weekly-reset.md](weekly-reset.md). Primary actions: **`Write about this`** (`/pulse/write?questionId=<id>`) or **`Free write`** (`/pulse/write`), plus secondary **`All questions`** (`/pulse/questions`) / **`My writings`** (`/pulse/writings`).
3. **Habits section (separate Habit Streak counter):**
   - Section header **`Habits`** (`Semantics(header: true)`) with **`+ Add habit`** action (`/habits/new`).
   - **Habit Streak counter card (`SbHabitStreakCounter`):**
     - Emoji-free flame icon box in the existing streak/warning palette (`warningContainer` + `onWarningContainer`), eyebrow **`HABIT STREAK`**.
     - Large tabular current value with unit from the leading active habit's frequency: e.g., **`8 days`** or **`3 weeks`** (singular `1 day` / `1 week`).
     - Right meta: **`<N> active habits`** (or `1 active habit`), and **`Best <N> day(s)` / `Best <N> week(s)`** (`max(longestStreak)`).
     - **Derivation (exactly one counter, `StreakEngine` only):** active (non-archived, non-deleted) habits only; leading habit = active habit with highest `currentStreak` (first in Today's active ordering on ties); unit from that habit's `frequencyType`; `Best` = highest `longestStreak` among active habits; count = active habits length. **Never includes reflection weeks.**
   - **Compact habit rows (`SbRitualHabitRow`):** one row per active habit (including reflection habits, and duplicate reflection habits synced from multiple devices): icon box (ocean pen for reflection habit; the habit's accent icon for standard habits), title, meta line, `SbStatusChip` (icon + text), trailing chevron. Meta examples: reflection habit **`Reflection habit · 4 day streak`**; standard daily **`Daily · 8 day streak`**; weekly **`Weekly · 3 week streak`**. Row tap opens `/habits/:id`. No check-in control on these rows (check-ins remain on Today / editor).
   - **Empty Habits state (`SbRitualHabitsEmptyCard`):** shown when there are zero active habits; the Habit Streak counter is omitted (never shows a fake `0 days`): centered plus icon box, title **`No habits yet`**, body **`Create a habit or add a reflection habit to get started.`**, outlined button **`Create habit`** (`/habits/new`).
4. **Reflections section (separate Reflection Streak counter):**
   - Section header **`Reflections`** (`Semantics(header: true)`) with **`My writings`** action (`/pulse/writings`).
   - **Reflection Streak card (`SbReflectionStreakCard`):**
     - Ocean pen icon box (`ocean` container + `onContainer`), eyebrow **`REFLECTION STREAK`**.
     - Large tabular value **`N weeks`** (`0 weeks`, `1 week`, `N weeks`) from pure-Dart `ReflectionStreakEngine` (consecutive local Mon–Sun weeks with at least one activity date; current week stays open until it ends; **no shields**).
     - Right meta: **`MON–SUN`** and **`No shields`**.
     - Helper line variants: **`One writing each Mon–Sun week keeps it going.`** (streak >= 1, current week counted); **`Write once by Sunday to keep it going.`** (streak >= 1, current week open); **`Write once this week to start your streak.`** (streak = 0, current week open).
     - Week-status pill: **`This week counted`** (active check-circle palette) when the current local week has >= 1 activity date; **`This week open`** (protected clock palette) when it does not. Icon + text always.
     - Trailing action **`Free write`** opens `/pulse/write`.
   - The reflection counter never adds to, subtracts from, or is compared with the Habit Streak counter. No composite score, total, or blended progress bar exists anywhere on this screen.
5. **`Kept separate` note (shown in empty state):** neutral `SbInfoBanner` with info icon, title **`Kept separate`**, body **`Your habit streaks and reflection streak are never combined.`**
6. **Primary actions by section:** Weekly Reset primary (`Write about this` or `Free write`); Habits `+ Add habit` / `Create habit` / row detail; Reflections `Free write` / `My writings`. No destructive actions on this screen.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scroll (`20dp` side padding per approved frames); Weekly Reset Card, Habit Streak counter, habit rows, empty Habits card, Reflection Streak card, and optional note stack in the exact order above; cards grow intrinsically with wrapped text; no fixed heights; one vertical scroll owner; back returns to Today preserving its scroll where feasible.
- **Medium (`600..839dp`):** Centered content `maxWidth: 720dp`; cards span the centered column; habit rows may pair two-across only if each cell stays `>= 320dp` and text/status still wrap; otherwise single column. Weekly Reset Card stays full content width; Reflections section stays below Habits (clear separation).
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two-column layout — left column carries Weekly Reset Card + Habits section; right column carries Reflections section — so both counters remain independently visible; reading/semantics order remains Weekly Reset → Habits → Reflections. Sections never merge into one score/card.
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** single-pane push route on phone; tablet uses medium/wide breakpoints; back/push preserves Today state.
  - **Touch targets and gestures:** back, `+ Add habit`, `All questions`, `My writings`, `Free write`, `Write about this`, `Create habit`, `Retry`, and habit rows are all `>= 48x48dp` effective; text links receive `minHeight: 48` padded hit areas; no drag/swipe-only action.
  - **Safe areas:** `SafeArea` top/bottom; bottom content clears the home indicator; no bottom nav or FAB on this pushed route.
  - **Virtual keyboard:** N/A — no text input on `/ritual`; no keyboard opens.
  - **Orientation:** portrait/landscape reflows; cards wrap; scroll position preserved; two-column wide layout collapses gracefully.
  - **Scroll behavior:** one vertical scroll owner; nested cards are not independently scrollable.
  - **Platform navigation:** native back returns to Today; `AppRoutes.ritual` is behind the Device-Loss Disclosure guard; no credential flow.
  - **Offline & permissions:** no permissions; no network; no offline error card. If the cached/bundled catalog has no active questions, the Weekly Reset Card renders its all-caught-up actions (see weekly-reset).
- **Dynamic type:** verified unclipped at `TextScaler.linear(2.0)` in Light and Dark. Habit rows put status chip on a wrapped line when needed; counter right meta moves below the value; helper lines and prompts wrap; link hit areas remain `>= 48dp`.

## States

- **initial:** Route mounts; show loading skeleton (no counters yet) while local habit/streak/reflection/activity/question data resolves. App bar title/subline visible; no fake numbers.
- **loading:** Skeleton layout matching final hierarchy — Weekly Reset card skeleton (icon, title, review line, nested prompt box), Habit counter skeleton, two habit-row skeletons, Reflections card skeleton — plus caption **`Loading your ritual…`** (`liveRegion: true`, calm, no fake counts). Skeleton blocks use `surfaceSubtle` on cards, `borderHairline` for structure; no shimmer requirement; respects reduced motion. No interactive links during loading (skeleton only).
- **success:** Two independent counters render:
  - Populated: Habit Streak value + active count + best; habit rows; Reflection Streak value + week-status pill + helper; Weekly Reset suggestion or all-caught-up card.
  - All-caught-up variant: same sections with Weekly Reset in all-caught-up state.
  - Week-open variant: Reflection Streak shows `This week open` + correct helper while preserving streak value (current week stays open).
- **empty:** No active habits: Habits section shows **No habits yet** empty card and omits the Habit Streak counter; Reflection Streak shows **`0 weeks`** + **`This week open`** + **`Write once this week to start your streak.`**; Weekly Reset still suggests an unread question when one exists; bottom **`Kept separate`** note renders. No `0 days` habit counter; no fake data.
- **error:** Local database read failure replaces data with `SbErrorBanner`-style card: title **`Couldn't load your ritual`**, message **`There was a problem reading your local habits and reflections. Nothing was changed — please try again.`**, **`Retry`** button (`>= 48dp`, error palette), and reassurance **`Your data is still on this device — nothing was changed.`** No sections or Weekly Reset card are staged; no cached/fake numbers; no stack traces. Switching to the error state is announced via `liveRegion`.
- **disabled:**
  - While **Retry** is in flight it is disabled (`onPressed: null`, progress shown, border contrast `>= 3:1`) and duplicate taps are ignored.
  - Weekly Reset actions are absent when loading/error; when present they are enabled (no dead interactive-looking controls). Habit rows and section links are not shown while loading/error.
  - During a navigation push, repeated taps are guarded (no duplicate routes); rows remain visually enabled but do not stack pushes.
- **offline (surface-specific):** Not a distinct degraded state — `/ritual` is fully local-first and renders success/empty/loading/error identically with no network. The Weekly Reset Card uses the cached/bundled `pulse_questions` pool; cloud activity-date sync is deferred without blocking counters.

## Component mapping

- **Reused project components and tokens:**
  - `SbSurfaceCard` (`18dp` radius, hairline border) for habit counter, habit rows, reflection streak card, empty card, skeleton cards; `SbHeroCard` (`22dp` radius) for Weekly Reset Card; `SbInfoBanner` (neutral) for `Kept separate`; `SbErrorBanner` for load error; `SbStatusChip` for row status; `SbErrorBanner`-style `Retry` button; `AppTheme.tabularFigures` on every streak value/counter; `AppTheme.codeMono` label treatment for eyebrows (`HABIT STREAK`, `REFLECTION STREAK`, `MON–SUN`, `SUGGESTED QUESTION`, `WEEKLY RESET`).
  - Tokens: `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `warning`/`warningContainer`/`onWarningContainer` (streak family), `habitAccents['ocean']`, `statusActive`/`statusProtected` palettes, `error`/`errorContainer`/`onErrorContainer`, `textPrimary`, `textSecondary`, `spacing.*`, `spacing.touchMin`, `radii.card`/`heroCard`/`control`/`pill`/`iconBox`.
- **Proposed new components (provisional — see `system-delta.md`):**
  - **`SbHabitStreakCounter`** — Habits section counter (tabular habit streak + active count + best). **Rationale:** distinct, non-composite Habit Streak metric.
  - **`SbReflectionStreakCard`** — Reflections section weekly counter + week-status pill + `No shields` + `Free write`. **Rationale:** reflection streak has different cadence and no shields; must never be visually or semantically blended with habits.
  - **`SbRitualHabitRow`** — compact tappable row with reflection-habit meta; no check-in control. **Rationale:** `/ritual` is a review/overview home; rows remain consistent with habit cards but simpler.
  - **`SbWeeklyResetCard`** — hero card with suggestion/all-caught-up states; full contract in [weekly-reset.md](weekly-reset.md).
  - **`SbRitualHabitsEmptyCard`** — empty Habits state card.
  - **`SbRitualEntryPill`** — Today header entry to `/ritual`.
- **Existing screens touched:** `TodayDashboardScreen` adds `SbRitualEntryPill`; `PulseWritingEditorScreen` records activity + reflection check-in after save; `HabitFormScreen` adds `SbHabitTypeSelector`; router adds `/ritual`.

## Interaction and accessibility

- **Focus:** Back → Weekly Reset Card heading/actions in visual order (`Write about this`/`Free write`, then secondary) → `+ Add habit` → habit rows in order → empty card `Create habit` if applicable → `My writings` → `Free write`. On wide two-column layout, focus follows the documented reading order (Weekly Reset → Habits → Reflections); visible focus ring `>= 3:1`; no focus traps.
- **Keyboard:** Full `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activate links/buttons/rows; no keyboard-only inaccessible actions; `Escape` not hijacked; native back (`Esc`/browser back where supported) returns to Today.
- **Pointer/touch:** Pressed/ink states on rows and buttons; `>= 48x48dp` targets; row separation `>= 8dp`; no hover-only content; text links padded to 48dp height; no nested gesture conflicts.
- **Labels/semantics:**
  - Title **Ritual** is `Semantics(header: true)`; subline descriptive.
  - Section headers **Habits** and **Reflections** are headers; counter cards are semantic containers with merged labels:
    - Habit: **"Habit Streak, `<value>`. Best `<N> day(s)/week(s)`. `<N>` active habit(s)."**
    - Reflection: **"Reflection Streak, `<N>` week(s). `<This week counted | This week open>`. `<helper>`. No shields."**
  - Habit row merged button label: **"`<title>`, `<meta>`, status `<status>`. Double tap to open habit details."**; chevron excluded.
  - Weekly Reset Card semantics in [weekly-reset.md](weekly-reset.md).
  - Loading caption and error state are `liveRegion: true` on transition; loading skeleton blocks excluded from semantics and expose only the caption.
  - The `Kept separate` note announces as `"Kept separate. Your habit streaks and reflection streak are never combined."`
  - Decorative icons excluded where text duplicates meaning; no composite number exists to announce.
- **Contrast:** All pairs meet WCAG AA (see `system-delta.md`): both counters use `textPrimary` on `surfaceCard` (17.59:1 Light / 14.47:1 Dark); eyebrows `textSecondary` (6.94 / 6.66); streak icons use `onWarningContainer`-on-streak container (6.89 / 12.34) and ocean on-container (7.53 Light / high Dark); status pills `>= 5.64:1`; links in Light use `brandOnPrimaryContainer #8C2D04` (7.86–8.43:1) instead of `brandPrimary #E85426` (3.67:1 on white); error card ratios `9.16 / 10.92`. Status is always icon + text; never color alone.
- **Reduced motion:** Skeleton animation (if any), card expand/refresh, and route transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; skeletons are static blocks when reduced motion is on; no essential information depends on motion.

## Acceptance checks

- [ ] `/ritual` is reachable from the Today header **`Ritual`** pill, is protected by the Device-Loss Disclosure guard, back returns to Today, and no fourth bottom-nav tab is introduced.
- [ ] **Habits** and **Reflections** appear as distinct sections; **Habit Streak** and **Reflection Streak** render as separate counters with distinct labels, palettes, and values; **no composite score / blended total** appears in UI or semantics.
- [ ] Habit Streak uses `StreakEngine` active habits only (leading current streak + unit, active count, best streak); Reflection Streak uses `ReflectionStreakEngine` weeks only (Mon–Sun cadence, current week open, no shields).
- [ ] Reflection habit rows show `Reflection habit · …` meta; rows open `/habits/:id`; `/ritual` rows have no check-in controls; archived habits are excluded.
- [ ] Empty state shows **`No habits yet`** card with **`Create habit`**, omits the Habit Streak counter, shows **`0 weeks`** + **`This week open`** + `Write once this week to start your streak.`, keeps Weekly Reset suggestion, and shows **`Kept separate`** note.
- [ ] Loading shows skeletons + `Loading your ritual…` with no fake numbers; local read error shows **`Couldn't load your ritual`** + **`Retry`** + reassurance; no offline placeholder is shown because `/ritual` works offline.
- [ ] Habit rows, buttons, links, and back/actions are `>= 48x48dp`; content is unclipped at `TextScaler.linear(2.0)` in Light and Dark; Light links use the AA-safe `brandOnPrimaryContainer` token.
- [ ] Weekly Reset Card matches [weekly-reset.md](weekly-reset.md) in suggestion and all-caught-up states and works from the cached/bundled pool offline.
- [ ] Screen reader traversal reads Weekly Reset → Habit Streak/counter → habit rows → Reflection Streak counter; no blended value is announced; state changes use `liveRegion`.
