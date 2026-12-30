# Screen — recovery-and-crisis

> **Route:** `/pulse/recovery` (Recovery Setup, Unlock & Key-Conflict Re-Encrypt) + modal **Private Crisis Support Sheet** (triggered from `classify-pulse-writing` returning `safety_status: "crisis_support"`)

## Purpose
1. **Recovery Setup & Unlock (`/pulse/recovery`):** Let users wrap their owner-only encryption DEK with a formatted **recovery code** or custom **passphrase** (Argon2id + random salt, `pulse_key_envelopes`), disclose permanent-loss risk honestly, unlock encrypted writings on a new device, and resolve account key conflicts with resumable re-encryption.
2. **Private Crisis Support Sheet (modal):** When online server classification flags `safety_status: "crisis_support"`, quietly present region-tailored private helpline resources (`IN`, `US`, `GB`, `CA`, `AU`, or `GLOBAL` fallback) without alarmist styling or implying anyone else read the writing.

## Hierarchy and primary action

### A. Recovery Setup Mode (`/pulse/recovery` when no envelope yet)
1. **Top App Bar:** Back + title (`"Recovery key"`).
2. **Permanent-Loss Disclosure Banner:** Clear calm banner stating: *"Only you can decrypt your writings. If you lose both this device and your recovery code or passphrase, old encrypted writings cannot be recovered — not even by Streak Buddy."*
3. **Method Selector (`SegmentedButton`):** **`Recovery code`** (default) vs **`Passphrase`**.
4. **Recovery Code Flow:**
   - Displays generated formatted recovery code in `AppTheme.codeMono` inside a bordered subtle well with one-tap **`Copy code`** button (`>= 48dp`).
   - Required checkbox: **`"I saved this recovery code somewhere safe"`**.
   - Primary CTA: **`Save recovery setup`** (disabled until checkbox is checked).
5. **Passphrase Flow:**
   - Passphrase input + Confirm passphrase input (obscured by default with accessible show/hide toggle `>= 48dp`).
   - Clear guidance (minimum length & non-empty match).
   - Primary CTA: **`Save passphrase`**.

### B. Unlock / Key-Conflict Mode (`/pulse/recovery` when locked or key conflict)
1. **Top App Bar:** Back + title (`"Unlock writings"` or `"Unlock account key"`).
2. **Context Banner:**
   - *New device:* *"Enter your recovery code or passphrase to decrypt your writings on this device."*
   - *Key conflict:* *"This account uses a different encryption key than this device. Enter your account recovery code or passphrase to safely re-encrypt and sync your local writings."*
3. **Input Field:** Accepts recovery code (normalized, whitespace/case-tolerant) or passphrase, with show/hide toggle.
4. **Primary CTA:** **`Unlock writings`** (or **`Unlock & re-encrypt`** during key conflict).
5. **Honest Lost-Secret Disclosure:** Quiet link/expandable note explaining there is no server backdoor if both old device and recovery secret are permanently lost.

### C. Private Crisis Support Sheet (modal bottom sheet)
1. **Header:** Calm heart/shield/support icon + title **`"You don't have to carry this alone"`** (calm neutral/info palette — **no** alarmist red banner).
2. **Privacy Reassurance Copy:** *"No one else has read what you wrote. These free, confidential resources are shown privately on your device."*
3. **Region Helpline List:** Tailored to response `helplines[]` (`IN`, `US`, `GB`, `CA`, `AU` + `GLOBAL` fallback). Each card shows helpline name, short description/contact number, and accessible action buttons (`>= 48dp`):
   - **`Call`** (opens OS dialer link when contact is a phone number)
   - **`Copy`** (copies number/contact with calm `"Copied"` feedback)
   - **`Visit`** (opens external URL if present)
4. **Dismiss Action:** Calm **`Close`** button — never traps the user or blocks editing/deleting their writing.
5. **Online-only note (in Privacy/Help, not alarmist):** Automated crisis support runs only during online classification; offline/local-only writings are not scanned on-device.

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scrollable form for `/pulse/recovery` respecting soft keyboard insets (`viewInsets.bottom`); **Private Crisis Support Sheet** opens as a scrollable modal bottom sheet (`radii.sheetTop: 24dp`, `SafeArea`).
- **Medium (`600..839dp`) & Wide (`>= 840dp`):** Centered constrained form/dialog container (`maxWidth: 520–560dp`) so recovery code boxes and inputs stay crisp and readable.
- **Mobile & Native (phone/tablet):** Respects `SafeArea` (safe areas for notch/home indicator), **touch** targets `>= 48x48dp` (`spacing.touchMin`), **virtual keyboard** (`viewInsets.bottom` ensures unlock input and submit CTA stay visible), **orientation** (portrait and landscape scrollable forms/sheets), **scroll** containers for long helpline lists and `2.0x` text scaling, **platform navigation** (native back gesture/button via GoRouter behind Device-Loss Disclosure guard; modal sheet dismisses via swipe-down, scrim tap, Escape, or `Close`), and clipboard copy feedback without logging secrets.

## States
- **initial:**
  - *Setup:* Generates a fresh formatted recovery code locally on entry (never stored in SQLite).
  - *Unlock:* Empty input awaiting recovery code or passphrase.
  - *Crisis Sheet:* Displays returned `helplines[]` immediately.
- **loading:**
  - Calm inline progress indicator during Argon2id key wrap/unwrap or envelope upload (`pulse_key_envelopes`).
  - During key-conflict re-encryption, shows resumable step progress (*"Re-encrypting your writings locally…"*).
- **success:**
  - *Setup:* Calm confirmation (`SbInfoBanner` using `statusActive`): *"Recovery is active. Your key envelope is safely backed up."*
  - *Unlock:* Unwraps DEK into OS secure storage (`streak_buddy.pulse.dek_v1`), clears locked state, returns user to **My Writings** with decrypted text.
  - *Crisis Sheet:* Dismisses cleanly when user selects **`Close`**.
- **empty:** N/A — recovery code is generated locally on entry; crisis sheet always includes `GLOBAL` fallback if region map has no specific country entry.
- **error:**
  - *Wrong recovery code/passphrase:* Calm `SbErrorBanner` (`liveRegion: true`): *"That recovery code or passphrase didn't match. Nothing was erased — check for typos and try again."* Keeps focus for retry.
  - *Offline during envelope fetch/upload:* Calm notice with **`Retry`**; never loses local writings.
  - *Passphrase mismatch:* Inline validation error before submission.
- **disabled:** **`Save recovery setup`** is disabled until `"I saved this recovery code somewhere safe"` is checked (and during active Argon2id wrap/upload).

## Component mapping
- **Reused project components:**
  - `SbSurfaceCard` for recovery code display box and individual helpline rows.
  - `SbInfoBanner` for permanent-loss disclosure, unlock reassurance, and **Private Crisis Support** privacy header.
  - `SbErrorBanner` for wrong secret / network failure (`liveRegion: true`).
  - `SbConfirmationSheet` visual scaffold (`radii.sheetTop: 24dp`, `SafeArea`, scrollable for `2.0x` scale) for modal sizing and spacing.
  - Flutter M3 `SegmentedButton` (`Recovery code` / `Passphrase`), `CheckboxListTile` (`>= 48dp`), `TextField`, `FilledButton`, `OutlinedButton`.
- **Reused project design tokens:** `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.surfaceSubtle`, `colors.borderHairline`, `colors.brandPrimary`, `colors.brandOnPrimary`, `colors.statusActive`, `colors.statusProtected`, `colors.warning`, `colors.error` (wrong-secret inline error only — never on Crisis Support Sheet), `colors.textPrimary`, `colors.textSecondary`, `spacing.xs..xxxl`, `spacing.touchMin`, `radii.card`, `radii.control`, `radii.sheetTop`, `AppTheme.codeMono`.
- **Proposed new component (provisional — see `system-delta.md`):**
  - **`SbCrisisSupportSheet`** — **Deviation decision:** new dedicated modal sheet rather than reusing destructive `SbConfirmationSheet`. **Rationale:** Crisis support requires calm, non-judgmental styling (zero alarmist red), explicit privacy reassurance (*"No one else has read what you wrote"*), and region-tailored helpline cards with Call / Copy / Visit actions.

## Interaction and accessibility
- **Focus:** Setup: Back → Disclosure → Method selector → Code/Copy (or Passphrase inputs) → Confirmation checkbox → Primary CTA. Crisis Sheet: traps focus on header → Privacy note → Helpline Call/Copy/Visit controls → `Close`, restoring prior focus on dismiss.
- **Keyboard:** Full Tab/Shift-Tab order, Enter submits unlock form, Escape dismisses Crisis Sheet.
- **Pointer/touch:** Copy code button, checkbox row, show/hide toggle, Call/Copy/Visit helpline buttons, and Close button are all `>= 48x48dp`.
- **Labels/semantics:** `Semantics(liveRegion: true)` on `"Recovery code copied"`, unlock errors, re-encrypt completion, and `"Number copied"` feedback; **never** announces raw recovery code unnecessarily inside error logs or snackbar traces.
- **Contrast:** Normal text `>= 4.5:1`, borders `>= 3:1` in Light and Dark themes. Crisis Support Sheet explicitly avoids harsh red (`colors.error`) surfaces — uses calm neutral/info tones (`colors.surfaceCard`, `colors.statusProtected` or `colors.surfaceSubtle`).
- **Reduced motion:** Modal sheet transition and progress feedback respect `MediaQuery.disableAnimationsOf(context)`.

## Acceptance checks
- [ ] Recovery setup generates a formatted recovery code and keeps **`Save recovery setup`** disabled until `"I saved this recovery code somewhere safe"` is checked.
- [ ] Permanent-loss disclosure clearly states losing both device and recovery secret permanently locks old encrypted ciphertext.
- [ ] Wrong recovery code/passphrase fails cleanly with non-destructive messaging and preserves all local data.
- [ ] Key-conflict unlock re-encrypts local writings resumable/idempotently and releases held `pulse_push` events.
- [ ] **Private Crisis Support Sheet** shows calm non-judgmental styling (no alarmist red banners), explicitly states no one else read the text, and provides Call/Copy/Visit actions for `IN`/`US`/`GB`/`CA`/`AU`/`GLOBAL`.
- [ ] Unclipped at `2.0x` text scale in Light and Dark themes; all targets `>= 48x48dp`.
