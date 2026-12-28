# Screen — account-hub-and-confirmations

## Purpose
- **Actor:** Any user navigating to `/account` from `/profile` (or triggering Enable Anonymous Sync, Turn Off Cloud Sync, Sign Out, Delete Cloud Copy, or Delete Account & Cloud Data).
- **Job:** Provide a dedicated, uncluttered hub for Cloud Sync & Account settings, separating everyday safe controls (`Sync Now`, `Visibility`, `Manage Devices`) from destructive remote-deletion actions, and specify the exact confirmation dialogs and scope copy for every state transition.
- **Entry point:** `/account` (from `/profile` *"Manage"* / *"Manage Cloud Sync"* / *"Account & Data"* links). Enable Anonymous Sync confirmation sheet also opens directly from `/profile` when `local_only`.
- **Observable success outcome:** User understands the exact scope of each destructive or disconnect action before confirming, never loses local SQLite data or outbox rows from any cloud operation, and sees clear offline feedback when a network-required action cannot run.

## Hierarchy and primary action

### Variant A: `CloudMode.unavailable`
- Top App Bar: Back arrow + **"Cloud Sync & Account"**.
- Static non-interactive `SbSurfaceCard` (`surfaceSubtle`, `borderHairline`): *"Cloud Sync isn't configured in this build — your data stays on this device."*
- Single safe button: **"Back to Profile"**.

### Variant B: `CloudMode.available` (`/account` Hub)
1. **Top App Bar:** Back arrow + **"Cloud Sync & Account"**.
2. **Account & Sync Summary Card (`SbSurfaceCard`):**
   - State pill: **`Local only`**, **`Anonymous cloud backup`**, or **`Recoverable account`**.
   - Primary pseudonym `display_handle` (when bound; **never** shows email).
   - `SbSyncStatusRow` (all 6 sync states + `Retry` when dead-lettered) + last synced timestamp (`last_synced_at`).
   - Recovery banner when `account_merged` (*"Account claimed — sign in to finish"* → `/account/sign-in`) or session expired online (*"Sign in again to resume sync"* → `/account/sign-in`).
   - Safe action button(s):
     - `local_only`: **"Enable Cloud Sync"** (primary) · **"Claim Account for Recovery"** (secondary) · **"I already have an account"** (text link).
     - `anonymous_cloud`: **"Claim Account"** (primary) · **"Sync Now"** (secondary, disabled offline/syncing).
     - `claimed`: **"Sync Now"** (primary/tonal) · **"Manage Devices"** (outlined → `/account/devices`).
3. **Visibility Tier Card (`SbSurfaceCard`):**
   - Mirrors `/profile` 2-segment `SegmentedButton`: **`Anonymous`** (default) | **`Public (pseudonym)`** with identical helper copy, disabled state in `local_only`, and offline *"Will apply when synced"* indicator.
4. **Storage Reminder Card:**
   - State-aware variant matching `screens/onboarding-disclosure.md` (`local_only` / `anonymous_cloud` warning, `claimed` calm info banner).
5. **Disconnect & Data Removal Section** (visually separated below `spacing.xxl` with heading `DISCONNECT & DATA`; **only** rendered for `anonymous_cloud` and `claimed`):
   - Clear global reassurance line: *"None of these actions delete the habits or check-ins stored on this device."*
   - **`anonymous_cloud`:**
     - Benign/neutral button: **"Turn Off Cloud Sync"** (stops local sync; keeps remote anonymous copy).
     - `>= spacing.md` (`12dp`) gap.
     - Destructive outlined button (`colors.error`): **"Delete Cloud Copy"** (requires online; confirmation dialog below).
   - **`claimed`:**
     - Benign/neutral button: **"Sign Out on This Device"** (keeps remote account & data).
     - `>= spacing.md` (`12dp`) gap.
     - Destructive outlined button (`colors.error`): **"Delete Cloud Copy"** (requires online; keeps Auth account).
     - `>= spacing.md` (`12dp`) gap.
     - Destructive filled/outlined button (`colors.error`): **"Delete Account & Cloud Data"** (requires online; deletes Auth user too).

---

## Confirmation Sheets & Dialogs (Exact Scope Copy)

All dialogs/sheets use `SbConfirmationSheet` (`radii.sheetTop: 24dp`, `SafeArea`, vertically scrollable at `2.0x` scale, `>= 12dp` separation between safe and destructive buttons, `>= 48dp` target height). **No destructive action fires without explicit confirmation (`confirm: true` on `delete-cloud-account`).**

### 1. Enable Anonymous Cloud Sync Sheet (from `/profile` or `/account`, `local_only`)
- **Offline guard:** If offline when tapped, do **not** proceed — show snackbar/inline *"Connect to the internet to enable Cloud Sync."* and leave state `local_only`.
- **Title:** *"Enable Anonymous Cloud Sync?"*
- **Body (required plain-language non-recoverability warning):**
  *"Anonymous Cloud Sync backs up your data from this device only. It cannot be recovered if you lose this device or uninstall the app. Claim an Account to make it recoverable."*
- **Actions:**
  1. Primary (`FilledButton`): **"Enable Anonymous Sync"**
  2. Secondary (`OutlinedButton`): **"Claim Account Instead"** (`-> /account/claim`)
  3. Tertiary (`TextButton`): **"Not Now"** (dismisses sheet; zero state change)

### 2. Turn Off Cloud Sync Dialog (`anonymous_cloud`)
- **Network required:** No.
- **Title:** *"Turn off Cloud Sync?"*
- **Body:**
  - *"Syncing will stop on this device and your app will return to Local only."*
  - *"Your existing anonymous cloud backup stays on the server until you delete it. Because this backup isn't claimed, it can't be recovered if you lose this device."*
  - *"Your habits, check-ins, and badges on this device stay untouched."*
- **Actions:** **"Cancel"** · **"Turn Off Cloud Sync"** (safe/neutral confirm)

### 3. Sign Out on This Device Dialog (`claimed`)
- **Network required:** No.
- **Title:** *"Sign out on this device?"*
- **Body:**
  - *"This clears your session on this device and returns the app to Local only."*
  - *"Your account and synced cloud data stay safe. You can sign back in anytime with your email code."*
  - *"Your habits, check-ins, and badges on this device stay untouched."*
- **Actions:** **"Cancel"** · **"Sign Out"**

### 4. Delete Cloud Copy Dialog — Anonymous (`anonymous_cloud`)
- **Network required:** **Yes** (offline: disabled / *"Connect to the internet to delete cloud data."*).
- **Title:** *"Delete your anonymous cloud copy?"*
- **Body:**
  - *"Deletes all synced habits, check-ins, pause periods, shield records, and badges from the cloud, revokes this device's cloud link, and deletes the anonymous cloud session (no recovery credential exists)."*
  - *"Your data on this device stays untouched and you can keep using Streak Buddy offline."*
- **Actions:** **"Cancel"** · **"Delete Cloud Copy"** (`colors.error` destructive)

### 5. Delete Cloud Copy Dialog — Claimed (`claimed`)
- **Network required:** **Yes** (offline: disabled / *"Connect to the internet to delete cloud data."*).
- **Title:** *"Delete your cloud copy?"*
- **Body:**
  - *"Deletes all synced habits, check-ins, pause periods, shield records, and badges from the cloud, revokes linked devices, and resets visibility to Anonymous."*
  - *"Your recoverable email sign-in stays active so you can sign in to an empty account later."*
  - *"Your data on this device stays untouched."*
- **Actions:** **"Cancel"** · **"Delete Cloud Copy"** (`colors.error` destructive)

### 6. Delete Account & Cloud Data Dialog (`claimed`)
- **Network required:** **Yes** (offline: disabled / *"Connect to the internet to delete your account."*).
- **Title:** *"Delete your account and cloud data?"*
- **Body:**
  - *"Permanently deletes your recoverable account, profile, linked devices, and all synced habits, check-ins, pause periods, shield records, and badges from the cloud. This cannot be undone."*
  - *"Your data on this device stays untouched and you can keep using Streak Buddy locally."*
- **Actions:** **"Cancel"** · **"Delete Account"** (`colors.error` destructive)

### Scope Comparison Summary Matrix
| Action | Local Data | Remote Rows | Device Bindings | Auth Account | Offline Allowed? |
| --- | --- | --- | --- | --- | --- |
| Turn Off Cloud Sync (`anonymous_cloud`) | Kept | Kept | Kept | Kept | Yes |
| Sign Out on This Device (`claimed`) | Kept | Kept | Kept | Kept | Yes |
| Delete Cloud Copy (`anonymous_cloud`) | Kept | Deleted | Revoked | Deleted | **No** |
| Delete Cloud Copy (`claimed`) | Kept | Deleted | Revoked | Kept (empty) | **No** |
| Delete Account & Cloud Data (`claimed`) | Kept | Deleted | Revoked | Deleted | **No** |

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scroll (`maxWidth: 640dp`, `spacing.lg` padding); confirmation sheets use full-width stacked buttons (`SafeArea` bottom inset).
- **Medium (`600–839dp`):** Centered single-column (`maxWidth: 640dp`); confirmation dialogs centered (`maxWidth: 460dp`).
- **Wide (`>= 840dp`):** Two-column `/account` layout (`maxWidth: 960dp`): left column Summary + Sync Status + Visibility; right column Storage Reminder + Disconnect & Data section.
- **Touch targets:** All buttons and sheet actions `>= 48dp` height; `>= 12dp` gap separating safe actions (`Sync Now`, `Cancel`) from destructive buttons.
- **Virtual keyboard:** N/A — no text inputs on `/account` or its confirmation sheets.
- **Orientation:** Portrait and landscape supported; scrollable body and scrollable confirmation sheets keep all actions reachable in short landscape viewports.
- **Platform navigation:** Push route from `/profile` with native back support; redirects to `/onboarding` if `disclosure_acknowledged_at == NULL`.

## States
- **initial:** Renders card skeleton placeholder while `cloud_account` stream attaches.
- **loading:** While a destructive remote call (`delete-cloud-account`) is in flight, show non-cancellable inline spinner on the confirm button and disable `"Cancel"` to avoid double-submit.
- **success:** After remote deletion or sign-out/turn-off, local session clears, `account_state` becomes `local_only`, sheet closes, and snackbar confirms (e.g., *"Cloud copy deleted. Your local data is still on this device."* / *"Account and cloud data deleted. Your local data is still on this device."* / *"Signed out on this device."*).
- **empty:** N/A — `cloud_account` is a singleton row defaulting to `local_only`; `/account` always renders summary, visibility, and reminder sections.
- **error:** Network failure / `5xx` during deletion keeps prior `account_state` intact, leaves local data untouched, and displays `SbErrorBanner` inside the sheet/screen with **"Retry"**. Repeated call returning `401 invalid_token` (already deleted) is treated as success → clears local session → returns to `local_only`.
- **disabled:** Offline disables `Delete Cloud Copy`, `Delete Account & Cloud Data`, and `Sync Now` with clear helper text (*"Connect to the internet to…"*). Visibility tier disabled in `local_only`.

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbWarningBanner`, `SbErrorBanner`, `SegmentedButton`, `FilledButton`, `OutlinedButton`, `TextButton`, `SnackBar`, `AppTheme.codeMono`, and approved Slate Kinetic tokens (`surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimary`, `statusActive`, `statusProtected`, `warning*`, `error*`, `spacing.*`, `radii.sheetTop`/`card`/`pill`). Zero raw hex literals.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbSyncStatusRow` — *Deviation rationale:* Centralizes the 6 Slice 2 sync states with icon + text + semantic color and `liveRegion: true` across `/profile` and `/account`.
  - `SbConfirmationSheet` — *Deviation rationale:* Standard M3 dialogs/sheets lack enforced `>= 12dp` separation between benign and destructive buttons and scrollable `2.0x` text layout across all 6 Slice 2 confirmations.
  - `SbInfoBanner` *(optional)* — *Deviation rationale:* Reuses `statusActive` palette for calm recoverable-account reminders instead of misusing amber `SbWarningBanner`.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Safe button (**"Cancel"** / **"Not Now"**) or dialog title receives initial focus inside destructive dialogs so accidental `Enter` presses never destroy cloud data.
- **Keyboard:** `Tab` / `Shift+Tab` moves through account actions, `SegmentedButton`, and confirmation buttons; `Escape` dismisses benign sheets (blocked during in-flight deletion); arrow keys switch visibility segments.
- **Pointer/touch:** Every button and sheet action meets `>= 48x48dp` target height with `>= 12dp` (`spacing.md`) separation between safe and destructive buttons.
- **Labels / semantics:**
  - Confirmation sheet headings use `Semantics(header: true)`.
  - Destructive buttons announce full scope label (e.g., *"Delete account and cloud data permanently"*).
  - Reassurance copy *"Your data on this device stays untouched"* is exposed clearly in the dialog semantic tree.
- **Contrast & Reduced Motion:** `colors.error` / `colors.onError` / `colors.errorContainer` meet `>= 4.5:1` in both themes. Sheet animations collapse via `context.sbDuration(...)` when reduced motion is enabled.

## Acceptance checks
- [ ] Enable Anonymous Sync sheet displays exact non-recoverability warning and 3 actions (**"Enable Anonymous Sync"**, **"Claim Account Instead"**, **"Not Now"**); offline tap shows *"Connect to the internet to enable Cloud Sync."* without changing state.
- [ ] All 5 disconnect/deletion actions match the exact scope matrix (local data **always** kept; anonymous `Delete Cloud Copy` deletes Auth user; claimed `Delete Cloud Copy` keeps Auth user; `Delete Account & Cloud Data` deletes Auth user).
- [ ] Every destructive action requires explicit confirmation dialog and is visually separated (`>= 12dp`) from benign actions like *"Sync Now"*.
- [ ] Offline disables remote deletion actions with clear explanatory text and zero mutations.
- [ ] Treating `401 invalid_token` on retry as already-deleted cleanly returns client to `local_only`.
- [ ] No email address is displayed on `/account` or inside confirmation dialogs.
- [ ] Unclipped at `2.0x` text scale across Compact/Medium/Wide breakpoints.
