# Screen — account-devices

## Purpose
- **Actor:** Claimed / Multi-Device User reviewing and managing Ed25519 device keys bound to their account (`device_identities`).
- **Job:** Identify which devices are linked (primary vs secondary, active vs revoked, which entry is **this device**), and safely revoke a lost or old secondary device online without losing cloud history.
- **Entry point:** `/account/devices` (from `/profile` *"Manage Devices"* or `/account`).
- **Observable success outcome:** User clearly sees each device's `display_handle`, grouped `public_key_fingerprint`, role (`Primary` / `Secondary`), and `"This device"` badge; can revoke another active device online after explicit confirmation; and cannot accidentally revoke the current device or act while offline.

## Hierarchy and primary action
1. **Top App Bar:** Back arrow + title **"Manage Devices"**.
2. **Explanatory Lead Copy:** *"These devices are linked to your recoverable account. Private encryption keys never leave each device."*
3. **Offline Banner (when offline):** Calm neutral banner (*"Offline — connect to the internet to remove a device."*). List still shows last loaded or cached rows if available; `"Remove"` controls are disabled.
4. **Device List (`SbDeviceRow` inside `SbSurfaceCard` list):**
   - Sorted: current device first (or primary first, clearly badged), then other active devices, then revoked devices (muted).
   - Each `SbDeviceRow` displays:
     - `display_handle` (bold `titleMedium`, e.g., `Swift-Falcon-4A9F`)
     - Grouped monospace `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX` via `AppTheme.codeMono` + `tabularFigures`)
     - Wrapped status/role pills (never color alone, `radii.pill`):
       - **`Primary`** (`verified_user_outlined` / `statusProtected`) or **`Secondary`** (`devices_outlined` / neutral `surfaceSubtle`)
       - **`This device`** (when matching local `public_key_b64`, `statusActive` palette)
       - **`Revoked`** (when `revoked_at != NULL`, muted neutral + `block_rounded` icon)
     - Subtle metadata line: linked date (e.g., *"Linked Dec 27, 2026"*) or revoked date (*"Revoked Dec 28, 2026"*).
     - **Trailing / Bottom Action:**
       - For **other active devices**: outlined destructive button **"Remove"** (`>= 48dp` height; disabled when offline with helper hint *"Connect to the internet to remove a device."*).
       - For **this device**: **no** `"Remove"` button — subtle caption *"To disconnect this device, use Sign Out on This Device."* (links to `/account`).
       - For **revoked devices**: no action button.
5. **Security Footnote:** *"Removing a device stops it from syncing to your account (existing sessions expire within 1 hour). Its synced history stays intact, and local data on that device isn't deleted remotely."*

### Revoke Device Confirmation Dialog (`SbConfirmationSheet` / `AlertDialog`)
- **Title:** *"Remove this device?"*
- **Body:** Names `<display_handle>` and `<public_key_fingerprint>`, plus exact scope: *"Removing this device stops it from syncing to your account. Existing synced history stays intact, and local data on that device isn't deleted remotely."*
- **Actions** (separated by `>= spacing.md`):
  - Safe secondary: **"Cancel"**
  - Destructive filled (`colors.error`): **"Remove Device"**
- **Result:** Calls device revoke endpoint/RPC; updates row to `Revoked` (or refreshes list) and shows snackbar *"Removed <display_handle>"*.

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scrollable list (`spacing.lg` padding). `"Remove"` button drops below fingerprint/pills when width is tight or at `>= 1.3x` text scale to prevent clipping.
- **Medium (`600–839dp`) & Wide (`>= 840dp`):** Centered single-column container (`maxWidth: 640dp`) for easy scanning of monospace fingerprints.
- **Touch targets:** `"Remove"` button, `"Cancel"`, `"Remove Device"`, and Back button all meet `>= 48x48dp`.
- **Safe areas:** Respects top status bar and bottom gesture bar via `SafeArea` on iOS and Android.
- **Virtual keyboard:** N/A — no text inputs on `/account/devices`.
- **Orientation:** Portrait and landscape supported; vertical scroll preserves position and device list layout on rotation.
- **Platform navigation:** Push route from `/profile` or `/account` with native back navigation; redirects to `/onboarding` if `disclosure_acknowledged_at == NULL`.

## States
- **initial:** Displays top bar and 2 skeleton device cards while `device_identities` query attaches.
- **loading:** Brief skeleton placeholders during initial fetch; while revoking a specific device, disable **only** that row's `"Remove"` button and show inline progress.
- **success:** Displays all bound devices with accurate role, `"This device"`, and status pills.
- **empty:** If only this device is linked, display the row plus a calm informational caption: *"Only this device is linked to your account. Sign in on another device to add it here."* (Zero-device list cannot occur while a valid bound device session is active.)
- **error:**
  - If `CloudMode.unavailable`: static *"Cloud Sync isn't configured in this build"* card + **"Back to Profile"**.
  - If `account_state != claimed` (deep link edge case): calm informational card (*"Manage Devices is available after you claim an account."*) + **"Claim Account"** / **"Back to Profile"**.
  - If fetch fails: `SbErrorBanner` (*"Couldn't load linked devices"*, **"Retry"**).
  - If revoke fails (offline / `5xx` / `401`): keep row active, show inline/snackbar error (*"Couldn't remove this device right now. Try again when online."*).
- **disabled:** All `"Remove"` buttons disabled while offline (`!isOnline`).

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbErrorBanner`, `OutlinedButton`, `FilledButton`, `TextButton`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, and approved Slate Kinetic tokens (`surfaceCard`, `surfaceSubtle`, `borderHairline`, `statusActive`, `statusProtected`, `error`/`onError`, `textSecondary`, `spacing.lg`/`md`/`sm`/`xs`/`touchMin`, `radii.card`/`pill`). Zero raw hex literals.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbDeviceRow` — *Deviation rationale:* Standard M3 `ListTile` cannot cleanly wrap long monospace fingerprints, multiple role/status pills (`Primary`/`Secondary`/`This device`/`Revoked`), and a conditional destructive `"Remove"` button at `2.0x` text scale.
  - `SbConfirmationSheet` — *Deviation rationale:* Standard M3 modal sheets lack enforced safe-vs-destructive button separation (`>= 12dp`), `radii.sheetTop` (`24dp`), and scrollable `2.0x` layout across all Slice 2 confirmations.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Back -> Offline banner (if shown) -> Each `SbDeviceRow` (current first, then `"Remove"` buttons on other active devices) -> Security footnote.
- **Keyboard:** `Tab` / `Shift+Tab` navigates across Back, enabled `"Remove"` buttons, and confirmation dialog actions (`Cancel` focused first); `Enter` / `Space` activates.
- **Pointer/touch:** Every `"Remove"`, `"Cancel"`, `"Remove Device"`, and Back control meets `>= 48x48dp` hit target with zero accidental proximity between row selection and destructive actions.
- **Labels / semantics:**
  - Each row merges identity metadata clearly: `"Swift-Falcon-4A9F, Primary, This device, Active, fingerprint <grouped characters>"`.
  - `"Remove"` button specifies which device: `"Remove device <display_handle>"` (never just `"Remove"`).
  - Disabled offline `"Remove"` button includes hint: `"Connect to the internet to remove a device"`.
  - Revocation completion snackbar announces via accessibility.
- **Contrast & Reduced Motion:** `>= 4.5:1` AA contrast in Light/Dark; role pills pair icon + text; instant row transition when `context.sbReducedMotion == true`.

## Acceptance checks
- [ ] Displays all bound `device_identities` rows with `display_handle`, grouped monospace fingerprint, `Primary`/`Secondary` pill, and `This device` badge.
- [ ] `"Remove"` is shown only on other active devices (never on `This device` or already-revoked devices).
- [ ] Tapping `"Remove"` online opens confirmation dialog naming the device and stating history stays intact and remote local data isn't deleted.
- [ ] When offline, `"Remove"` is disabled with clear helper copy *"Connect to the internet to remove a device."*
- [ ] Fetch error renders `SbErrorBanner` with working **"Retry"**.
- [ ] Never displays any email address or private key material.
- [ ] Unclipped at `2.0x` text scale across Compact/Medium/Wide breakpoints.
