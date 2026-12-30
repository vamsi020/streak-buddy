# Screen — leave-and-relink

> **Surfaces on `/groups/:id`:** (1) Relink-needed banner + `SbLinkableHabitPicker` sheet/route when a member's linked habit was archived or deleted; (2) Leave-group confirmation sheet (`showSbConfirmDialog` / bottom sheet). Behind the Device-Loss Disclosure guard.
> **Cloud requirement:** Both actions require connection + cloud sync (anonymous is enough); when offline/cloud sync off, the actions are withheld with a stated reason (no dead buttons).

## Purpose

- **Actor:** Active group member whose linked habit is no longer active, or any member/owner choosing to leave the group.
- **Job:** Restore their group contribution without touching personal habits (relink), or leave calmly knowing their personal habit, streak, and shields are untouched (leave).
- **Observable success outcome:** Relink updates only `habit_group_links` (past check-in dates stay, today's existing check-in is recorded, banner clears); Leave ends membership and returns to `/groups` with a calm confirmation, passing ownership to the longest-standing active member if the leaver was owner (or deleting an empty group). **No personal streak or shield ever changes.**

## Hierarchy and primary action

### Relink needed

1. **Banner (`SbInfoBanner` reuse, warning/neutral palette) replacing `Your linked habit` card:**
   - Title **`Relink your habit`** (link icon + text).
   - Body **`The habit you linked is no longer active. You're still part of this group and your personal streak is untouched. Choose another habit so your check-ins count again.`**
   - Primary action **`Choose a habit`** (`>= 48dp`) → `SbLinkableHabitPicker` (same rules as `create-group.md` and `join-group.md`).
   - Privacy line: **`Other members see only your handle and the days you complete it — never your habit's name or notes.`**
2. **Picker sheet/route:** own, synced, active, non-reflection habits; non-color selected indicator; **`Save habit`** (`>= 48dp`); empty state **`No habits you can link yet`** + **`Create a habit`** (`/habits/new`); helper **`Past check-ins stay with the group. Your personal streak and shields are never affected.`**
3. While unlinked, the member's own row in the period list shows **`Relink needed`** (icon + text); the member stays required, and the period may be judged from available check-ins (shield or `Start fresh`) with no blame.

### Leave group

1. **Entry:** **Leave group** in `/groups/:id` overflow (`>= 48dp`), separated from owner controls.
2. **Confirmation sheet (`showSbConfirmDialog` / bottom sheet):**
   - Title **`Leave <Group name>?`** (48-char name wraps without clipping).
   - Member body: **`Your personal habit, streak and shields stay exactly as they are. The group continues for the other members.`**
   - Owner (with other members): **`You're the owner. Ownership passes to <longest-standing handle>, the longest-standing member.`** + the personal-streak reassurance sentence.
   - Sole member: **`You're the only member. This group will be removed for everyone.`** + the personal-streak reassurance sentence.
   - Actions: **`Stay`** (cancel, default focus, `>= 48dp`) and **`Leave group`** (destructive style, `>= 48dp`).
3. **No guilt/loss framing:** never "You'll lose your streak", "Let the team down", or named-blame copy.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Relink banner full width in the single-column overview; picker and leave sheets are full-width bottom sheets with `24dp` top radius, `SafeArea` bottom inset, and vertically stacked actions when labels wrap.
- **Medium (`600..839dp`):** Banner within centered `maxWidth: 720dp`; sheets constrained to `maxWidth: 480dp`, centered.
- **Wide (`>= 840dp`):** Banner in the overview's right column (or full content width above linked-habit card); confirmation dialog centered `maxWidth: 480dp`.
- **Mobile & Native:**
  - **Phone vs tablet:** bottom sheet on phone; centered dialog on tablet/wide; dismissal restores focus to `Choose a habit` or `Leave group`.
  - **Touch targets and gestures:** `Choose a habit`, every habit option, `Save habit`, `Create a habit`, `Stay`, `Leave group`, `Retry`, and `Turn on cloud sync` are `>= 48x48dp`; no swipe-to-leave or destructive gesture.
  - **Safe areas:** sheet actions clear the home indicator; banner clears screen margins.
  - **Virtual keyboard:** N/A — no text input in either surface (creating a new habit uses the existing `HabitFormScreen` keyboard behavior).
  - **Orientation:** sheets/banner reflow; no horizontal scroll; open picker preserves selection on rotation.
  - **Scroll behavior:** overview has one vertical scroll owner; sheet has bounded scroll only if `2.0x` text exceeds the viewport.
  - **Platform navigation:** native back / `Escape` dismisses sheet as cancel (`Stay` / no relink), never confirms Leave; after Leave confirm, pops to `/groups` (clearing the left group from cache for that account).
  - **Offline & permissions:** no OS permissions; offline/cloud-sync-off withholds `Choose a habit` and `Leave group` with the stated reason, while the `Relink needed` explanatory text stays readable from cache.
- **Dynamic type:** Unclipped at `TextScaler.linear(2.0)` in Light and Dark: 48-char group name in the Leave title wraps, owner handoff sentence wraps, habit titles wrap, sheet buttons stack/grow in height, no fixed heights.

## States

- **initial:** Relink banner appears as soon as cached `habit_group_links` has no active habit for the member; Leave sheet opens with `Stay` focused.
- **loading:** During `set_habit_group_link`, `Save habit` shows inline progress with **`Updating your habit…`** (`liveRegion: true`) and disables options/Back; during `leave_habit_group`, `Leave group` shows inline progress with **`Leaving group…`**, `Stay` and sheet dismissal disabled, duplicate taps ignored.
- **success:** Relink → banner resolves to the normal linked-habit card, **`Habit updated · Past check-ins stay.`**, period row returns to `Checked in today` / `Not yet`. Leave → `/groups` with **`You left <Group name> · Your personal streak is unchanged.`** (owner leaving: same calm confirmation plus ownership pass reflected on the group for remaining members).
- **empty:** No linkable personal habits → **`No habits you can link yet`** + **`Create a habit`** in the picker; `Save habit` disabled with the stated reason; relink banner stays visible so the requirement is never hidden.
- **error:** Inline `SbErrorBanner` with exact calm copy:
  - `habit_not_linkable` → **"That habit can't be linked to a group. Choose a different personal habit."**
  - `not_member` → **"You're no longer a member of this group."** + **`Back to groups`**.
  - `not_owner` (if stale owner action) → owner controls hidden, no technical error shown.
  - transient network on relink → **"Couldn't update your linked habit right now. Your personal habits are unchanged."** + **`Retry`**.
  - transient network on leave → **"Couldn't leave right now. Try again when you're online."** + **`Retry`**; membership is not claimed to have ended.
  - Typed/selected habit is preserved on relink failure.
- **disabled:** `Save habit` disabled until a linkable habit is selected or when offline/cloud-sync-off; `Leave group` disabled during in-flight request; both actions withheld (not rendered as dead buttons) when offline/cloud-sync-off; duplicate submissions ignored.
- **offline / cloud-sync-off (surface-specific):** Contextual banner on `/groups/:id` states **`Offline · showing cached details · Last updated …`** or **`Cloud sync is off`** + `Turn on cloud sync`; `Choose a habit` and `Leave group` withheld with a stated reason; the `Relink your habit` explanation remains readable.
- **relink-needed (surface-specific):** As described above; no blame, no automatic removal from required members, no personal streak change.

## Component mapping

- **Reused project components and tokens:** `SbInfoBanner` (relink banner, cloud/offline banner), `SbLinkableHabitPicker` (shared with create/join), `SbErrorBanner` (errors + `Retry`), `showSbConfirmDialog` / `SbConfirmationSheet` (Leave confirmation, mirroring Slice 2 confirmation pattern), `SbStatusChip` (`Relink needed` icon+text on progress row), `AppTheme.tabularFigures` if any counts appear in handoff copy, `context.sbLinkColor`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`, warning/error palettes.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `warning`/`warningContainer`/`onWarningContainer`, `error`/`errorContainer`/`onErrorContainer`, `statusProtected`, `AppTheme.tabularFigures`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbGroupRelinkBanner` (variant of `SbGroupContextBanner`), `SbLinkableHabitPicker`, `SbCloudSyncRequiredBanner`. **Rationale:** reuse-or-deviation decision — reuse `SbInfoBanner`, `SbLinkableHabitPicker`, and `showSbConfirmDialog` so relink and leave share the same safe confirmation and linkability rules as the rest of the group surfaces.

## Interaction and accessibility

- **Focus:** Relink: `Choose a habit` → picker sheet moves focus to first habit option (or `Create a habit` if empty), trap while open, restore to `Choose a habit` on dismiss; `Save habit` reachable by `Tab`. Leave: overflow `Leave group` → sheet moves focus to **`Stay`** (safe default), trap while open, restore to overflow trigger on `Stay`, or navigate to `/groups` on confirm. Visible focus ring `>= 3:1`; no traps outside open sheets.
- **Keyboard:** Full `Tab`/`Shift+Tab`; `Enter`/`Space` select options and activate buttons; `Escape` and native back cancel without side effects; no keyboard-only inaccessible actions.
- **Pointer/touch:** `>= 48x48dp` targets; pressed/selection states via fill/border/radio+check; `>= 12dp` separation between `Stay` and destructive `Leave group`; no hover-only reveal or gesture-only destructive action.
- **Labels/semantics:**
  - Relink banner announces *"Relink your habit. The habit you linked is no longer active. You're still part of this group and your personal streak is untouched. Choose another habit so your check-ins count again. Other members see only your handle and the days you complete it — never your habit's name or notes."* `Choose a habit` is a named button.
  - Picker options announce *"`<habit title>`, `<cadence>`, Selected/Not selected"*; `Save habit` exposes disabled reason when none selected.
  - Leave sheet is a modal dialog titled **`Leave <Group name>?`** with the exact consequence body (including owner handoff handle when applicable) and two named buttons (`Stay` default, `Leave group` destructive).
  - Loading captions, `Habit updated · Past check-ins stay.`, `You left <Group name> · Your personal streak is unchanged.`, and errors use `liveRegion: true`; decorative icons excluded.
- **Contrast:** WCAG AA `>= 4.5:1` text and `>= 3:1` borders/focus in Light and Dark; Light link text uses `brandOnPrimaryContainer` (`#8C2D04`, 7.86–8.43:1); error/destructive pairs (`#7F1D1D` on `#FEF2F2` 9.16:1 Light; `#FECACA` on `#3F1515` 10.92:1 Dark); status always icon + text, never color alone.
- **Reduced motion:** Sheet transitions, selection, and progress respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; no essential information conveyed by motion.

## Acceptance checks

- [ ] Relink banner appears when the linked habit is archived/deleted, states the member stays required and their personal streak is untouched, and offers `Choose a habit`.
- [ ] Relink picker enforces own/synced/active/non-reflection habits; `set_habit_group_link` keeps past check-in dates, records today's existing check-in, and clears the banner; no personal streak/shield change.
- [ ] Leave sheet states the exact personal-streak reassurance plus owner handoff (`longest-standing handle`) or sole-member group removal; `Stay` cancels with no side effect; `Leave group` returns to `/groups` with the calm confirmation.
- [ ] No shame, loss-framed, or blame copy anywhere; no reflection content or Pulse references.
- [ ] `not_member`, `habit_not_linkable`, and transient errors show calm exact copy with `Retry`; membership is not claimed ended on failed leave.
- [ ] Offline/cloud-sync-off withholds `Choose a habit` and `Leave group` with a stated reason and a real `Turn on cloud sync` action.
- [ ] `>= 48x48dp` targets, `>= 12dp` destructive separation, unclipped at `2.0x` text in Light/Dark, WCAG AA, sheet focus trap/restore, `Escape`/back cancel, `liveRegion` feedback.
