# Screen — group-overview

> **Route:** `/groups/:id` (`AppRoutes.group`), behind the Device-Loss Disclosure guard.
> **Entry points:** Group card on `/groups`, create/join confirmation, or guarded deep link. Native back returns to `/groups`.
> **Cloud requirement:** Cached overview is readable offline with a truthful last-update time; management (invite, edit, relink, leave) requires connection + cloud sync (anonymous is enough).

## Purpose

- **Actor:** Active member (owner or member) of a habit-only group.
- **Job:** See the shared all-members streak and team shield pool, understand whether the current daily/weekly period is still open or final, check their own link and progress by pseudonymous handle, and reach owner-only invite/edit controls or their own change-habit/leave actions.
- **Observable success outcome:** Shared streak and team shield count are rendered with tabular numerals and icon+text status; per-handle progress shows check-in dates only (never habit titles, rankings, chat, or reflection content); the open period is explicitly labeled `Waiting for the day/week to end everywhere`; personal streak and shields are visibly separate and untouched.

## Hierarchy and primary action

1. **Top App Bar:** Back (`/groups`), group name (1–48, `Semantics(header: true)`), meta line **`Owner · 4 members · Daily`** or **`Member · 3 members · Weekly · 4-day target`**. Owner-only **Invite** and **Edit** icon/text actions (`>= 48dp`), plus overflow with **Leave group** (`>= 48dp`). Non-owners have no Invite/Edit entry; **Leave group** remains available in overflow.
2. **Contextual banner (when applicable, directly under app bar):**
   - **Cloud sync off:** `Cloud sync is off` + `Turn on cloud sync`; management withheld.
   - **Offline cached:** `Offline · showing cached details` + **`Last updated <relative or exact local time>`**; management withheld with stated reason.
   - **Relink needed:** see `leave-and-relink.md` (Journey 6).
3. **Shared streak hero card (`SbHeroCard`):**
   - Eyebrow **`SHARED STREAK`** (mono label), flame icon box in streak palette.
   - Large tabular value **`12 days`** / **`3 weeks`** (singular `1 day` / `1 week`; `0 days` / `0 weeks` at start). `FontFeature.tabularFigures()`.
   - Icon + text status chip: **`On track`** (check-circle), **`Shield used`** (shield), **`Start fresh`** (restart-alt), or **`Waiting for the day to end everywhere`** / **`Waiting for the week to end everywhere`** (clock).
   - **Team shields** pill: shield icon + tabular **`2 / 3 shields`** (start 1, cap 3; +1 after 7 consecutive completed daily or 2 completed weekly periods).
   - Calm caption: **`Shared streak and team shields belong to the group.`** Never display personal streak/shield values in this card.
4. **Current period & progress card (`SbSurfaceCard`):**
   - Period header: **`Today`** (daily) or **`This week · Mon–Sun`** (weekly) with tabular date range.
   - Finality line:
     - Open daily: **`Waiting for the day to end everywhere`** — *"Results are final after 12:00 UTC the next day."* (clock icon + text).
     - Open weekly: **`Waiting for the week to end everywhere`** — *"Results are final after 12:00 UTC the next day."*
     - Final completed: **`Everyone completed the period`** (check-circle icon + text).
     - Final shielded: **`A team shield covered the missed period`** (shield icon + text; **no named member, no blame**).
     - Final unshielded: **`Start fresh`** (restart-alt icon + text; *"The group streak starts again. Your personal streak is unchanged."*).
   - **Per-handle progress list** in stable **alphabetical handle order** (never sorted by completion count or streak): one row per required member with pseudonymous `display_handle`, state icon + label (**`Checked in today`** / **`Not yet`** / **`Relink needed`**), and for weekly a tabular **`2 of 4 days`** count. Each row shows only handle + check-in dates; no habit title, notes, rank number, or percentage score.
   - Member-count line: **`4 members · 3–8 suggested · max 8`**; for owner with `< 3` members add **`Invite friends with your code`** linking to Invite controls.
   - Footer reassurance: **`Your personal streak is tracked separately and never changes here.`**
5. **Your linked habit card (`SbSurfaceCard`, own data only):**
   - Habit icon box + **your own** personal habit title, cadence, and **`Change habit`** (`>= 48dp`).
   - Privacy note: **`Other members don't see this habit's name — only your handle and the days you check in.`**
   - When relink is needed, this card is replaced by the `Relink your habit` banner (`leave-and-relink.md`).
6. **Owner invite controls (`Invite` / invite card):** see `invite-controls.md`; non-owners see no code or owner controls.
7. **Destructive action:** **Leave group** in overflow → confirmation sheet (`leave-and-relink.md`); `>= 48dp`, separated from owner actions.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single column, `20dp` horizontal padding, vertical order as listed; hero card, period card, linked-habit card, and invite card stack; one vertical scroll owner.
- **Medium (`600..839dp`):** Centered column `maxWidth: 720dp`; hero card full width; per-handle progress remains a single vertical list (alphabetical order, no rank columns); linked-habit and invite cards may sit two-across only if each is `>= 320dp` and wraps cleanly.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two columns — left: shared streak hero + current period/progress; right: your linked habit + invite controls (owner) / member guidance; reading/semantics order stays hero → period → linked habit → invite. No table-style leaderboard layout at any width.
- **Mobile & Native:**
  - **Phone vs tablet:** single-pane pushed route on phone; constrained/two-column on tablet; back returns to `/groups` preserving scroll.
  - **Touch targets and gestures:** back, Invite, Edit, overflow, `Change habit`, `Choose a habit`, `Copy code`, `Create new invite code`, `Revoke`, `Leave group`, `Retry`, `Turn on cloud sync`, and `Create a habit` are all `>= 48x48dp`; no swipe-to-leave or gesture-only controls.
  - **Safe areas:** `SafeArea` top/bottom; bottom content clears home indicator; no `SbBottomNav` on this pushed route.
  - **Virtual keyboard:** No text input on this surface; code entry lives in Join and group edit fields follow the `create-group.md` keyboard rules.
  - **Orientation:** portrait/landscape reflows to the breakpoint layout; scroll position preserved; no horizontal scroll.
  - **Scroll behavior:** one vertical owner; per-handle list scrolls with the page (not a nested scroll view).
  - **Platform navigation:** native back returns to `/groups`; guarded deep link `/groups/:id` works when authenticated and member-scoped; `not_member` returns with calm explanation.
  - **Offline & permissions:** no OS permissions; cached read works offline with last-update banner; derived streak/shield recompute locally from cached history and can be corrected by a later `groups_pull`.
- **Dynamic type:** Unclipped at `TextScaler.linear(2.0)` in Light and Dark: hero value + shields + status chip wrap via `Wrap`, per-handle rows place state below the handle when narrow, long 48-char group names wrap in the app bar without clipping actions, date range and helper lines wrap, no fixed card heights.

## States

- **initial:** Route mounts; render loading skeleton for the hero, period/progress card, and linked-habit card with no fake streak/shield numbers.
- **loading:** Skeleton layout matching final hierarchy (eyebrow + large value block + pill skeletons; period header + 3 handle-row skeletons; linked-habit skeleton) with caption **`Loading your group…`** (`liveRegion: true`). No interactive management controls during load. On pull-to-refresh, keep existing cached content visible with a subtle inline progress indicator and disable duplicate refresh (not a full-screen skeleton).
- **success:** Hero, finality line, per-handle list, own linked-habit card, and owner invite controls (if owner). All four finality variants (`Everyone completed the period`, `A team shield covered the missed period`, `Start fresh`, `Waiting for the day/week to end everywhere`) are valid success sub-states; late syncs update derived values in place.
- **empty:** A valid group always has at least one active member (the owner), so there is no zero-member overview. Empty/near-empty sub-states are: **owner alone** (`1 of 8 members` + **`Invite friends with your code`**), **no active invite code** (invite card offers `Create new invite code`), and **no linkable habit for relink** (`No habits you can link yet` + `Create a habit` in `leave-and-relink.md`).
- **error:** Local read failure → `SbErrorBanner`-style card: **`Couldn't load this group`**, *"There was a problem reading your cached group details. Your personal habits are untouched — please try again."*, **`Retry`** (`>= 48dp`), and reassurance **`Your data is still on this device — nothing was changed.`** No fake numbers; `liveRegion` announcement. Membership/authorization errors (`not_member`) → **`You're no longer a member of this group.`** with **`Back to groups`**; `not_owner` → owner controls hidden and no technical error shown to members.
- **disabled:** Management actions (Invite, Edit, Change habit, Create/Revoke invite, Leave group) are **withheld** — not rendered as dead buttons — when cloud sync is off or offline, replaced by the contextual banner's stated reason. `Retry` disabled while in flight; duplicate taps on any action ignored; `Leave group` disabled while a leave request is in flight.
- **offline (surface-specific):** **`Offline · showing cached details`** + **`Last updated <relative or exact local time>`** banner; derived shared streak/shields and progress read from cached history and are labeled as cached; no management controls.
- **cloud-sync-off (surface-specific):** **`Cloud sync is off`** + **`Turn on cloud sync`** banner; cached overview readable; management controls withheld.
- **waiting (surface-specific):** Open period before 12:00 UTC on the day after its last date shows **`Waiting for the day to end everywhere`** (daily) or **`Waiting for the week to end everywhere`** (weekly) with clock icon + text and the 12:00 UTC finality explanation; no premature `Start fresh` or `Shield used` claim. A late sync can correct the derived state after the period closes.
- **relink-needed (surface-specific):** See `leave-and-relink.md`; `Relink your habit` banner + `Choose a habit`, with `Relink needed` on the member's own progress row.

## Component mapping

- **Reused project components and tokens:** `SbHeroCard` (shared streak hero, `22dp` radius), `SbSurfaceCard` (period/progress, own linked habit, invite card, skeletons), `SbInfoBanner` (cloud-off, offline cached, relink, owner-alone guidance), `SbErrorBanner` (read error + `Retry`), `SbStatusChip` (icon+text period status and per-handle state), `SbShieldPill` (team shields), `AppTheme.tabularFigures` (streak, shields, weekly `N of M days`, member count, date range), `AppTheme.codeMono` eyebrow labels, `context.sbLinkColor`, `spacing.*`, `spacing.touchMin`, `radii.heroCard`/`card`/`control`/`iconBox`/`pill`, streak (`warning`) and shield (`statusProtected`) palettes.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, streak `warning`/`warningContainer`/`onWarningContainer`, `statusProtected` shield palette, `statusActive`/`statusBroken` chip palettes, `error`/`errorContainer`/`onErrorContainer`, `AppTheme.tabularFigures`, `AppTheme.codeMono`, `spacing.*`, `spacing.touchMin`, `radii.heroCard`/`card`/`control`/`iconBox`/`pill`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbSharedStreakHero` (tabular shared streak + team shields + icon/text status), `SbGroupPeriodCard` (finality line + alphabetical per-handle progress + 12:00 UTC explanation), `SbLinkedHabitCard` (own habit only + privacy note + Change habit), `SbGroupContextBanner` (cloud-off / offline-cached / relink-needed variants), `SbGroupPrivacyBanner`, `SbCloudSyncRequiredBanner`. **Rationale:** reuse-or-deviation decision — compose `SbHeroCard`/`SbSurfaceCard`/`SbInfoBanner`/`SbStatusChip`/`SbShieldPill` into group-specific widgets so derived group metrics stay strictly separate from personal streak widgets.

## Interaction and accessibility

- **Focus:** Back → Invite (owner) → Edit (owner) → overflow → contextual banner action (`Turn on cloud sync` / `Choose a habit` / `Retry`) → shared streak hero (non-focusable) → period status → per-handle rows (non-focusable text, read in order) → `Change habit` → `Copy code` / `Create new invite code` / `Revoke` (owner) → `Leave group`. On wide two-column layout, focus follows the documented reading order. Visible focus ring `>= 3:1`; no traps.
- **Keyboard:** Full `Tab`/`Shift+Tab`; `Enter`/`Space` activate buttons and overflow items; `Escape` dismisses confirmation sheets and returns focus to their trigger; native back returns to `/groups`; no keyboard-only inaccessible content.
- **Pointer/touch:** Pressed/ink feedback on all buttons and overflow; `>= 48x48dp` targets; `>= 8dp` separation between adjacent actions; destructive `Leave group` separated from owner controls; no hover-only reveal or gesture-only controls.
- **Labels/semantics:**
  - Group name is `Semantics(header: true)`; `SHARED STREAK` and `INVITE CODE` are eyebrows/headers; `Today` / `This week · Mon–Sun` is a section header.
  - Hero merged label: *"Shared streak, `<N> days/weeks`, status `<status>`, `<N>` of 3 team shields. Shared streak and team shields belong to the group."* No personal metric is announced here.
  - Period card announces finality copy + 12:00 UTC explanation + *"`<N>` members"* + each handle's merged row label: *"`<handle>`, `<Checked in today | Not yet | Relink needed>`[`, <N> of <M> days`]."* Handles are announced in alphabetical order with no rank or ordinal.
  - Own linked-habit card announces *"Your linked habit: `<title>`, `<cadence>`. Change habit. Other members don't see this habit's name — only your handle and the days you check in."*
  - Offline banner announces *"Offline, showing cached details. Last updated `<time>`."* Loading caption, error banner, and confirmation snackbars use `liveRegion: true`; decorative icons excluded where text already conveys meaning.
- **Contrast:** WCAG AA `>= 4.5:1` text and `>= 3:1` UI borders/focus in Light and Dark (see `system-delta.md` ratio table). Light link/action labels use `brandOnPrimaryContainer` (`#8C2D04`, 7.86–8.43:1); `brandPrimary` only for filled CTA and non-text accents; `textMuted` never for essential copy. Status is always icon + text; shields always icon + `N / 3` text.
- **Reduced motion:** Skeleton, pull-to-refresh, sheet, and route transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; skeletons become static blocks; state changes remain clear.

## Acceptance checks

- [ ] `/groups/:id` is behind the Device-Loss Disclosure guard; back returns to `/groups`; no 4th bottom-nav tab.
- [ ] Shared streak and team shields use tabular numerals and appear only as group-level metrics; no personal streak/shield value is mixed in or announced in the hero.
- [ ] Every status uses icon + text (`On track`, `Shield used`, `Start fresh`, `Waiting for the day/week to end everywhere`); never color alone; no blame, rankings, ordinal positions, percentages-as-scores, or chat.
- [ ] Per-handle progress shows pseudonymous handles and check-in dates in stable alphabetical order; no habit titles, notes, or reflection content appear.
- [ ] Open period before 12:00 UTC next day shows `Waiting for the day/week to end everywhere` + `Results are final after 12:00 UTC the next day.`; no premature result; late sync updates derived state.
- [ ] Owner sees Invite/Edit/Revoke/Create invite; non-owner sees none; own linked-habit card shows only viewer's own habit title + `Change habit` + privacy note.
- [ ] Cloud sync off and offline cached states show truthful banners (offline includes last update time) and withhold management actions without dead buttons.
- [ ] Loading shows skeletons + caption with no fake numbers; local read error shows `Couldn't load this group` + `Retry` + reassurance; `not_member` shows a calm return path.
- [ ] All interactive targets `>= 48x48dp`, content unclipped at `2.0x` text in Light and Dark, WCAG AA contrast, full keyboard operation, `liveRegion` on loading/error/confirmation.
