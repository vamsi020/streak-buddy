# Screen — onboarding-disclosure

## Purpose
- **Actor:** First-Time User on `/onboarding` (before `disclosure_acknowledged_at` is set) AND Returning User viewing the state-aware Storage Reminder card on `/profile` and `/account`.
- **Job:** Truthfully explain data permanence and recoverability trade-offs based on build configuration (`CloudMode.unavailable` vs `CloudMode.available`) and current `account_state` (`local_only` / `anonymous_cloud` / `claimed`), without misleading users or bypassing the mandatory onboarding disclosure gate.
- **Entry point:** `/onboarding` (automatic GoRouter redirect whenever `disclosure_acknowledged_at == NULL`), plus Storage Reminder card embedded on `/profile` and `/account`.
- **Observable success outcome:** Unconfigured builds show exact Slice 1 local-only wording; cloud-capable builds clearly distinguish the 3 storage/recovery tiers before acknowledgment; Profile/Account reminder cards accurately adapt to `local_only`, `anonymous_cloud`, and `claimed`.

## Hierarchy and primary action

### Surface A: `/onboarding` Disclosure Variants

Layout, brand header, Anonymous Identity Preview card, checkbox card, sticky bottom footer, and error/retry flow remain **identical** to Slice 1 (`001-offline-core-and-anonymous-identity/screens/onboarding.md`). Only the `SbWarningBanner` copy, eyebrow metadata, and acknowledgment checkbox wording adapt by `CloudMode`:

#### Variant 1: `CloudMode.unavailable` (Retains Exact Slice 1 Wording)
- **Top metadata chip:** `OFFLINE CORE`
- **Warning banner (`SbWarningBanner`):**
  - Title: **`Important: No cloud recovery`**
  - Body: *"Anonymous local mode stores your cryptographic key and streak history only on this device. Uninstalling the app, clearing app storage, or losing your device permanently destroys your data with no recovery in this version."*
- **Acknowledgment checkbox:**
  - *"I understand my anonymous data is stored only on this device and cannot be recovered if lost"*
- **Primary CTA:** **"Start Tracking Offline"** (disabled until checkbox checked and identity loaded).

#### Variant 2: `CloudMode.available` (3-Tier Cloud-Capable Disclosure)
- **Top metadata chip:** `PRIVACY-FIRST` *(replaces stale `OFFLINE CORE` label when cloud is configured)*
- **Warning banner (`SbWarningBanner`):**
  - Title: **`How your data is stored & recovered`**
  - Body (concise structured 3-point copy — scannable at `2.0x` scale):
    1. **Local by default:** *"By default, your cryptographic key and streak history stay only on this device."*
    2. **Optional Anonymous Cloud Sync:** *"If you turn it on later, it still cannot be recovered if you lose this device or uninstall the app unless you claim an account."*
    3. **Claim Account (optional):** *"Claiming an account with an email one-time code makes your history recoverable on a new device."*
- **Acknowledgment checkbox:**
  - *"I understand my data starts on this device only and won't be recoverable if lost unless I claim an account"*
- **Primary CTA:** **"Start Tracking Offline"** (disabled until checkbox checked and identity loaded; **no** mandatory login or email prompt on `/onboarding`).
- **Secondary action:** None on `/onboarding` (users can optionally enable Cloud Sync or Sign In from `/profile` right after acknowledging — keeps first-run fast, offline-first, and ensures cloud auth **never** bypasses the disclosure gate).

---

### Surface B: State-Aware Storage Reminder Card (`/profile` & `/account`)

Replaces Slice 1's static `_DeviceLossReminderCard` (*"Your cryptographic key and streak history are stored only on this device in Slice 1..."*):

| Account / Build State | Banner Component | Title | Copy | Optional Link / Timestamp |
| --- | --- | --- | --- | --- |
| `CloudMode.unavailable` or `local_only` | `SbWarningBanner` (amber, `security_rounded`) | **`Local-Only Storage`** | *"Your cryptographic key and streak history are stored only on this device. Clearing app storage or losing your device cannot be undone."* + `disclosure_acknowledged_at` date line. | None *(or subtle hint if `CloudMode.available`: "Enable Cloud Sync or Claim Account below to back up.")* |
| `anonymous_cloud` | `SbWarningBanner` (amber, `warning_amber_rounded`) | **`Device-Bound Cloud Backup`** | *"Device-bound cloud backup — not recoverable if you lose this device or uninstall the app unless you claim an account."* + `disclosure_acknowledged_at` date line. | Shortcut action **"Claim Account"** (`-> /account/claim`) |
| `claimed` | `SbInfoBanner` (calm `statusActive`, `verified_user_outlined`) | **`Recoverable Account`** | *"Recoverable account: sign in on a new device with your email code to restore history. Your local anonymous key stays on this device and isn't transferred."* | None (calm confirmation — no alarmist warning!) |

## Responsive and platform behavior
- **`/onboarding`:** Identical to Slice 1:
  - **Compact (`< 600dp`):** Single-column scroll + sticky bottom footer (`spacing.xl` horizontal padding).
  - **Medium (`600–839dp`):** Centered column (`maxWidth: 520dp`).
  - **Wide (`>= 840dp`):** Centered column (`maxWidth: 560dp`).
- **Storage Reminder Card:** Inherits `/profile` and `/account` responsive container widths (`maxWidth: 640dp` on Compact/Medium, left/right column inside `maxWidth: 960dp` on Wide).
- **Touch targets:** Full-width checkbox row `>= 56dp` tall; **"Start Tracking Offline"** `>= 52dp` tall; **"Claim Account"** shortcut link on `anonymous_cloud` reminder `>= 48dp` tall.
- **Safe areas:** Respects `SafeArea` top & bottom across iOS and Android.
- **Virtual keyboard:** N/A — no text inputs on `/onboarding` or the Storage Reminder card.
- **Orientation:** Portrait and landscape supported; scrollable body preserves checkbox state on rotation.
- **Platform navigation:** Hardware/OS back cannot bypass `/onboarding` (`PopScope(canPop: false)`); completing onboarding uses `context.go('/')`. Storage Reminder links push `/account/claim` normally.
- **Offline:** Zero network calls on `/onboarding`.

## States
- **initial:** Handle preview renders skeleton placeholder while `IdentityService.ensureIdentity()` runs; checkbox and CTA remain disabled.
- **loading:** Inline progress indicator inside handle preview during init or inside submit button during acknowledgment.
- **success:** Acknowledging sets `disclosure_acknowledged_at = nowUtc()` and navigates to `/`. Storage Reminder reflects live `account_state` immediately upon any transition (`local_only` → `anonymous_cloud` → `claimed` → `local_only`).
- **empty:** N/A — an anonymous identity is always provisioned locally on first launch; there is no empty user-authored collection.
- **error:** `IdentityStorageException` on `/onboarding` shows `SbErrorBanner` with **"Retry"** and keeps gate locked (unchanged from Slice 1).
- **disabled:** **"Start Tracking Offline"** disabled until `identity != null && disclosureAccepted && !isSubmitting`.

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbWarningBanner`, `SbErrorBanner`, `CheckboxListTile`, `FilledButton`, `TextButton`, and approved Slate Kinetic tokens (`warning`/`warningContainer`/`onWarningContainer`, `statusActive`, `brandPrimaryContainer`/`brandOnPrimaryContainer`, `spacing.*`, `radii.*`). Zero raw hex literals.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbInfoBanner` *(optional)* — *Deviation rationale:* Provides a calm `statusActive`-styled banner for the `claimed` Storage Reminder so users are not shown an amber warning after making their account recoverable.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Header -> Anonymous Handle Card -> Disclosure Banner -> Acknowledgment Checkbox -> **"Start Tracking Offline"** CTA (unchanged).
- **Keyboard:** `Tab` / `Shift+Tab` moves between checkbox and enabled CTA (or Retry in error state); `Space` toggles checkbox; `Enter` activates enabled CTA.
- **Pointer/touch:** Full-width checkbox row (`>= 56dp` tall), **"Start Tracking Offline"** (`>= 52dp` tall), and `anonymous_cloud` **"Claim Account"** shortcut (`>= 48dp` tall) all exceed the `48x48dp` minimum target size.
- **Labels / semantics:**
  - `SbWarningBanner` prefixes `"Warning: "` for `local_only` and `anonymous_cloud`.
  - `SbInfoBanner` uses neutral informational semantics (no `"Warning: "` prefix!) when `claimed`.
  - Checkbox exposes exact variant disclosure label and `checked` state.
  - Disabled CTA includes hint *"Confirm the device-loss notice above to continue"*.
- **Contrast & Reduced Motion:** All copy meets `>= 4.5:1` AA contrast in Light & Dark themes; 3-tier list uses clear bold lead-ins so meaning is scannable without relying on color.

## Acceptance checks
- [ ] `CloudMode.unavailable` retains exact Slice 1 local-only warning wording and checkbox text on `/onboarding`.
- [ ] `CloudMode.available` clearly distinguishes (1) local-only default, (2) optional non-recoverable Anonymous Cloud Sync, and (3) recoverable Claim Account via email OTP on `/onboarding`, with accurate mandatory checkbox.
- [ ] Cloud auth state never bypasses `/onboarding`; navigating to `/account*` while `disclosure_acknowledged_at == NULL` redirects to `/onboarding`.
- [ ] Profile/Account Storage Reminder card removes stale `"in Slice 1"` copy and updates accurately across `local_only` (amber warning), `anonymous_cloud` (amber warning + Claim shortcut), and `claimed` (calm recoverable info banner).
- [ ] At `2.0x` text scaling and in landscape orientation, all 3-tier disclosure lines wrap cleanly without clipping, and checkbox + CTA stay reachable.
