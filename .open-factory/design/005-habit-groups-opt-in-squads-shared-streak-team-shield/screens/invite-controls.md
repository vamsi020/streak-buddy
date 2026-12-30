# Screen — invite-controls

> **Surface:** Owner-only invite card on `/groups/:id` plus Revoke confirmation sheet (proposed `/groups/:id/invite` or inline sheet — exact route/sheet shape to be confirmed by G7). Behind the Device-Loss Disclosure guard.
> **Authorization:** `create_habit_group_invite` and `revoke_habit_group_invite` are owner-only RPCs; non-owners never see an invite code, Copy, Revoke, or Create action. Requires connection + cloud sync (anonymous is enough).

## Purpose

- **Actor:** Group Owner.
- **Job:** Share a short-lived, revocable 8-character invite code with 2–7 trusted friends, or revoke/generate a new one without affecting existing members.
- **Observable success outcome:** Active code shown in uppercase Crockford Base32 monospace with a 7-day expiry, `Copy code` feedback, `Revoke` with explicit consequence confirmation, and `Create new invite code` when none is active; existing members are never removed by revocation.

## Hierarchy and primary action

1. **Owner invite card (`SbSurfaceCard`) on `/groups/:id`:**
   - Eyebrow **`INVITE CODE`**, `ticket` icon box in primary container.
   - Active code: 8 characters in uppercase Crockford Base32, `AppTheme.codeMono`, tabular figures, letter spacing, never wrapped/truncated (e.g. **`K7M2P9QX`**).
   - **`Copy code`** (`>= 48dp`, copy icon + text) → **`Code copied`** snackbar; graceful fallback if clipboard unavailable (**"Select and copy the code above."**).
   - **"Expires in 7 days"** (clock icon + text) and **`Revoke`** (outlined/text destructive action, `>= 48dp`), clearly separated from `Copy code` by `>= 12dp`.
   - Helper: **"Anyone with this code can join until it expires or you revoke it. They choose their own habit to link."**
   - Member guidance: **`3–8 people suggested · max 8`**.
2. **No active invite code (empty sub-state):** card shows **`No active invite code`**, *"Create a new 8-character code. Old codes stop working right away."*, and **`Create new invite code`** (filled primary, `>= 48dp`).
3. **Revoke confirmation sheet (`showSbConfirmDialog` / bottom sheet):**
   - Title **`Revoke this invite code?`**
   - Body **`The code stops working immediately. People who already joined stay in the group.`**
   - Actions: **`Keep code`** (cancel, default focus) and **`Revoke code`** (destructive style, `>= 48dp`).
4. **Destructive action guards:** Revocation always requires the confirmation sheet; no immediate revoke on tap; `not_owner` is enforced server-side and hidden in UI.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Invite card full width in the single-column overview; Revoke sheet is a full-width bottom sheet with `24dp` top radius and `SafeArea` bottom inset; buttons stack vertically if labels wrap at `2.0x`.
- **Medium (`600..839dp`):** Invite card within the centered `maxWidth: 720dp` column; sheet constrained to `maxWidth: 480dp` and centered.
- **Wide (`>= 840dp`):** Invite card in the right column of the overview's two-column layout (`>= 320dp`); confirmation dialog centered, `maxWidth: 480dp`.
- **Mobile & Native:**
  - **Phone vs tablet:** bottom sheet on phone; centered dialog on tablet/wide; dismissal returns focus to `Revoke`.
  - **Touch targets and gestures:** `Copy code`, `Revoke`, `Create new invite code`, `Keep code`, `Revoke code`, and sheet close are `>= 48x48dp`; sheet can be dismissed by backdrop tap or native back (same as `Keep code`), never by a destructive swipe.
  - **Safe areas:** sheet bottom actions clear home indicator; card content clears screen margins.
  - **Virtual keyboard:** N/A — no text input in invite controls.
  - **Orientation:** sheet/card reflow; entered state (active code) is server-derived and unaffected by rotation.
  - **Scroll behavior:** card scrolls with the overview; sheet has its own bounded vertical scroll only if `2.0x` text exceeds viewport.
  - **Platform navigation:** native back / `Escape` dismisses the sheet without revoking; after confirm, focus returns to the invite card's `Create new invite code`.
  - **Offline & permissions:** no OS permissions (clipboard only); when offline or cloud sync off, the invite card is replaced by the contextual banner's stated reason — no code is displayed from a stale cache as if it were active, and no dead Copy/Revoke buttons.

## States

- **initial:** Owner card shows skeleton for the code row (or `No active invite code` if server cache knows none) while `groups_pull` resolves.
- **loading:** Code row skeleton + caption **`Loading invite code…`** (`liveRegion: true`); `Copy code` and `Revoke` absent during load. During generate/revoke, the action shows inline progress, all invite actions disabled, caption **`Creating a new code…`** / **`Revoking invite code…`**, duplicate taps ignored.
- **success:** Active 8-char code + 7-day expiry + Copy/Revoke + helper; after copy, **`Code copied`** snackbar; after revoke, **`Invite code revoked`** snackbar and `No active invite code` card; after generate, **`New invite code ready`** and the new code.
- **empty:** `No active invite code` card with **`Create new invite code`** (see hierarchy).
- **error:** Inline `SbErrorBanner` on the card with exact calm copy:
  - `not_owner` → **"Only the group owner can manage invite codes."** (controls hidden).
  - `invite_expired` on revoke → **"This invite code has already expired. Create a new one."**
  - transient network → **"Couldn't update the invite code right now. Existing members are unchanged."** + **`Retry`** (`>= 48dp`).
  - clipboard failure → **"Select and copy the code above."** (code remains visible and selectable).
- **disabled:** `Copy code` / `Revoke` / `Create new invite code` disabled with a progress indicator while a request is in flight; all invite controls withheld (not rendered as dead buttons) when offline/cloud-sync-off; sheet actions disabled during revoke; duplicate submissions ignored.
- **offline / cloud-sync-off (surface-specific):** Contextual banner on `/groups/:id` states **`Offline · showing cached details · Last updated …`** or **`Cloud sync is off`** + `Turn on cloud sync`; invite code management is unavailable until online + cloud sync on, with no fake active code presented.
- **group-full (surface-specific):** When 8 members are active, owner sees **`This group has 8 members — the maximum.`** instead of `Create new invite code`; no dead generate button.

## Component mapping

- **Reused project components and tokens:** `SbSurfaceCard` (invite card), `SbInfoBanner` (member guidance / offline / cloud-off), `SbErrorBanner` (errors), `showSbConfirmDialog` / `SbConfirmationSheet` (Revoke confirmation), `AppTheme.codeMono` (8-char code, tabular), `AppTheme.tabularFigures` (`3–8`, `max 8`, `7 days`), `context.sbLinkColor`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`, primary container + shield/clock palettes.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `error`/`errorContainer`/`onErrorContainer`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbInviteCodeCard` (code + expiry + Copy/Revoke/no-active states), `SbCloudSyncRequiredBanner`. **Rationale:** reuse-or-deviation decision — build on existing `SbSurfaceCard` and `showSbConfirmDialog` while isolating owner-only invite code formatting and 7-day expiry behavior.

## Interaction and accessibility

- **Focus:** On `/groups/:id`, Invite action → sheet open moves focus to **`Keep code`** (safe default), trap within sheet, restore focus to `Revoke` on cancel or to `Create new invite code` on confirm. `Copy code` → `Revoke` → helper → `Create new invite code` in card order; visible focus ring `>= 3:1`.
- **Keyboard:** Full `Tab`/`Shift+Tab`; `Enter`/`Space` activate buttons; `Escape` dismisses sheet as `Keep code`; `Enter` on `Revoke` opens sheet (never revokes directly); no keyboard traps outside the open sheet.
- **Pointer/touch:** `>= 48x48dp` targets; `>= 12dp` gap between `Copy code` and destructive `Revoke`; pressed/ink feedback; no hover-only reveal or gesture-only revoke.
- **Labels/semantics:**
  - **`INVITE CODE`** is a header/eyebrow.
  - Code text announces *"Invite code: K7M2P9QX"* character-by-character via monospace semantics; `Copy code` announces *"Copy invite code"*; expiry announces *"Expires in 7 days"*; helper read verbatim.
  - Revoke sheet is a modal dialog with title, consequence body, and two named buttons; `Revoke code` carries destructive semantics, `Keep code` is the default.
  - Loading caption, `Code copied`, `Invite code revoked`, `New invite code ready`, and errors use `liveRegion: true`.
- **Contrast:** WCAG AA `>= 4.5:1` text and `>= 3:1` borders/focus in Light and Dark; Light outlined/destructive text uses `brandOnPrimaryContainer` (`#8C2D04`) or `error` (`#7F1D1D` on `#FEF2F2`, 9.16:1); code uses `textPrimary` on `surfaceCard` (17.59:1 Light / 14.47:1 Dark).
- **Reduced motion:** Sheet and progress transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; state changes remain clear.

## Acceptance checks

- [ ] Only the owner can see the code or Copy/Revoke/Create actions; `not_owner` hides controls and returns a plain explanation on direct RPC attempts.
- [ ] Active code is 8 uppercase Crockford Base32 chars in tabular monospace, never truncated, with `Expires in 7 days` and `Copy code` + `Code copied` (and graceful clipboard fallback).
- [ ] `Revoke` opens a confirmation sheet stating the code stops working immediately and existing members stay; `Keep code` cancels with no change; `Revoke code` leads to `No active invite code` + `Create new invite code`.
- [ ] Group at 8 members shows the max-member explanation instead of a dead generate button.
- [ ] Offline/cloud-sync-off withholds invite management with a stated reason and a real `Turn on cloud sync` action; no stale code is presented as active.
- [ ] Loading/error/disabled states behave as specified; `>= 48x48dp` targets, `>= 12dp` destructive separation, unclipped at `2.0x` text in Light/Dark, WCAG AA, full keyboard + focus trap/restore, `liveRegion` feedback.
