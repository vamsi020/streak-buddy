# Screen — groups-list

> **Route:** `/groups` (`AppRoutes.groups`), behind the existing Device-Loss Disclosure GoRouter guard.
> **Entry point (proposed delta):** `Habit Groups` entry card on `/profile` (similar placement to `CloudSyncCard` / Pulse entry cards). **No 4th `SbBottomNav` tab** — `SbBottomNav` remains `Today`, `Badges`, `Profile`.
> **Cloud requirement:** Browsing cached groups works offline; creating and joining require a connection and cloud sync (anonymous cloud is enough).

## Purpose

- **Actor:** Habit Owner browsing their groups, or a local-only/cloud-off user evaluating whether to opt in.
- **Job:** See all groups they belong to with their shared streak and team shield pool, understand the habit-only privacy boundary, and choose to **Create a group** or **Join with a code**.
- **Observable success outcome:** Populated group cards show group name, role/member count/cadence, tabular shared streak, tabular team shield count, icon+text status, and a plain privacy banner; empty/cloud-off/offline/loading/error states are truthful and never imply a group check-in is required.

## Hierarchy and primary action

1. **Top App Bar:** Back (`/profile`), title **`Groups`** (`Semantics(header: true)`), subtitle **`Habit-only squads · handles and check-in days only`**.
2. **Privacy banner (`SbInfoBanner` reuse):** **`Habit-only squads`** — *"Others see only your handle and the days you complete your linked habit."* Persistent in every populated and empty state (never shown on loading/error skeletons).
3. **Group list (`YOUR GROUPS` eyebrow + `<N> groups` tabular count):**
   - Group card (one per membership, stable order by most recent `updated_at` or deterministic group id, never by streak/rank):
     - Icon box (`people`), group name (1–48), meta line **`Owner · 4 members · Daily`** or **`Member · 3 members · Weekly · 4-day target`**, trailing chevron.
     - Divider, then tabular **shared streak** (`12 days` / `3 weeks`) with flame icon, **team shields** pill (`2 / 3` + shield icon + text), and an icon+text status chip: **`On track`** (check-circle), **`Shield used`** (shield), **`Start fresh`** (restart-alt), or **`Waiting for the day to end everywhere`** / **`Waiting for the week to end everywhere`** (clock; abbreviated to **`Waiting`** on the compact list with full text on the overview).
   - No ordinal positions, leaderboard ranks, percentage scores, chat previews, or other members' habit titles.
4. **Primary actions:** **`Create a group`** (filled primary, `>= 48dp`, with plus icon) and **`Join with a code`** (outlined, `>= 48dp`). Both open their respective flows behind the same guard.
5. **Reassurance line:** *"Your personal streaks and shields never change because of a group."*
6. **Destructive actions:** None on this screen (Leave lives on `/groups/:id`).

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single column, `20dp` horizontal padding (per approved phone frames), cards grow intrinsically; two action buttons stack vertically; one vertical scroll owner.
- **Medium (`600..839dp`):** Centered column `maxWidth: 720dp`; group cards may form a 2-column grid only when each cell stays `>= 320dp` and its streak/shields/status row still wraps cleanly; otherwise single column. Actions stay together in a full-width row or stacked.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two-column card grid with `>= 320dp` cells, privacy banner full width at top, actions aligned in a dedicated footer area; no stretched controls or stranded corners.
- **Mobile & Native:**
  - **Phone vs tablet:** single-pane push route on phone; medium/wide grid on tablet; back returns to `/profile` preserving its scroll.
  - **Touch targets and gestures:** back, every group card, `Create a group`, `Join with a code`, `Turn on cloud sync`, and `Retry` are `>= 48x48dp` (`spacing.touchMin`); no swipe-only actions (no swipe-to-leave).
  - **Safe areas:** `SafeArea` top/bottom; bottom content clears the home indicator; `SbBottomNav` (3 tabs) remains on this route with `Profile` selected.
  - **Virtual keyboard:** N/A — no text input on `/groups` (code entry lives in the Join flow).
  - **Orientation:** portrait/landscape reflows to the breakpoint grid; scroll position preserved; no nested horizontal scroll.
  - **Scroll behavior:** one vertical owner; cards are not independently scrollable.
  - **Platform navigation:** native back returns to `/profile`; deep link to `/groups` is guarded by Device-Loss Disclosure; no duplicate route pushes.
  - **Offline & permissions:** no OS permissions. Cloud sync state and connectivity determine whether create/join are enabled; cached list remains readable offline.
- **Dynamic type:** Unclipped at `TextScaler.linear(2.0)` in Light and Dark: 48-char names wrap, meta wraps below the name, streak/shields/status use `Wrap` so chips drop to a new line rather than collide, buttons grow in height with wrapped labels.

## States

- **initial:** Route mounts; render loading skeleton (no fake group cards, no `0` counts) while local cache resolves.
- **loading:** Skeleton privacy banner + 2–3 `SbSurfaceCard`-shaped skeleton blocks matching group-card geometry + two skeleton action buttons, with caption **`Loading your groups…`** (`liveRegion: true`). Skeleton blocks use `surfaceSubtle` on `surfaceCard`; no shimmer when reduced motion is enabled; no interactive controls.
- **success:** Populated list as described above, or the `empty` treatment when zero memberships exist. A `groups_pull` refresh updates derived streak/shield values in place without a full-screen reload.
- **empty:** **`No groups yet`** card with icon box, body *"Start a small group with trusted friends, or join one with an invite code. Everyone links their own personal habit."*, privacy reminder *"Only pseudonymous handles and check-in days are shared. Never habit titles, notes, or private writings."*, and both actions (`Create a group` primary, `Join with a code` outlined). Below it, a calm neutral card **`Cloud sync is needed for groups`** with *"Creating and joining use optional anonymous cloud sync. Your personal habits keep working offline."* and **`Turn on cloud sync`** link (padded to `>= 48dp`).
- **error:** Local read failure replaces the list with `SbErrorBanner`-style card: **`Couldn't load your groups`**, *"There was a problem reading your cached groups. Your personal habits are untouched — please try again."*, **`Retry`** (`>= 48dp`), and reassurance **`Your data is still on this device — nothing was changed.`** No partial/stale cards or fake counts; error announced via `liveRegion`.
- **disabled:** `Create a group` and `Join with a code` are **withheld** (not rendered as dead buttons) when cloud sync is off or offline; replaced by the `Cloud sync is off` banner with a real `Turn on cloud sync` action, or the `Offline · showing cached details · Last updated …` banner with *"Group actions are available when you're back online and cloud sync is on."* While `Retry` is in flight it is disabled with a progress indicator and duplicate taps ignored. During a navigation push, repeated card taps do not stack routes.
- **offline (surface-specific):** Cached group cards render normally with the **`Offline · showing cached details · Last updated <relative or exact local time>`** banner above the list; values are explicitly labeled as cached and are never presented as freshly synced.
- **cloud-sync-off (surface-specific):** Neutral/info banner **`Cloud sync is off`** — *"Groups need optional anonymous cloud sync to create, join, or update. Your personal habits still work on this device."* with **`Turn on cloud sync`** (`>= 48dp`) → existing cloud setup flow. Cached groups stay viewable read-only.

## Component mapping

- **Reused project components and tokens:** `SbSurfaceCard` (group cards, empty card, cloud/offline/privacy banners), `SbInfoBanner` (privacy framing, cloud-sync-off, offline cached, cloud-needed note), `SbErrorBanner` (load error + `Retry`), `SbStatusChip` (icon+text status), `SbShieldPill` (team shield count), `SbBottomNav` (3 tabs, `Profile` selected), `AppTheme.tabularFigures` (shared streak, shields, group count), `AppTheme.codeMono`/eyebrow treatment (`YOUR GROUPS`), tokens `surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `statusActive`/`statusProtected`/`statusAtRisk`/`statusBroken` palettes, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`/`pill`.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `statusActive`/`statusProtected`/`statusBroken` palettes, `AppTheme.tabularFigures`, `AppTheme.codeMono`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`/`pill`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbGroupEntryCard` on `/profile`, `SbGroupCard` (list row with shared streak, team shields, status chip), `SbGroupPrivacyBanner` (plain habit-only privacy framing), `SbCloudSyncRequiredBanner` (cloud-sync-off + offline-cached variants with last-update time). **Rationale:** reuse-or-deviation decision — wrap existing `SbSurfaceCard`/`SbInfoBanner` primitives into group-specific widgets rather than a parallel component system or duplicating privacy/cloud copy across screens.

## Interaction and accessibility

- **Focus:** Back → privacy banner (non-focusable) → `Turn on cloud sync` / `Retry` if present → group cards in visual order → `Create a group` → `Join with a code` → `SbBottomNav`. On wide 2-column grid, focus follows row-major reading order. Visible focus ring `>= 3:1`; no traps.
- **Keyboard:** Full `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activate cards and buttons; no keyboard-only inaccessible actions; native back returns to `/profile`; `Escape` dismisses any opened sheet/flow.
- **Pointer/touch:** Pressed/ink feedback on cards and buttons; `>= 48x48dp` targets; `>= 8dp` separation between adjacent cards; no hover-only affordances; no gesture-only actions.
- **Labels/semantics:**
  - **`Groups`** is `Semantics(header: true)`; `YOUR GROUPS` is a section header.
  - Each card merges into one button semantic label: *"`<name>`, `<role>`, `<N>` members, `<daily|weekly>`, shared streak `<N> days/weeks`, `<N>` of 3 team shields, status `<status>`. Double tap to open group overview."* Decorative icons excluded.
  - Privacy banner announces *"Habit-only squads. Others see only your handle and the days you complete your linked habit."*
  - Loading caption, offline/cloud-off banner, and error state use `liveRegion: true` on transition; `Last updated <time>` is read with the offline banner.
  - Status is always icon + text (never color alone); shield count always includes the shield icon and the `/ 3` text.
- **Contrast:** All text `>= 4.5:1` and UI borders/focus `>= 3:1` in Light and Dark (see `system-delta.md` ratio table). Light action/link text uses `brandOnPrimaryContainer` (`#8C2D04`, 7.86–8.43:1) instead of `brandPrimary` (`#E85426`, 3.42–3.67:1); `textMuted` is never used for essential copy.
- **Reduced motion:** Skeleton (static blocks), refresh, and route push respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; state changes remain clear without motion.

## Acceptance checks

- [ ] `/groups` and `/groups/:id` are behind the Device-Loss Disclosure guard; `SbBottomNav` stays at 3 tabs with `Profile` selected (no 4th tab).
- [ ] Populated list shows privacy banner, tabular shared streak + tabular team shields + icon/text status per group, with no rankings, ordinal positions, chat, or other members' habit titles.
- [ ] Empty state shows `No groups yet`, privacy reminder, `Create a group`, `Join with a code`, and the cloud-needed note; no fake groups or `0` streak.
- [ ] Cloud sync off shows `Cloud sync is off` + `Turn on cloud sync` and no interactive-looking dead create/join buttons.
- [ ] Offline with cached data shows `Offline · showing cached details · Last updated …` and keeps group cards readable.
- [ ] Loading shows skeletons + `Loading your groups…` with no fake numbers; local read error shows `Couldn't load your groups` + `Retry` + reassurance.
- [ ] All interactive targets are `>= 48x48dp`; content is unclipped at `TextScaler.linear(2.0)` in Light and Dark; WCAG AA contrast holds; status never relies on color alone.
- [ ] Screen reader traversal reads the screen title, privacy banner, each group's merged label, and actions; loading/error/offline transitions announce via `liveRegion`.
