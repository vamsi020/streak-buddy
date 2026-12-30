# Screen — weekly-reset

> **Surface:** **Weekly Reset Card** (`SbWeeklyResetCard`) embedded at the top of the Unified Ritual Home `/ritual` ([ritual-home.md](ritual-home.md)); not a separate route or blocking modal.
> **Entry point:** Always visible on `/ritual` once local data loads (including the empty-habit and all-caught-up states). Back/route behavior is owned by `/ritual`.
> **Behaves offline:** Yes — the question pool comes from the cached/bundled `pulse_questions` catalog and writes are local-first; no network required.

## Purpose

- **Actor:** Habit Owner starting or closing a week's ritual on `/ritual`.
- **Job:** Take in a compact review of current habits and receive one gentle prompt from the unread cached question pool; when no unread question remains, still have a clear way to keep writing.
- **Observable success outcome:** The card shows a deterministic single unread suggestion (or an all-caught-up state), never a composite score; tapping **`Write about this`** opens the editor for that exact question; **`Free write`** / **`My writings`** keep writing reachable; nothing is marked read without a saved writing.

## Hierarchy and primary action

1. **Card shell (`SbHeroCard`, `22dp` radius):**
   - Top row: icon badge (`brandPrimaryContainer` + calendar/check icon) + title **`Weekly reset`** + right period meta **`MON–SUN`** (monospace).
   - **Habit review line:** small flame icon + summary of current habits:
     - `N active habit` / `N active habits` (active, non-archived habits);
     - when one or more reflection habits exist, append ` · M reflection habit` / ` · M reflection habits`;
     - when no active habits exist: **`No active habits yet`**.
     - Review line is informational only; it never shows a combined score.
2. **Suggestion state** (an unread question exists):
   - Eyebrow row: **`SUGGESTED QUESTION`** on the left; resolved family · topic label on the right (e.g., `Self-reflection · Mindfulness`, from cached questions/topics).
   - Nested prompt box (`surfaceSubtle`, `14dp` radius, `1dp` hairline): the question prompt verbatim (wraps up to 2–3 lines; never truncated).
   - Actions (`>= 48dp`):
     - **Primary filled:** **`Write about this`** → pushes `/pulse/write?questionId=<question.id>` (existing editor create mode with question header).
     - **Secondary text link/button:** **`All questions`** → pushes `/pulse/questions` (existing question browser).
3. **All-caught-up state** (no unread question, or pool has no active question):
   - Eyebrow row: **`WEEKLY RESET`** on the left; **`Question pool`** on the right.
   - Nested box: check-circle icon, title **`All caught up`**, body **`You've answered every question in the pool. Free write to keep your streak going.`**
   - Actions (`>= 48dp`):
     - **Primary filled:** **`Free write`** → pushes `/pulse/write` (create mode, no question).
     - **Secondary text link/button:** **`My writings`** → pushes `/pulse/writings` (extend existing; extensions count toward weekly reflection activity and check-in).
4. **Selection rule (deterministic, exactly one suggestion):**
   - Consider only `pulse_questions` rows where `active == true`.
   - Sort by `sort_order ASC`, tie-break `id ASC`.
   - Pick the first question that has **no local `pulse_writings` row** with `question_id == question.id`, regardless of `deleted_at` (soft-deleted writings still count as answered).
   - Drafts (`pulse_drafts`) never mark a question answered. Deleting a writing never makes its question unread again.
   - Saving a new writing for the suggested question (or an extension of an already-answered question) does not change which questions are already answered; after a new-question save, the next unread question becomes the suggestion on the next evaluation.
   - If no active question qualifies (all answered, or pool empty), switch to the all-caught-up state.
5. **No composite score:** The card must never add habits and reflections, show a “total ritual score,” or compare the two metrics. The habit review line is a count summary only.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Card spans the content width at the top of `/ritual`; prompt box spans inner width; actions sit side-by-side at 1.0x as shown. At `2.0x` text scaling (or narrow widths where labels do not fit), the primary button and secondary action wrap onto separate lines / stack vertically with `>= 8dp` gap; button width grows to content or full-width; no clipping. Prompt wraps freely; eyebrow row wraps if the meta label is long.
- **Medium (`600..839dp`):** Card spans the centered `720dp` content column; action row remains horizontal while both labels fit at the current text scale; otherwise wraps.
- **Wide (`>= 840dp`):** Card sits at the top of the left column of the `1040dp` two-column `/ritual` layout; intrinsic height; prompt wraps up to 3 lines; actions stay readable.
- **Mobile & Native (phone/tablet):**
  - **Touch targets and gestures:** `Write about this`, `All questions`, `Free write`, `My writings` are `>= 48x48dp` effective (text buttons padded to 48dp height/min width); no hover-only or gesture-only actions.
  - **Safe areas:** Owned by `/ritual` (`SafeArea`); card never overlaps system bars.
  - **Virtual keyboard:** N/A — the card does not open a keyboard; route push opens the editor.
  - **Orientation:** landscape/portrait reflow with wrapping; state preserved across rotation.
  - **Scroll behavior:** Part of `/ritual`'s single vertical scroll; no nested scroll inside the prompt box.
  - **Platform navigation:** Actions push routes; back returns to `/ritual` where the suggestion re-evaluates after saves/deletes; all routes are behind the Device-Loss Disclosure guard.
  - **Offline & permissions:** No permissions, no network; cached/bundled pool powers the suggestion offline. Cloud sync of writings does not affect local unread selection.
- **Dynamic type:** Prompt, habit review line, eyebrow row, and actions are unclipped at `TextScaler.linear(2.0)`; actions stack as needed; card grows intrinsically (no fixed height); prompt never ellipsized.

## States

- **initial:** When `/ritual` mounts, the Weekly Reset Card shows its **skeleton** as part of the `/ritual` loading state: card outline with icon/title/period blocks, review-line block, and nested prompt-box skeleton with two text-line blocks + button block. No fake prompt, no fake counts.
- **loading:** Skeleton state described above; no action buttons rendered yet; `Loading your ritual…` caption provides `liveRegion` feedback at screen level. No spinner inside the card; skeleton blocks are `ExcludeSemantics`.
- **success:**
  - **Suggestion variant:** habit review line + eyebrow row + prompt + `Write about this` + `All questions` render.
  - **All-caught-up variant:** habit review line + `WEEKLY RESET` / `Question pool` eyebrow row + check icon + `All caught up` + body + `Free write` + `My writings`.
- **empty:** Covered inside the card:
  - No active habits → habit review line **`No active habits yet`** while suggestion/caught-up content still works normally (a new user can still write).
  - No active questions in the cached pool → all-caught-up variant with `Free write` / `My writings` (no empty prompt box, no blank action area).
  - No unread questions → all-caught-up variant.
- **error:** No separate network error state on the card. If `/ritual`'s local read fails, the whole `/ritual` error state replaces the card with `SbErrorBanner` (`Couldn't load your ritual` + `Retry`); the card is not rendered with stale/fake content. If a question row is somehow missing/unresolvable, fall back to all-caught-up actions (Free write/My writings); never show a blank box or raw question ID as a prompt.
- **disabled:** No disabled resting state — the card is not interactive when loading (skeleton) and has no dead buttons. During the brief route push triggered by an action, a repeat tap must not push duplicate routes; the pressed action may show its standard pressed/disabled feedback until navigation takes over. Retry belongs to `/ritual`'s error state, not the card.

## Component mapping

- **Reused project components and tokens:**
  - `SbHeroCard` (`22dp` radius, hairline border, subtle theme-aware shadow/glow) for the card shell.
  - `SbSurfaceCard`/nested `Container` with `surfaceSubtle`, `borderHairline`, `radii.control` (`14dp`) for the prompt/caught-up box.
  - `FilledButton` (`>= 48dp`, `radii.control`) for **`Write about this`** / **`Free write`**; `TextButton` (padded `>= 48dp`, AA-safe foreground) for **`All questions`** / **`My writings`**.
  - `AppTheme.tabularFigures` not required for prompt copy but any count-like text (habit review counts) uses tabular numerals; `AppTheme.codeMono` label treatment for `MON–SUN` and eyebrow labels.
  - Tokens: `colors.surfaceCard` / `surfaceSubtle`, `borderHairline`, `brandPrimary` + `brandOnPrimary` (filled buttons), `brandPrimaryContainer` + `brandOnPrimaryContainer` (icon badge; Light text links use `brandOnPrimaryContainer` for AA), `statusActive` palette (caught-up check icon), `textPrimary`, `textSecondary`, `spacing.*`, `radii.heroCard`/`control`, `spacing.touchMin`.
- **Proposed new component (provisional — see `system-delta.md`):**
  - **`SbWeeklyResetCard`** — **Deviation:** dedicated hero card component rather than reusing a generic `SbSurfaceCard` with ad-hoc rows. **Rationale:** consistent habit-review + suggestion/all-caught-up structure, deterministic unread-question presentation, `2.0x` button wrapping, and a single place for the no-composite-score rule. Accepts either a resolved `PulseQuestion?` or the active-question list + answered IDs from a pure-Dart selector (`firstUnreadQuestion`).

## Interaction and accessibility

- **Focus:** Card is placed after the app-bar back action and before the Habits section. Focus order: card content is read in order (title/period → habit review line → eyebrow/meta → prompt/caught-up block → primary action → secondary action); `Write about this`/`Free write` is first actionable, `All questions`/`My writings` second. Focus ring `>= 3:1`; no focus trap; after navigating to the editor and returning, focus restores to the originating action or card.
- **Keyboard:** Tab reaches both actions in order; `Enter`/`Space` activates; no custom shortcuts; `Escape` not hijacked; `.`/`route` behavior owned by `/ritual`.
- **Pointer/touch:** Primary and secondary actions `>= 48x48dp`; at `2.0x` they stack and each remains `>= 48dp` tall; no hover-only affordances; pressed state uses standard M3 feedback; text links use padded hit areas.
- **Labels/semantics:**
  - Card container has one coherent group label, e.g.:
    - Suggestion: **"Weekly reset. `<N>` active habits, `<M>` reflection habits. Suggested question: `<prompt>`, `<family>`, `<topic>`. Write about this. All questions."** (when M = 0 omit reflection clause; when N = 0 use `"No active habits yet"`).
    - All caught up: **"Weekly reset. `<N>` active habits, `<M>` reflection habits. All caught up. You've answered every question in the pool. Free write. My writings."**
  - Eyebrow `SUGGESTED QUESTION` / `WEEKLY RESET` and `Question pool` are part of reading order; `MON–SUN` announced as period. The title **Weekly reset** is a heading (`Semantics(header: true)`).
  - Actions keep their own button semantics/labels (`Write about this`, `All questions`, `Free write`, `My writings`); do not duplicate card text into button labels. Caught-up check icon is decorative/excluded because title + body carry the meaning.
  - No `unread` technical term is exposed to users; screen-reader labels use `Suggested question` / `All caught up`.
- **Contrast:** All text passes AA `>= 4.5:1` in Light and Dark: prompt/title `textPrimary` on `surfaceCard`/`surfaceSubtle` (>= 17.59 Light / >= 14.47 Dark); body/review line `textSecondary` (>= 6.14 Light / >= 5.92 Dark); primary button label `brandOnPrimary` on `brandPrimary` (4.80 / 6.22); secondary links in Light use `brandOnPrimaryContainer #8C2D04` on `surfaceCard`/`surfaceSubtle` (8.43 / 7.45) and Dark use `brandPrimary #FF6B3D` on `#1E222B` (5.63); caught-up check icon uses `statusActive` foreground on `surfaceSubtle` (>= 7.28 Light / 7.81 Dark or icon contrast >= 3:1). Never color alone: icon + title + body for caught-up; prompt text + eyebrow for suggestion.
- **Reduced motion:** Skeleton static under reduced motion; card state transitions (when the suggestion changes to all-caught-up or next question after returning) snap instantly with `MediaQuery.disableAnimationsOf(context)`; route pushes follow reduced-motion platform behavior; no auto-advance/carousel motion exists.

## Acceptance checks

- [ ] Weekly Reset Card appears at the top of `/ritual` in loaded states (including empty habits and all-caught-up); it is never a blocking modal and never auto-marks a question read.
- [ ] Habit review line shows `<N> active habits` + reflected ` · M reflection habit(s)` when present; `No active habits yet` when zero; never shows a composite score.
- [ ] Suggestion state shows `SUGGESTED QUESTION`, family · topic meta, verbatim prompt, and actions `Write about this` → `/pulse/write?questionId=<id>` and `All questions` → `/pulse/questions`.
- [ ] Selection is the first active question by `sort_order ASC, id ASC` with no local `pulse_writings` row for its `question_id` — including soft-deleted writings as answered; drafts do not count.
- [ ] All-caught-up state shows `All caught up` + exact body copy and actions `Free write` → `/pulse/write` and `My writings` → `/pulse/writings`; rendered when all questions are answered or the cached pool has no active questions.
- [ ] Saving a new writing for the suggested question advances the suggestion on the next evaluation; deleting that writing does not make it unread again.
- [ ] Loading shows a card skeleton with no fake prompt/counts; `/ritual` read failure replaces the card with `Couldn't load your ritual` + `Retry`, never stale content.
- [ ] All actions `>= 48x48dp`; actions wrap/stack and text remains unclipped at `TextScaler.linear(2.0)` in Light and Dark; Light secondary link color meets AA; works offline from the cached/bundled pool.
- [ ] Screen reader announces the combined card label including the exact prompt or `All caught up`, and separate button labels; caught-up icon is not duplicated in semantics.
