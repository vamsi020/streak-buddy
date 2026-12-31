# Screen — join-group

> **Route:** Pushed from `/groups` via **Join with a code** (proposed `/groups/join`; exact route shape to be confirmed by G7/router). Behind the Device-Loss Disclosure guard. Requires connection + cloud sync (anonymous is enough).
> **Primary action:** `Continue` (validate code) → `Join group` (with chosen linked habit).

## Purpose

- **Actor:** A user who received an 8-character invite code from a friend.
- **Job:** Redeem the code, see what the group is about, choose which of their own personal habits will count, and understand the privacy boundary before joining.
- **Observable success outcome:** `join_habit_group` succeeds; the app pushes `/groups/:id` with **"You joined <Group name>"**. The member is not required until the next period, and checking in their linked personal habit adds their days automatically after sync. No personal streak or shield changes.

## Hierarchy and primary action

1. **Top App Bar:** Back, title **`Join with a code`** (`Semantics(header: true)`).
2. **Step 1 — INVITE CODE:**
   - **Invite code** uppercase monospace field (8 Crockford Base32 chars, auto-uppercase, paste-friendly, tabular figures, no hyphens), helper **`8 characters · Expires 7 days after the owner creates it`**.
   - **`Continue`** (filled primary, `>= 48dp`, enabled when 8 characters entered).
   - Inline validation and RPC error copy directly beneath the field (see States).
3. **Step 2 — GROUP PREVIEW + HABIT CHOICE (after valid code):**
   - Group summary card (`SbSurfaceCard`): group name, shared habit title, **`Daily`** or **`Weekly · <target> days a week`**, **`3 of 8 members`** (tabular), and **`3–8 people suggested · max 8`** helper. Pseudonymous handles only; no other member's habit title or reflection content.
   - Plain privacy statement: `SbInfoBanner` **`Habit-only squads`** — *"Others see only your handle and the days you complete your linked habit. They never see your habit's name, notes, or anything private."*
   - **CHOOSE YOUR LINKED HABIT** using `SbLinkableHabitPicker` (same selector, empty card, and helpers as `create-group.md`): own, synced, active, non-reflection habits only; `Create a habit` action when none exist.
   - Mid-period reassurance: **"You'll count from the next period. Checking in your linked habit adds your days automatically — you never check in twice."**
   - Reassurance: **"Your personal streak and shields are never affected by the group."**
   - **`Join group`** (filled primary, `>= 48dp`, enabled only with a selected linkable habit).
4. **Destructive actions:** None.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scroll; step 1 field and `Continue` full width; step 2 cards full width; `20dp` side padding; sticky footer for the primary CTA.
- **Medium (`600..839dp`):** Centered column `maxWidth: 600dp`; group preview card and habit options centered; single-column vertical order.
- **Wide (`>= 840dp`):** Centered `maxWidth: 720dp`; two-column option in step 2 — left group preview + privacy statement, right habit choice; reading/semantics order remains group preview → privacy → habit choice → `Join group`.
- **Mobile & Native:**
  - **Phone vs tablet:** pushed form on phone; centered/two-column on tablet; back returns to `/groups` preserving scroll.
  - **Touch targets and gestures:** back, paste/clear-code affordance, `Continue`, every habit option, `Create a habit`, and `Join group` are `>= 48x48dp`; no swipe-only controls.
  - **Safe areas:** `SafeArea` top/bottom; sticky CTA clears the home indicator and keyboard inset.
  - **Virtual keyboard:** `Scaffold(resizeToAvoidBottomInset: true)`; code field scrolls into view; CTA stays above keyboard; keyboard back dismisses keyboard first, then screen.
  - **Orientation:** preserves entered code, preview, and selected habit on rotation; scroll position preserved.
  - **Scroll behavior:** one vertical scroll owner; code never wraps horizontally.
  - **Platform navigation:** native back from step 2 returns to step 1 with the code preserved; back from step 1 returns to `/groups`; guarded by Device-Loss Disclosure.
  - **Offline & permissions:** no OS permissions; offline or cloud-sync-off shows the banner and disables `Continue`/`Join group` with a stated reason (no dead button). Rate limit of 10 join attempts per 10 minutes is enforced server-side and reflected in `rate_limited` copy.
- **Dynamic type:** Unclipped at `TextScaler.linear(2.0)` in Light and Dark: group name/title wrap, member count wraps below the eyebrow, habit rows grow intrinsically with radio fixed at leading edge, privacy and mid-period helpers wrap, CTA grows in height.

## States

- **initial:** Step 1 with empty code field and disabled `Continue`; Step 2 hidden until a valid code resolves.
- **loading:** Step 1 validation shows inline progress in `Continue` (**`Checking invite code…`**, `liveRegion: true`), field disabled against duplicate taps; Step 2 habit options show skeleton rows while local habits resolve. Step 2 submission disables `Join group` and Back with **`Joining group…`** (`liveRegion: true`).
- **success:** Step 1 resolves to Step 2 preview; `Join group` succeeds → push `/groups/:id` with **`You joined <Group name>`** and the mid-period explanation. Idempotent if already active (no duplicate membership row).
- **empty:** No linkable personal habits → **`No habits you can link yet`** card + **`Create a habit`**; `Join group` disabled with the semantic reason. Invalid or unknown code never advances to a fake preview.
- **error:** Inline, exact, calm, outcome-first copy (all preserve the entered code and selected habit):
  - `invite_not_found` → **"We couldn't find that invite code. Check the 8 characters and try again."**
  - `invite_expired` (expired or revoked) → **"This invite code has expired or was revoked. Ask the group owner for a new one."**
  - `group_full` → **"This group already has 8 members. Ask the owner if they can make room."**
  - `habit_not_linkable` → **"That habit can't be linked to a group. Choose a different personal habit."**
  - `rate_limited` → **"Too many join attempts. Please wait a few minutes and try again."**
  - `not_member` → **"You're no longer a member of this group."** with **`Back to groups`**.
  - transient network → **"Couldn't join right now. Your personal habits are unchanged."** + **`Retry`** (`>= 48dp`); retry is safe/idempotent.
  - Local validation (< 8 chars or invalid characters) → **"Enter the 8-character invite code."** beneath the field; focus stays on the field.
- **disabled:** `Continue` disabled until 8 valid characters; `Join group` disabled until a linkable habit is selected or when offline/cloud-sync-off; duplicate submissions ignored while in flight; no interactive-looking dead buttons.
- **offline / cloud-sync-off (surface-specific):** Banner **`Cloud sync is off`** + **`Turn on cloud sync`**, or **`Offline`** + *"Joining a group needs a connection and cloud sync."*, with the primary CTA disabled and its reason exposed semantically.

## Component mapping

- **Reused project components and tokens:** `SbSurfaceCard` (group preview, empty card), `SbInfoBanner` (privacy statement, cloud/offline banner), `SbErrorBanner` (code and RPC errors), `AppTheme.codeMono` (8-char invite code field, tabular figures), `SbLinkableHabitPicker` (shared with create/relink), `AppTheme.tabularFigures` (`3 of 8 members`), `context.sbLinkColor`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Tokens:** `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandOnPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer`, `context.sbLinkColor`, `error`/`errorContainer`/`onErrorContainer`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, `spacing.*`, `spacing.touchMin`, `radii.card`/`control`/`iconBox`.
- **Proposed new components (proposed reuse-or-deviation deltas with rationale — see `system-delta.md`):** `SbInviteCodeField` (uppercase Crockford Base32 8-char field with paste, tabular monospace, and inline error description), `SbGroupPreviewCard` (read-only preview shown before join), `SbLinkableHabitPicker`, `SbGroupPrivacyBanner`, `SbCloudSyncRequiredBanner`. **Rationale:** reuse-or-deviation decision — reuse existing field/banner/selector foundations while isolating code-format and group-preview rules in dedicated widgets.

## Interaction and accessibility

- **Focus:** Back → Invite code field → `Continue` → (step 2) group preview heading → privacy banner (non-focusable) → linkable habit options → `Create a habit` if empty → `Join group`. On error, focus moves to the code field or `Retry`; on step transition, focus moves to the group preview title without trapping.
- **Keyboard:** Full `Tab`/`Shift+Tab`; `Enter` in the code field activates `Continue`; `Enter`/`Space` activate options and buttons; `Escape`/native back returns to the previous step with the code preserved; no traps.
- **Pointer/touch:** `>= 48x48dp` targets; pressed/selection states use fill + border + radio/check; no hover-only reveal or gesture-only actions.
- **Labels/semantics:**
  - **`Join with a code`** (step 1) and **`Join <Group name>`** (step 2) are `Semantics(header: true)`.
  - Code field: label **`Invite code`**, hint **`8 characters, uppercase letters and numbers`**, `obscureText: false`, `textInputAction: done`, `autocapitalization: characters`, error description linked to the field; screen readers read each character clearly via `AppTheme.codeMono`.
  - Group preview merged announcement: *"`<Group name>`, `<shared habit title>`, `<daily|weekly · target>`, `<N>` of 8 members."*
  - Habit options announce title, cadence, and selected state; privacy and mid-period helpers are read as text (no hidden content).
  - Progress captions and errors use `liveRegion: true`; no raw error codes or UUIDs are announced.
- **Contrast:** WCAG AA `>= 4.5:1` text and `>= 3:1` UI borders/focus in Light and Dark; Light link text uses `brandOnPrimaryContainer` (`#8C2D04`); `brandPrimary` only for filled CTA and non-text accents; `textMuted` never used for essential copy.
- **Reduced motion:** Progress, step transition, and route push respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; no essential state conveyed by motion alone.

## Acceptance checks

- [ ] 8-char Crockford Base32 code is auto-uppercased, paste-friendly, monospace/tabular, and validated before any group preview is shown.
- [ ] Exact calm copy for `invite_not_found`, `invite_expired` (revoked), `group_full`, `habit_not_linkable`, `rate_limited`, `not_member`, and transient failures; entered code and selected habit are preserved.
- [ ] Step 2 shows group name, shared habit title, cadence/target, member count, privacy statement, and `SbLinkableHabitPicker` with the same rules as create.
- [ ] Success pushes `/groups/:id` with `You joined <Group name>` and the next-period requirement explanation; personal streaks/shields unchanged; no duplicate membership on idempotent retry.
- [ ] No linkable habit shows `No habits you can link yet` + `Create a habit` with `Join group` disabled.
- [ ] Cloud-off / offline states disable the CTA with an explicit reason and a real `Turn on cloud sync` action.
- [ ] All targets `>= 48x48dp`, content unclipped at `2.0x` text in Light/Dark, WCAG AA contrast, full keyboard operation, `liveRegion` on loading/errors, status never color-only.
