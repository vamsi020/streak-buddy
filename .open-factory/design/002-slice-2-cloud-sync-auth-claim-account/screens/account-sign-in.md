# Screen — account-sign-in

## Purpose
- **Actor:** Returning user on a new/reinstalled device (or recovering from Claim errors `device_key_already_bound` / `account_merged`) signing into an existing claimed account.
- **Job:** Authenticate with the account's email one-time code (OTP), bind this device's Ed25519 key as a secondary device (or primary if none exists), restore cloud history merged with any local history on this device (union-of-dates; never deletes local data), and review the restored/merged summary.
- **Entry point:** `/account/sign-in` (from `/profile` *"I already have an account"*, from `/account/claim` recovery shortcuts, or from `/account`).
- **Observable success outcome:** Account primary handle is preserved, this device is bound in `device_identities`, all `sync_pull` pages apply in dependency order and reconcile deterministically, `account_state` becomes `claimed`, and **"Continue"** routes to `/profile`.

## Hierarchy and primary action

### Step 1 — Explanation & Merge Disclosure
1. **Top App Bar:** Back arrow + title **"Sign In"**.
2. **Heading & Value Summary:** *"Restore your account on this device"*.
3. **Key Rules Card (`SbSurfaceCard`):**
   - **Local history kept & merged:** *"Any habits and check-ins already on this device will be kept and merged with your cloud history — nothing is deleted."* (No "discard local history" option.)
   - **Handle preservation rule:** *"If this account already has a primary device, this account's handle will be kept and this device will be added as a secondary device."*
   - **Key security:** *"Your device's encryption key is linked to your account. Private keys are never copied or transferred between devices."*
4. **Offline Notice (when offline):** Inline calm banner: *"Connect to the internet to sign in."* — disables **"Continue with Email"** / **"Send code"**.
5. **Primary action:** **"Continue with Email"** (advances to Step 2 Email).
6. **Secondary link:** *"New here? Claim this device's history instead"* (`-> /account/claim`).

### Step 2A & 2B — Email & 6-Digit OTP Verification
- Reuses the exact interaction contract and `SbOtpCodeField` from `screens/account-claim.md`:
  - Email trimmed + validated; transient route memory only; cleared on leave.
  - **"Send code"** → 6-digit OTP input with paste sanitization + **"Resend code"** cooldown countdown + **"Use a different email"**.
  - Primary CTA on Step 2B: **"Verify & Sign In"**.
  - No password field.

### Step 3 — Bind & Restore Progress (short blocking dialog)
- Non-cancellable `PopScope(canPop: false)` dialog shown **only** during OTP verify + `bind-device-identity` + initial session switch (and brief restore transition):
  1. *"Verifying your account…"*
  2. *"Linking this device…"*
  3. *"Restoring your history…"*
- Reassuring caption: *"Your local habits are safe and will merge automatically."*

### Step 4 — Success Summary
1. **Hero Confirmation (`SbHeroCard`):** Checkmark icon (`statusActive`) + heading **"Welcome back"**.
2. **Account Identity Row:** Active account primary **`display_handle`** + role badge for this device (**"Secondary device"** when account already had a primary, or **"Primary device"** if none existed). No email displayed.
3. **Restored & Merged Summary Card (`SbSurfaceCard`):** Tabular-figure counts summarizing restored cloud records and merged local changes (habits, check-ins, badges, pause periods/shields when applicable).
4. **Staging Limit Notice (only if `sync_paused` triggered):** Non-blocking `SbWarningBanner` explaining the account is signed in, local data is safe, and pull paused because history exceeded the 20 MB staging guard — offers **"Retry Sync"**.
5. **Primary action:** Full-width filled button **"Continue"** (`-> /profile`, clears sign-in stack).

## Responsive and platform behavior
- Mirrors `screens/account-claim.md`:
  - **Compact (`< 600dp`):** Single-column scrollable body with keyboard-aware padding (`SafeArea` + `viewInsets.bottom`).
  - **Medium (`600–839dp`) & Wide (`>= 840dp`):** Centered single-column form (`maxWidth: 520dp–560dp`).
- **Touch targets:** All controls `>= 48x48dp`.
- **Virtual keyboard:** Opening the keyboard scrolls the active email or OTP field and primary CTA into view (`viewInsets.bottom` respected); `Done` submits valid input.
- **Orientation:** Portrait and landscape supported; scrollable body preserves step state, entered email/OTP, and error state across rotation.
- **Platform navigation:** Back pops 2B → 2A → 1 → prior route; locked during Step 3 atomic dialog. Leaving route clears transient email & OTP state.
- **Disclosure gate invariant:** Visiting `/account/sign-in` before `disclosure_acknowledged_at` is set redirects to `/onboarding` first — sign-in never bypasses the mandatory disclosure gate.

## States
- **initial:** Step 1 explanation loaded; if `CloudMode.unavailable`, shows static *"Cloud Sync isn't configured in this build"* card + **"Back to Profile"**.
- **loading:** Inline spinner on **"Send code"** / **"Resend code"**; Step 3 blocking dialog during verify + bind + restore.
- **success:** Step 4 displays preserved primary handle, this device's role badge, and restored/merged counts.
- **empty:** Signing into a newly claimed account with 0 cloud rows succeeds cleanly and merges/pushes any local outbox rows.
- **error:**
  - **Offline:** actions disabled with *"Connect to the internet to sign in."* + **"Retry"**.
  - **Invalid/expired OTP:** inline field error + **"Resend code"** when cooldown finishes.
  - **`device_key_already_bound`:** *"This device key is already linked to a different account. Sign in to that account, or keep using Streak Buddy locally."* (Offers **"Keep Using Locally"** returning to `/profile` and **"Try Another Email"**.)
  - **`signature_invalid` / `signature_expired`:** *"Couldn't verify this device. Try again."* + **"Retry"**.
  - **`sync_paused` (pull > 20 MB):** keeps account `claimed`, preserves local rows, surfaces non-blocking warning banner with **"Retry"**.
  - **Generic `5xx`:** *"Something went wrong on our end. Your data is safe on this device."* + **"Retry"**.
- **disabled:** **"Send code"** and **"Verify & Sign In"** disabled offline or while in-flight; **"Resend code"** disabled during cooldown.

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbHeroCard`, `SbWarningBanner`, `SbErrorBanner`, `FilledButton`, `OutlinedButton`, `TextButton`, `TextFormField`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, and the same approved Slate Kinetic tokens as `account-claim.md`. Zero raw hex literals.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbOtpCodeField` — *Deviation rationale:* Standard M3 `TextFormField` lacks built-in 6-digit OTP paste sanitization, `AutofillHints.oneTimeCode`, and consistent tabular monospace formatting across `/account/claim` and `/account/sign-in`.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Moves automatically to email input on Step 2A, OTP input on Step 2B, and error banner on failure.
- **Keyboard:** `Tab` navigates input → primary CTA → resend → change email; `TextInputAction.done` submits.
- **Pointer/touch:** Every button, `"Resend code"`, `"Use a different email"`, and OTP input container meets `>= 48x48dp` hit target with safe spacing between actions.
- **Labels / semantics:** `Semantics(header: true)` on step titles; `liveRegion: true` on OTP error text, Step 3 progress text, and single resend-ready announcement. Device role badge announces *"This device role: Secondary device"* (or Primary).
- **Contrast & Reduced Motion:** `>= 4.5:1` AA contrast in Light/Dark; instant transitions & static progress icon when `context.sbReducedMotion == true`.

## Acceptance checks
- [ ] Explains union merge of local history with **no** "discard local history" option.
- [ ] Explains handle preservation rule when signing into an account with an existing primary device.
- [ ] Offline disables sign-in actions with *"Connect to the internet to sign in."* and causes zero mutations.
- [ ] Email OTP flow matches Claim (validation, paste, cooldown, no password, transient email cleared on leave).
- [ ] Success screen shows preserved primary handle, this device's role (`Primary` / `Secondary`), and restored/merged counts without showing email.
- [ ] Error states (`device_key_already_bound`, `signature_invalid`, `sync_paused`, `5xx`, invalid OTP) preserve local data cleanly.
- [ ] Direct access to `/account/sign-in` while `disclosure_acknowledged_at == NULL` redirects to `/onboarding`.
