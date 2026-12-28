# Screen — account-claim

## Purpose
- **Actor:** `local_only` or `anonymous_cloud` user choosing to make their streak history recoverable across device loss and reinstall via a verified email one-time code (OTP).
- **Job:** Understand what Claim Account keeps/merges and how the pseudonym handle rule works, verify ownership with a 6-digit email OTP (no password), complete the atomic server-side merge, and view the merged counts confirmation.
- **Entry point:** `/account/claim` (from `/profile` *"Claim Account for Recovery"* / *"Claim Account"*, from Enable Anonymous Sync sheet *"Claim Account Instead"*, or from `/account`).
- **Observable success outcome:** User sees their primary `display_handle`, exact merged counts (`habits`, `check_ins`, `badge_unlocks`, plus `habit_pause_periods`/`shield_usages` when applicable), `account_state` transitions to `claimed`, `claim_idempotency_key` clears, and **"Continue"** routes to `/profile`.

## Hierarchy and primary action

### Step 1 — Entry & Explanation
1. **Top App Bar:** Back arrow + title **"Claim Account"**.
2. **Heading & Value Summary:** *"Make your streaks recoverable"* — keeps all local habits, check-ins, shields, and badges. If `anonymous_cloud` is currently active, include an explicit callout: *"Both this device and your anonymous cloud backup will merge automatically without duplicates."*
3. **Pseudonym Handle Rule Card (`SbSurfaceCard`):**
   - *"Claiming into a fresh account keeps this device's current handle (`<display_handle>`). Signing into an existing account keeps that account's handle and adds this device as a secondary device."*
4. **What Is & Isn't Stored List:**
   - **Stored for recovery:** your habits, check-ins, pause periods, shield usages, badges, and pseudonym handle.
   - **Email privacy:** *"Used only to send your sign-in code. Never shown publicly, never stored in app history, and never shared with other users."*
   - **Never stored or transferred:** no password, no recovery phrase, and your Ed25519 private key stays on this device.
5. **Primary action:** Full-width filled button **"Continue with Email"** (advances to Step 2 Email).
6. **Secondary link:** *"I already have an account"* (`-> /account/sign-in`).

### Step 2A — Email Input
1. **Top App Bar:** Back arrow (returns to Step 1) + **"Claim Account"**.
2. **Prompt:** *"Enter your email to receive a 6-digit verification code. No password needed."*
3. **Email Field (`TextFormField`):** `keyboardType: TextInputType.emailAddress`, `autofillHints: [AutofillHints.email]`, `autocorrect: false`, trimmed before validation. Never persisted to SQLite, `shared_preferences`, outbox, or logs.
4. **Inline Error Slot:** Validation error (*"Enter a valid email address."*), offline error (*"Connect to the internet to claim your account."* + **"Retry"**), or rate-limit/server error.
5. **Primary action:** **"Send code"** (`>= 48dp` height; disabled while sending or when offline).

### Step 2B — 6-Digit OTP Verification
1. **Top App Bar:** Back arrow (returns to Step 2A to change email) + **"Verify Email"**.
2. **Prompt:** *"We sent a 6-digit code to <entered email>."* (Shown **only** in transient route memory; cleared immediately when leaving `/account/claim`.)
3. **OTP Input (`SbOtpCodeField`):**
   - 6-digit numeric input, `AppTheme.codeMono` + `AppTheme.tabularFigures`, `AutofillHints.oneTimeCode`.
   - Full clipboard paste support (strips spaces/hyphens, takes first 6 digits).
   - Inline error message slot for invalid/expired OTP (*"That code didn't work or expired. Check the 6 digits or request a new code."*).
4. **Primary action:** **"Verify & Claim"** (enabled when 6 digits entered and online).
5. **Secondary actions:**
   - **"Resend code"** with cooldown countdown (`Resend in 60s` in `tabularFigures` → enabled **"Resend code"** when timer reaches `0`).
   - **"Use a different email"** text button (returns to Step 2A).

### Step 3 — Atomic Merge Progress (short blocking dialog)
- Non-cancellable `PopScope(canPop: false)` modal dialog shown **only** during the atomic `verifyEmailOtp` + `claim-account` network call.
- Indeterminate `CircularProgressIndicator` (static icon when `context.sbReducedMotion == true`) + live-region stepped status text:
  1. *"Verifying this device…"*
  2. *"Merging your history…"*
  3. *"Finishing up…"*
- Reassuring caption: *"Keep the app open for a moment. If interrupted, you can safely retry without duplicating data."*

### Step 4 — Success Summary
1. **Hero Confirmation (`SbHeroCard`):** Checkmark icon (`statusActive`) + heading **"Account claimed"**.
2. **Account Identity Row:** Primary pseudonym **`display_handle`** + pill **"Recoverable account"** (no email shown on summary!).
3. **Merged Counts Card (`SbSurfaceCard`):** Tabular-figure rows:
   - `Habits` — `<n>`
   - `Check-ins` — `<n>`
   - `Badges` — `<n>`
   - `Pause periods` — `<n>` *(show when > 0 or always for full transparency)*
   - `Shield usages` — `<n>` *(show when > 0 or always for full transparency)*
4. **Primary action:** Full-width filled button **"Continue"** (`-> /profile`, replaces claim stack). Sync worker runs push-then-pull in background; `/profile` reflects `Synced` (or `Pending upload` / `Offline`).

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scrollable body with sticky bottom primary CTA above the keyboard (`viewInsets.bottom` respected via `SafeArea` + scroll). Horizontal padding `20dp` (`spacing.xl`).
- **Medium (`600–839dp`) & Wide (`>= 840dp`):** Centered single-column form container (`maxWidth: 520dp–560dp`) so email and OTP inputs stay comfortable and scannable on tablets.
- **Touch targets:** All buttons, `"Resend code"`, `"Use a different email"`, and OTP input container meet `>= 48dp` height.
- **Virtual keyboard:** Opening the keyboard automatically scrolls the active field and primary CTA into view; `Enter` / `Done` submits valid email or 6-digit OTP.
- **Orientation:** Portrait and landscape supported; scrollable body keeps email/OTP fields, inline errors, and sticky CTA reachable in short landscape viewports while preserving step state on rotation.
- **Platform navigation:** Back button pops step-by-step (2B → 2A → 1 → prior route) except during Step 3 atomic merge dialog (`canPop: false`). Leaving `/account/claim` clears email and OTP controllers immediately (`dispose()`).
- **Offline:** Zero local data written if offline. `"Send code"` / `"Verify & Claim"` are disabled or show inline offline error + **"Retry"**.

## States
- **initial:** Step 1 explanation loaded immediately with current `display_handle` from local identity. If `CloudMode.unavailable`, renders static *"Cloud Sync isn't configured in this build"* card + **"Back to Profile"**.
- **loading:** Inline spinner on **"Send code"** / **"Resend code"**; non-cancellable Step 3 dialog during atomic verify + `claim-account`.
- **success:** Step 4 displays primary handle + merged counts + **"Continue"** button.
- **empty:** Zero-habit user can still claim an account cleanly; merged counts show `0` without errors.
- **error:** All error states below preserve `account_state`, local SQLite rows, outbox, and `claim_idempotency_key`:
  | Error Condition | User-Facing Copy | Actions |
  | --- | --- | --- |
  | Offline / no network | *"Connect to the internet to claim your account."* | **"Retry"** |
  | Invalid email format | *"Enter a valid email address."* | Edit email |
  | Invalid / expired OTP | *"That code didn't work or expired. Check the 6 digits or request a new code."* | Edit OTP / **"Resend code"** |
  | Wrong / unverified email | *"Verify you entered the email where you received the code."* | **"Use a different email"** |
  | `signature_invalid` / `signature_expired` | *"Couldn't verify this device. Try again."* | **"Retry"** (re-signs fresh payload, keeps idempotency key) |
  | `device_key_already_bound` | *"This device key is already linked to another account."* | **"Sign In Instead"** (`/account/sign-in`) · **"Keep Using Locally"** |
  | `account_merged` (response-lost recovery) | *"This history was already claimed — sign in to finish."* | **"Sign In to Finish"** (`/account/sign-in`) |
  | `idempotency_key_conflict` | *"Couldn't complete this claim safely. Please try again from your account screen."* | **"Retry"** |
  | Generic `5xx` / timeout | *"Something went wrong on our end. Your data is safe on this device."* | **"Retry"** |
- **disabled:** **"Send code"** disabled when offline or in-flight; **"Verify & Claim"** disabled until 6 digits entered, offline, or in-flight; **"Resend code"** disabled during active cooldown timer.

## Component mapping
- **Existing project components and tokens reused:** Reuses `SbSurfaceCard`, `SbHeroCard`, `SbWarningBanner` (if `anonymous_cloud` merge note emphasized), `SbErrorBanner`, `FilledButton`, `OutlinedButton`, `TextButton`, `TextFormField`, `AppTheme.codeMono`, `AppTheme.tabularFigures`, and Slate Kinetic semantic tokens (`surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `borderStrong`, `brandPrimary`, `statusActive`, `error`/`errorContainer`/`onErrorContainer`, `spacing.xl`/`lg`/`md`/`sm`/`touchMin`, `radii.card`/`control`/`pill`).
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbOtpCodeField` — *Deviation rationale:* Standard M3 `TextFormField` lacks built-in 6-digit OTP paste sanitization (stripping spaces/hyphens), `AutofillHints.oneTimeCode` wiring, and consistent monospace tabular cell styling; a focused reusable widget guarantees identical accessible OTP behavior across `/account/claim` and `/account/sign-in`.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - *Reuse:* Zero new hex tokens required; all surfaces, borders, and statuses map 1:1 to approved Slate Kinetic v1.0 tokens (`system-delta.md`).

## Interaction and accessibility
- **Focus:** Moves automatically to email input on Step 2A, to OTP input on Step 2B, and to error banner / invalid field on failure.
- **Keyboard:** `Tab` navigates cleanly through input → primary CTA → resend → change email. `TextInputAction.done` submits.
- **Pointer/touch:** Every button, `"Resend code"`, `"Use a different email"`, and OTP input container provides a `>= 48x48dp` hit target with clear ripple/pressed feedback and safe spacing between navigation and submit actions.
- **Labels / semantics:**
  - Step headings use `Semantics(header: true)`.
  - `SbOtpCodeField` announces *"6-digit verification code"*, current digit count, and error text via `liveRegion: true`.
  - Resend cooldown announces **once** when timer expires (*"You can resend the verification code now"*) — does not announce every second.
  - Step 3 progress dialog announces each step change via `liveRegion: true`.
- **Contrast:** Error messages, OTP digits, cooldown timer, and handle card all meet `>= 4.5:1` contrast in Light & Dark themes.
- **Reduced motion:** Instant step transitions and static progress indicator inside Step 3 dialog when `context.sbReducedMotion == true`.

## Acceptance checks
- [ ] Step 1 clearly explains local preservation, anonymous cloud merge (when `anonymous_cloud`), email privacy, and pseudonym handle adoption vs preservation rule.
- [ ] No password field appears anywhere in `/account/claim`.
- [ ] Email validation rejects malformed addresses locally; email input is never persisted in SQLite/outbox/logs and is cleared on leaving `/account/claim`.
- [ ] 6-digit OTP input supports clipboard paste (ignoring spaces/hyphens) and resend cooldown countdown using tabular numerals.
- [ ] Step 3 blocking dialog shows stepped progress labels only for the atomic merge call.
- [ ] Success screen displays primary pseudonym handle (no email!) and merged counts, then **"Continue"** routes to `/profile`.
- [ ] Every failure state (`offline`, invalid OTP, `signature_invalid`, `signature_expired`, `device_key_already_bound`, `account_merged`, `5xx`) matches copy/recovery actions and preserves local data and `claim_idempotency_key`.
- [ ] Unclipped with keyboard open and at `2.0x` text scale across Compact/Medium/Wide breakpoints.
