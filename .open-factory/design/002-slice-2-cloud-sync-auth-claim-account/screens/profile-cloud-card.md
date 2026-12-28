# Screen — profile-cloud-card

## Purpose
- **Actor:** Local-Only User, Anonymous Cloud Backup User, or Claimed / Multi-Device User viewing `/profile`.
- **Job:** See truthful real-time cloud sync status, enable optional Anonymous Cloud Sync, start Claim Account or Sign In recovery, retry dead-lettered sync events, toggle pseudonymous visibility tier, and navigate to full Account Management (`/account`). Replaces Slice 1's `SbUpcomingFeatureCard` (*"Coming in Slice 2"*).
- **Entry point:** `/profile` (reachable from `SbBottomNav` tab `Profile`).
- **Observable success outcome:** User unambiguously distinguishes `CloudMode.unavailable`, `local_only`, `anonymous_cloud`, and `claimed`; sees one of the 6 sync statuses with icon + text + color; can trigger valid actions or see truthful reasons why an action is unavailable; and sees a state-aware Storage Reminder card.

## Hierarchy and primary action

### Variant A: `CloudMode.unavailable` (Supabase build config missing)
- Static, non-interactive `SbSurfaceCard` (`surfaceSubtle`, `borderHairline`, zero `onTap` ripple):
  - Icon (`cloud_off_outlined`) + heading **"Cloud Sync"** + neutral pill **"Not configured"**.
  - Copy: *"Cloud Sync isn't configured in this build — your data stays on this device."*
  - **Invariant:** Zero buttons, zero disabled toggles pretending to be clickable, zero error banners.

### Variant B: `CloudMode.available` (live Cloud Sync & Account card)
1. **Card Header Row:** Section eyebrow (`CLOUD SYNC & ACCOUNT` in `codeMono` uppercase matching `APPEARANCE` on `/profile`) + right-aligned **"Manage"** text link (`-> /account`, hidden only if `loading`/`error` prevents reading state).
2. **Account State Summary Line** (when `claimed` or `account_merged` recovery pending):
   - When `claimed`: calm pill **"Recoverable account"** (`verified_user_outlined`) + primary pseudonym `display_handle` (never displays email).
   - When `account_merged` recovery pending: warning callout **"Account claimed — sign in to finish"** with **"Sign In"** shortcut (`-> /account/sign-in`).
   - When session expired online: non-blocking notice **"Sign in again to resume sync"** with **"Sign In"** shortcut (`-> /account/sign-in`).
3. **Persistent Sync Status Row (`SbSyncStatusRow`)** — always icon + text + semantic color (never color alone):
   | Status | Icon | Label | Secondary Copy | Trailing Action |
   | --- | --- | --- | --- | --- |
   | `Local only` | `cloud_off_outlined` | **Local only** | *"Cloud Sync is off. Your data stays on this device."* | None |
   | `Syncing` | Circular progress (`14dp`) / `sync_rounded` | **Syncing…** | *"Updating your cloud backup…"* | None (non-blocking) |
   | `Synced` | `cloud_done_rounded` | **Synced** | *"Synced <relative time>"* (e.g., *"Synced 2 min ago"*) | None |
   | `Pending upload` | `cloud_upload_outlined` | **Pending upload** | *"Waiting to sync · N changes"* (singular/plural safe) | None |
   | `Offline` | `cloud_off_rounded` | **Offline** | *"Offline · N changes will sync when you're back online."* *(never red!)* | None |
   | `Needs attention` | `warning_amber_rounded` | **Needs attention** | *"Some changes couldn't sync"* (dead-letter count > 0) | **"Retry"** (`retryDeadLetters()`) |
   - When `Needs attention`, render a non-blocking `SbWarningBanner` directly below the status row reassuring the user: *"Your data is safe on this device. You can retry the changes that couldn't sync."*
4. **State-Specific Action Zone** (`>= spacing.touchMin` height, stacked or wrapped safely at `2.0x` scale):
   - **`local_only`:**
     - Primary filled button: **"Enable Cloud Sync"** (offline tap shows snackbar/inline *"Connect to the internet to enable Cloud Sync."*; online opens Enable Anonymous Sync confirmation sheet — see `account-hub-and-confirmations.md`).
     - Secondary outlined button: **"Claim Account for Recovery"** (`-> /account/claim`).
     - Tertiary text link: **"I already have an account"** (`-> /account/sign-in`).
   - **`anonymous_cloud`:**
     - Primary filled button: **"Claim Account"** (`-> /account/claim`).
     - Secondary row/wrap: **"Sync Now"** (disabled while `isSyncing` or offline with helper caption).
     - Subtle link to **Manage Cloud Sync** (`-> /account`) exposing *"Turn Off Cloud Sync"* and destructive *"Delete Cloud Copy"* (destructive actions stay inside `/account` away from primary taps, separated by `>= 12dp`).
   - **`claimed`:**
     - Primary/tonal actions: **"Sync Now"** + **"Manage Devices"** (`-> /account/devices`).
     - Link to **Account & Data** (`-> /account`) exposing *"Sign Out on This Device"*, *"Delete Cloud Copy"*, and *"Delete Account & Cloud Data"*.
5. **Visibility Tier Control** (matching `/profile` Appearance `SegmentedButton` pattern):
   - Eyebrow: `CLOUD VISIBILITY`
   - 2-segment `SegmentedButton`: **`Anonymous`** (default) | **`Public (pseudonym)`**
   - Helper text: *"Anonymous: only you can see your cloud data. Public (pseudonym): signed-in users can see your pseudonym handle and habit names — never your email, notes, check-in timestamps, shields, or other private data."*
   - When `local_only`: control is **disabled** (`onSelectionChanged: null`) with helper *"Available when Cloud Sync is on."*
   - When `anonymous_cloud` / `claimed` and offline: updates locally immediately, queues `profile` outbox event, and appends subtle status line *"Will apply when synced"*.
6. **State-Aware Storage Reminder Card** (replaces Slice 1 `_DeviceLossReminderCard` immediately above/below Identity Card — full copy matrix in `screens/onboarding-disclosure.md`):
   - `local_only` / `CloudMode.unavailable`: amber `SbWarningBanner` (*"Local-Only Storage"*) + `disclosure_acknowledged_at`.
   - `anonymous_cloud`: amber `SbWarningBanner` (*"Device-Bound Cloud Backup"*) warning data is unrecoverable if device lost until claimed + `disclosure_acknowledged_at`.
   - `claimed`: calm positive `SbInfoBanner` (*"Recoverable Account"*) reassuring history restores on new devices while local anonymous key stays on this device.

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column vertical scroll inside `/profile` (`maxWidth: 640dp`, `spacing.lg` outer padding). Action buttons stack full-width when labels exceed row width or at `>= 1.3x` text scale.
- **Medium (`600–839dp`):** Centered single column (`maxWidth: 640dp`). `Sync Now` and `Manage Devices` may sit side-by-side in a `Wrap` / flexible `Row` when space allows.
- **Wide (`>= 840dp`):** Left column of `/profile` two-column layout (`maxWidth: 960dp`): Identity Card + Storage Reminder + Cloud Sync & Account Card; right column: Appearance + Archived Habits.
- **Touch targets and gestures:** All buttons, `"Manage"` link, `"Retry"`, and `SegmentedButton` segments meet `>= 48x48dp`. No swipe-only gestures.
- **Safe areas:** Respects `SafeArea` and `SbBottomNav` bottom clearance on iOS and Android.
- **Virtual keyboard:** N/A — no text inputs on `/profile`.
- **Orientation:** Portrait and landscape supported; vertical scroll preserves scroll position on rotation.
- **Platform navigation:** `/profile` sits in `SbBottomNav` (tab index 2) and pushes `/account`, `/account/claim`, `/account/sign-in`, and `/account/devices` with native back navigation.
- **Offline & permissions:** Never blocks reading `/profile` or navigating to `/badges` / `/`. Zero runtime OS permissions.

## States
- **initial:** Renders card skeleton placeholder (`_ProfileCardSkeleton`, height ~180dp, shimmer disabled when reduced motion enabled) while `cloud_account` stream attaches.
- **loading:** While `isSyncing == true`, `SbSyncStatusRow` shows subtle inline spinner + *"Syncing…"* and disables `"Sync Now"` with accessible hint *"Sync is already in progress"*. Local mutations on `/` remain unblocked.
- **success:** Reflects live `CloudAccountState` (`accountState`, `visibilityTier`, `pendingOutboxCount`, `deadOutboxCount`, `lastSyncedAt`, `isOnline`).
- **empty:** N/A — `cloud_account` is a singleton row defaulting to `local_only`.
- **error:** If reading `cloud_account` fails locally, renders `SbErrorBanner` (*"Couldn't load cloud sync status"*, **"Retry"**) without hiding the Identity Card, Appearance, or Archived Habits sections. Dead-letter sync errors use `Needs attention` + `SbWarningBanner` + **"Retry"**.
- **disabled:** Visibility `SegmentedButton` disabled in `local_only` with explanatory helper text. `CloudMode.unavailable` card has no interactive controls. `"Sync Now"` disabled when `isSyncing` or offline (with clear status copy).

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbWarningBanner`, `SbErrorBanner`, `SegmentedButton`, `FilledButton`, `OutlinedButton`, `TextButton`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, and approved Slate Kinetic tokens (`surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `statusActive`, `statusProtected`, `warning`/`warningContainer`/`onWarningContainer`, `textSecondary`, `spacing.lg`/`md`/`sm`/`xs`/`touchMin`, `radii.card`/`pill`). Zero raw hex literals.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbSyncStatusRow` — *Deviation rationale:* Standardizes all 6 sync states with icon + label + detail + optional `Retry` action and `liveRegion: true` across `/profile` and `/account`.
  - `SbInfoBanner` *(optional)* — *Deviation rationale:* Reuses `statusActive` palette for the calm `claimed` Storage Reminder instead of misusing amber `SbWarningBanner`.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Card header (`Manage`) -> Account state summary / recovery shortcut -> `SbSyncStatusRow` (`Retry` if visible) -> Primary action -> Secondary actions -> Visibility `SegmentedButton` -> Storage Reminder Card.
- **Keyboard:** Standard `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activates buttons and segments; arrow keys switch `SegmentedButton`.
- **Pointer/touch:** Every button, `"Manage"` link, `"Retry"`, and `SegmentedButton` segment meets `>= 48x48dp` hit target with safe separation between actions; `CloudMode.unavailable` card has no ripple or tap target.
- **Labels / semantics:**
  - `SbSyncStatusRow` uses `Semantics(container: true, liveRegion: true)` announcing state changes (e.g., *"Sync status: Synced 2 minutes ago"* or *"Sync status: Needs attention. Some changes couldn't sync."*).
  - `"Enable Cloud Sync"` announces *"Enable optional anonymous cloud backup"* (and disabled/offline hint if applicable).
  - Visibility `SegmentedButton` announces selected state and disabled hint (*"Available when Cloud Sync is on"*) in `local_only`.
  - `CloudMode.unavailable` card has `button: false` and reads as informational text only.
- **Contrast:** All 6 sync statuses and both visibility helper texts meet `>= 4.5:1` contrast in Light & Dark themes. `Offline` intentionally uses neutral `textSecondary` on `surfaceSubtle` (never `error` red).
- **Reduced motion:** Replace `"Syncing…"` continuous rotation/shimmer with static sync icon + text swap when `context.sbReducedMotion == true`.

## Acceptance checks
- [ ] In `CloudMode.unavailable`, Slice 1 *"Coming in Slice 2"* card is gone and replaced by a static non-interactive *"Cloud Sync isn't configured in this build — your data stays on this device."* card with zero dead buttons.
- [ ] All 6 sync statuses (`Local only`, `Syncing`, `Synced`, `Pending upload`, `Offline`, `Needs attention`) render distinct icon + label + semantic color (never color alone).
- [ ] Dead-letter count > 0 displays `Needs attention`, local-data-safe warning banner, and working **"Retry"** button calling `retryDeadLetters()`.
- [ ] `local_only` tapping **"Enable Cloud Sync"** offline shows *"Connect to the internet to enable Cloud Sync."* without changing state; online opens the confirmation sheet.
- [ ] Visibility tier `SegmentedButton` defaults to `Anonymous`, is disabled in `local_only` with helper text, and displays *"Will apply when synced"* when toggled offline in `anonymous_cloud`/`claimed`.
- [ ] No email address, token, key, or signature is ever displayed anywhere on `/profile`.
- [ ] Storage Reminder card adapts cleanly across `local_only`, `anonymous_cloud`, and `claimed`.
- [ ] At `2.0x` text scale, all buttons, pills, status labels, and visibility helper text wrap cleanly with zero overflow or clipping.
