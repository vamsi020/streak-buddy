# Flows — 002-slice-2-cloud-sync-auth-claim-account

> **Layer 1 — Universal UX & User Flows.** Stack-neutral actors, jobs-to-be-done, primary/recovery journeys, copy intent, and state transitions. Authored prior to Layer 2 screen contracts (`screens/*.md`) and component deltas (`system-delta.md`).

## Actors

1. **Local-Only User (`local_only` / `CloudMode.unavailable`)**
   - **Context:** Existing Slice 1 user (or fresh install) who has not enabled cloud sync, or who is running a build without Supabase configuration (`CloudMode.unavailable`).
   - **Job-to-be-done:** Continue tracking habits offline with zero friction, zero network requirement, and zero PII; optionally understand whether cloud sync is available in this build and what trade-offs apply before turning anything on.
   - **Observable success:** All Slice 1 flows behave identically offline; in unconfigured builds the cloud card states truthfully that sync is not configured (zero dead controls); in configured builds the user can opt into Anonymous Cloud Sync or directly Claim an Account without losing local data.
   - **Constraints:** Offline/airplane mode is nominal; privacy sensitivity; must never be forced to sign in or lose local history.

2. **Anonymous Cloud Backup User (`anonymous_cloud`)**
   - **Context:** User who opted into optional, device-bound Supabase Anonymous Cloud Sync (zero PII) to back up their habits/check-ins/shields/badges without entering an email.
   - **Job-to-be-done:** Monitor sync status, manually trigger sync or retry dead letters, toggle pseudonymous visibility tier, turn off sync or delete their cloud copy, and clearly understand that losing this device/session/key makes anonymous cloud data **unrecoverable** until they claim an account.
   - **Observable success:** Sync outbox drains FIFO in the background without blocking local writes; status accurately distinguishes `Syncing`, `Synced`, `Pending upload`, `Offline`, and `Needs attention`; non-recoverability warning stays prominent until claimed.
   - **Constraints:** No email/password credential exists yet; Ed25519 key stays in OS secure storage and never leaves the device.

3. **Claimed / Multi-Device User (`claimed`)**
   - **Context:** User who verified an email one-time code (OTP) to claim an anonymous account (or signed in on a new/reinstalled device to recover an existing claimed account).
   - **Job-to-be-done:** Protect streak history across device loss/reinstall, merge local history deterministically across devices (union-of-dates), manage/revoke bound devices, control pseudonymous public visibility, and explicitly sign out, delete the cloud copy, or delete the account & cloud data without ever losing local SQLite data automatically.
   - **Observable success:** Claim merges all local/anonymous-cloud history atomically with handle adoption (fresh account) or preservation (existing account); new-device sign-in restores history and binds as secondary device; device list accurately marks primary vs secondary and allows revoking other devices online; destructive actions require explicit confirmation and clearly state exact scope.
   - **Constraints:** Email is never stored in app tables, logs, or public surfaces; no passwords, recovery phrases, or private key exports; no photo proof uploads (deferred out of Slice 2).

## Journeys

### Journey 1: Local-Only Build (`CloudMode.unavailable`)
1. **Entry:** User runs a build missing valid `--dart-define=SUPABASE_URL` / `--dart-define=SUPABASE_ANON_KEY`.
2. **System behavior:** `SupabaseConfig.mode` resolves to `CloudMode.unavailable`. No Supabase SDK initialization and zero network calls occur.
3. **Onboarding (`/onboarding`):** Displays the exact Slice 1 local-only device-loss disclosure copy. Checkbox and *"Start Tracking Offline"* gate remain mandatory.
4. **Profile (`/profile`):** Replaces Slice 1's *"Coming in Slice 2"* card with a truthful, strictly non-interactive informational card: *"Cloud Sync isn't configured in this build — your data stays on this device."* Zero dead buttons, zero disabled toggles pretending to be clickable, zero error banners.
5. **Storage Reminder (`/profile`):** Remains the Slice 1 local-only warning with the `disclosure_acknowledged_at` date.
6. **Direct route access (`/account*`):** If a deep link or programmatic navigation targets `/account`, `/account/claim`, `/account/sign-in`, or `/account/devices` while `CloudMode.unavailable` (after onboarding disclosure is acknowledged), display the same truthful non-interactive *"Cloud Sync isn't configured in this build"* state with a single **"Back to Profile"** action. Never initialize network clients or crash.

### Journey 2: Enable Anonymous Cloud Sync (`local_only` → `anonymous_cloud`)
1. **Entry:** From `/profile` Cloud Sync & Account card (or `/account`) in `CloudMode.available` and `account_state == local_only`, user taps **"Enable Cloud Sync"**.
2. **Offline check:** If the device is offline before opening/confirming, show an inline/snackbar message (*"Connect to the internet to enable Cloud Sync."*) and leave state at `local_only` (zero local mutation).
3. **Confirmation sheet (mandatory non-recoverability disclosure):** Presents plain-language warning before any auth or network call:
   - *"Anonymous Cloud Sync backs up your data from this device only. It cannot be recovered if you lose this device or uninstall the app. Claim an Account to make it recoverable."*
   - Actions: **"Enable Anonymous Sync"** (primary), **"Claim Account Instead"** (secondary → routes to `/account/claim`), **"Not Now"** (dismisses sheet with no state change).
4. **Activation (on confirm):** App ensures local Ed25519 identity exists, checks connectivity again, creates an anonymous Supabase Auth session, signs canonical `bind_device` payload, calls `POST /functions/v1/bind-device-identity`, persists session strictly in OS secure storage (`streak_buddy.cloud.session_v1`), sets `cloud_account.account_state = 'anonymous_cloud'` and `user_id` atomically, and schedules non-blocking FIFO outbox drain (`sync_push` → `sync_pull` → `reconcileAllHabits`).
5. **Success:** Sheet closes; `/profile` and `/account` update to `anonymous_cloud` with live sync status (`Syncing…` → `Synced <relative time>` or `Pending upload` if more events remain). Local-Only Storage reminder updates to the `anonymous_cloud` device-bound warning variant.
6. **Failure (before final local commit):** State stays `local_only`, local data and outbox are untouched, orphaned anonymous auth session is signed out safely on a best-effort basis, and a non-technical error banner surfaces with **"Retry"** (e.g., *"Couldn't turn on Cloud Sync right now. Your data is safe on this device."*).

### Journey 3: Claim Account via Email OTP (`local_only` / `anonymous_cloud` → `claimed`)
1. **Entry:** Reachable from `/profile` (*"Claim Account for Recovery"* when `local_only`, or primary *"Claim Account"* when `anonymous_cloud`), from the Enable Anonymous Sync sheet (*"Claim Account Instead"*), or from `/account`. Route: `/account/claim`.
2. **Step 1 — Entry & Explanation:**
   - Heading: *"Claim Account"*.
   - Plain-language summary: keeps all local habits, check-ins, shields, and badges; if `anonymous_cloud` is active, explicitly states that both this device and the anonymous cloud backup will merge without duplicates; makes the account recoverable on a new device via a 6-digit email one-time code (no password).
   - **Pseudonym handle rule:** clearly explains that claiming into a fresh account adopts this device's current `display_handle`, whereas signing into an existing account keeps that account's primary handle and binds this device as secondary.
   - **Privacy boundary ("What is & isn't stored"):** email is used only by Supabase Auth for sign-in and is never shown publicly, never written to app SQLite/outbox/logs, and never exposed in public views.
   - Primary CTA: **"Continue with Email"** (or directly reveals/focuses the email input step on compact single-step layout).
3. **Step 2 — Credential Entry (Email → 6-digit OTP):**
   - **Email sub-step:** single email input (trimmed, basic email shape validation; never persisted locally or logged). Primary button **"Send code"**. Offline before submit shows inline error with **"Retry"** and disables send. No password field.
   - **OTP sub-step:** announces code sent to the entered email (displayed only in transient route memory while authenticating; cleared immediately on navigating away). 6-digit numeric OTP input supporting full OS paste (strips spaces/dashes, truncates to 6 digits, auto-focuses). Primary button **"Verify & Claim"**. Secondary button **"Resend code"** with cooldown countdown (e.g., `Resend in 60s` → `Resend code`). Option to change email returns to email sub-step.
4. **Step 3 — Atomic Merge Progress (short blocking dialog):**
   - Non-cancellable dialog shown **only** during the atomic verify + `claim-account` network call so users cannot interrupt session swap mid-flight.
   - Stepped status labels (announced via live region): *"Verifying this device…"* → *"Merging your history…"* → *"Finishing up…"*.
   - If app is backgrounded/killed during the call, `claim_idempotency_key` stays persisted in `cloud_account` so reopening allows safe idempotent retry (`already_claimed` response returns stored result without re-merging).
5. **Step 4 — Success Summary:**
   - Displays confirmation heading (*"Account claimed"*), the account's primary pseudonym `display_handle`, and merged counts summary (`habits`, `habit_pause_periods` if >0, `check_ins`, `shield_usages` if >0, `badge_unlocks` — omitted or `0` clearly formatted in tabular figures).
   - Primary CTA: **"Continue"** → navigates to `/profile`. Triggers follow-up push-then-pull sync; status shows `Synced` (or `Pending upload` / `Offline` if follow-up goes offline after claim).
6. **Failure states (zero local data loss; `account_state`, local rows, outbox, and `claim_idempotency_key` preserved):**
   - **Offline / no network:** inline error *"Connect to the internet to claim your account."* + **"Retry"**.
   - **Invalid email format:** inline field validation error (*"Enter a valid email address."*), zero network call.
   - **Invalid or expired OTP:** inline field error (*"That code didn't work or expired. Check the 6 digits or request a new code."*) + **"Resend code"** enabled when cooldown elapsed.
   - **Unverified / wrong email state:** clear inline prompt to verify the email address matches where the code was sent, with option to edit email.
   - **`signature_invalid` / `signature_expired` (422):** *"Couldn't verify this device. Try again."* + **"Retry"** (re-signs with fresh `issued_at` / nonce while keeping same `claim_idempotency_key`).
   - **`device_key_already_bound` (409):** *"This device key is already linked to another account."* Offers **"Sign In Instead"** (`/account/sign-in`) and **"Keep Using Locally"**.
   - **`account_merged` (409 — response-lost recovery):** *"This history was already claimed — sign in to finish."* Primary CTA routes to `/account/sign-in` to complete the idempotent session switch.
   - **Generic `5xx` / timeout:** *"Something went wrong on our end. Your data is safe on this device."* + **"Retry"**.
   - **`idempotency_key_conflict` (409):** rare state mismatch — offers safe retry guidance without wiping local rows.
   - **Back navigation:** leaving `/account/claim` immediately clears the email and OTP text controllers from memory.

### Journey 4: Sign In / New-Device Recovery (`/account/sign-in`)
1. **Entry points:**
   - `/profile` or `/account` secondary action (*"I already have an account"*)
   - Claim failure recovery (`device_key_already_bound` or `account_merged` shortcuts)
   - Fresh install after completing `/onboarding` disclosure (optional — never bypasses `/onboarding` gate)
2. **Explanation step:**
   - Plainly explains: signing in restores cloud history to this device **and keeps any local history on this device** by merging it with union-of-dates rules (no local deletion, no "discard local history" option).
   - **Handle preservation rule:** *"If this account already has a primary device, this account's existing handle will be kept and this device will be added as a secondary device."*
   - Explicitly notes the device's Ed25519 key is bound to the account; private keys are never copied or transferred between devices.
3. **Credential step:** Identical confirmed Supabase email OTP flow as Claim (email validation, *"Send code"*, 6-digit OTP + paste, *"Resend code"* cooldown, transient email cleared on leave). When offline, actions are disabled with helper *"Connect to the internet to sign in."*
4. **Progress & Bind step:** Short non-cancellable dialog: *"Verifying your account…"* → *"Linking this device…"* → *"Restoring your history…"*. Authenticates target session, binds this device's Ed25519 key via `bind-device-identity` (secondary if account already has primary), updates `account_state = 'claimed'`, then pushes local outbox + pulls all `sync_pull` pages in dependency order + runs `reconcileAllHabits()`.
5. **Success summary:** Shows restored cloud counts plus local merge summary, active primary `display_handle`, and a note that this device is now linked (primary or secondary). **"Continue"** routes to `/profile`.
6. **Failure states:** Mirror Claim / offline rules. If this device's Ed25519 key is actively bound to a *different* user (`device_key_already_bound`), explain clearly and offer *"Sign in to the linked account"* or *"Keep using locally"*. If `sync_pull` exceeds the 20 MB staging guard (`sync_paused`), keep the account claimed, show a non-blocking recovery banner, and preserve local data.

### Journey 5: Manage Devices (`/account/devices`)
1. **Entry:** From `/profile` (*"Manage Devices"* when `claimed`) or `/account`. Route: `/account/devices`.
2. **Content:** Lists `device_identities` rows owned by `auth.uid()` (read-only client SELECT via RLS; revocation via Edge Function/RPC when supported).
   - Each row displays: device `display_handle`, truncated/grouped `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`), role pill (**"Primary"** vs **"Secondary"**), **"This device"** badge on the active local key, and binding status (`Active` vs `Revoked`).
3. **Revoke another device:**
   - Only non-current active devices show a **"Remove"** button (`>= 48x48dp`).
   - Online tap opens an explicit confirmation dialog naming the device's handle/fingerprint and stating: *"Removing this device stops it from syncing to your account. Existing synced history stays intact, and local data on that device isn't deleted remotely."* Actions: **"Cancel"** / **"Remove Device"** (destructive).
   - Offline: **"Remove"** button is disabled with clear helper text (*"Connect to the internet to remove a device."*).
   - Note: Already-valid JWTs on a revoked device expire within ≤1 hour; subsequent sync RPCs immediately reject `device_key_not_bound`.
4. **This device:** Cannot be accidentally removed from this list (directs the user to *"Sign Out on This Device"* on `/account` / `/profile` instead).
5. **Loading / Empty / Error:** Skeleton list while fetching; non-blocking error banner with **"Retry"** on fetch failure; single-device state clearly shows *"Only this device is linked to your account."*

### Journey 6: Visibility Tier Toggle (`anonymous` ↔ `public`)
1. **Entry:** Segmented selector on `/profile` Cloud Sync & Account card (and mirrored on `/account`), matching `/profile` Appearance `SegmentedButton` pattern.
2. **Options:** `Anonymous` (default) · `Public (pseudonym)`.
3. **Plain-language helper text:**
   - *"Anonymous: only you can see your cloud data. Public (pseudonym): signed-in users can see your pseudonym handle and habit names — never your email, notes, check-in timestamps, shields, or other private data."*
4. **States:**
   - **`local_only`:** Segmented control is **disabled** with helper *"Available when Cloud Sync is on."* (Never fakes a live cloud toggle.)
   - **`anonymous_cloud` or `claimed` (online):** Selection updates optimistically in `cloud_account`, enqueues a `profile` outbox event (`{visibility_tier, updated_at}`), and schedules sync. Takes effect on the next server query (no stale cache).
   - **`anonymous_cloud` or `claimed` (offline):** Selection updates locally immediately, enqueues the `profile` outbox event, and displays helper status *"Will apply when synced"*. Converges deterministically (LWW by `updated_at`) when connectivity returns.
   - **Photo proofs note:** Explicitly no photo proof visibility or upload controls exist in Slice 2 (deferred per ADR 007).

### Journey 7: Turn Off Cloud Sync, Sign Out, Delete Cloud Copy & Delete Account & Cloud Data
Every action below keeps **local SQLite data, local files, and local outbox rows intact** — no cloud operation ever deletes local data automatically.

| Action | Available When | Network Required? | Remote Sync Rows | Device Bindings | Supabase Auth User | Local Data & Outbox | Resulting `account_state` |
| --- | --- | --- | --- | --- | --- | --- | --- |
| **Turn Off Cloud Sync** | `anonymous_cloud` | No | **Kept** (remains until deleted) | **Kept** | **Kept** (no recovery credential!) | **Kept** | `local_only` (sync worker stopped) |
| **Sign Out on This Device** | `claimed` | No | **Kept** | **Kept** | **Kept** | **Kept** | `local_only` (local session cleared) |
| **Delete Cloud Copy** (anonymous) | `anonymous_cloud` | **Yes** | **Deleted** | Revoked | **Deleted** (no recovery credential exists) | **Kept** | `local_only` |
| **Delete Cloud Copy** (claimed) | `claimed` | **Yes** | **Deleted** | Revoked | **Kept** (visibility resets to `anonymous`; user can later sign into empty account) | **Kept** | `local_only` |
| **Delete Account & Cloud Data** | `claimed` | **Yes** | **Deleted** | Revoked | **Deleted** (cascades profile) | **Kept** | `local_only` |

- **Confirmation invariants:**
  - Every destructive action opens an explicit confirmation dialog/sheet separated from benign actions (`>= 12dp` gap; never adjacent to *"Sync Now"*).
  - Dialog explicitly states what **is** deleted remotely, what happens to the **auth account**, and that **data on this device stays untouched**.
  - `delete-cloud-account` Edge Function receives `confirm: true` strictly after explicit confirmation.
  - Offline: destructive cloud-deletion actions are disabled or reject immediately with *"Connect to the internet to delete cloud data."* and mutate nothing.
  - Idempotent `401 invalid_token` on retry of an already-deleted account is treated as already deleted; client clears local session and returns to `local_only`.

### Journey 8: Onboarding & Profile Device-Loss Disclosure Variants
- **`CloudMode.unavailable` (`/onboarding`):** Retains the exact Slice 1 local-only warning wording (*"Anonymous local mode stores your cryptographic key and streak history only on this device…"*). Mandatory checkbox must be checked before *"Start Tracking Offline"* enables.
- **`CloudMode.available` (`/onboarding`):** Updates the warning banner to accurately distinguish three tiers:
  1. By default, data and cryptographic keys stay **only on this device**.
  2. Optional **Anonymous Cloud Sync** (if turned on later) still **cannot be recovered** if you lose this device or uninstall the app unless you claim an account.
  3. **Claiming an Account** with an email one-time code makes your streak history recoverable on a new device.
  - Mandatory acknowledgment checkbox wording stays accurate and gates access to `/` and all `/account*` routes (cloud auth never bypasses the disclosure gate).
- **Profile Storage Reminder Card (state-aware replacement for Slice 1 *"Local-Only Storage"*):**
  - `local_only` (or `CloudMode.unavailable`): warns local-only storage + `disclosure_acknowledged_at` date.
  - `anonymous_cloud`: warns *"Device-bound cloud backup — not recoverable if you lose this device unless you claim an account."* + `disclosure_acknowledged_at` date + subtle shortcut link to Claim.
  - `claimed`: calm informational state (never amber alarm!) — *"Recoverable account: sign in on a new device to restore your history. Your local anonymous key stays on this device and isn't transferred."*

## Recovery paths

- **Offline / Airplane Mode Everywhere:** All Slice 1 flows (habits, check-ins, undo, notes, shields, badges, archive/restore) never wait on the network. Cloud cards show calm `Offline` status (never red error banners for normal offline). Network-required actions (`Enable Anonymous Sync`, `Claim`, `Sign In`, `Remove Device`, `Delete Cloud Copy`, `Delete Account & Cloud Data`) fail gracefully with plain-language copy and zero local mutation.
- **Transient Sync Errors (timeout / 5xx / 429):** Outbox events remain pending with exponential backoff (`5 min × 2^(attempts-1)`, capped `60 min` + `0..30s` jitter). Pull is skipped to preserve push-before-pull ordering. Status shows `Pending upload` / `Offline` rather than alarmist errors.
- **Dead-Letter Events (permanent server rejection):** Only the rejected event(s) get `dead_at` set and stop draining; independent batch events still succeed. Sync status shows **`Needs attention`** (*"Some changes couldn't sync"*) with a non-blocking banner confirming local data is safe and a **"Retry"** button calling `retryDeadLetters()`.
- **Session Expiry / Revoked Device Binding:** Offline refresh failures are silent (no modal popups). Online `401` / invalid refresh shows a non-blocking *"Sign in again"* prompt on `/profile` and `/account` linking to `/account/sign-in` while keeping the local app usable. `device_key_not_bound` rejects sync safely without deleting local data.
- **Claim Crash / Response-Lost (`account_merged`):** Server already committed the merge; reopening `/profile` detects `account_merged` and shows *"Account claimed — sign in to finish"* with a shortcut to `/account/sign-in`. Re-authenticating with the same email OTP completes the idempotent session swap.
- **Pull Staging Limit (`sync_paused`):** If a multi-year full pull exceeds the 20 MB in-memory staging guard, abort safely without partial writes, keep local data intact, and surface a recoverable retry notice.
- **Cloud Account Read Failure:** If the local `cloud_account` Drift row fails to read, show an inline `SbErrorBanner` with **"Retry"** (mirroring the existing Identity Card error pattern) without blocking the rest of `/profile`.
- **Route/Disclosure Guard:** Visiting `/account`, `/account/claim`, `/account/sign-in`, or `/account/devices` while `disclosure_acknowledged_at == NULL` always redirects to `/onboarding`.

## State transitions

| Trigger / Action | Guard / Precondition | Resulting State & Visible Feedback |
| --- | --- | --- |
| App launch with missing Supabase config | `CloudMode.unavailable` | Zero network init; Slice 1 onboarding copy; `/profile` shows static non-interactive unconfigured card; `/account*` shows same static card with *"Back to Profile"*. |
| Navigate to `/account*` before onboarding | `disclosure_acknowledged_at == NULL` | GoRouter redirects to `/onboarding`; disclosure gate never bypassed. |
| Tap `"Enable Cloud Sync"` while offline | `account_state == local_only`, offline | No sheet mutation / no auth call; inline/snackbar *"Connect to the internet to enable Cloud Sync."* |
| Confirm `"Enable Anonymous Sync"` in sheet | Online, valid local Ed25519 identity | Anonymous session created + `bind-device-identity` succeeds → `account_state = anonymous_cloud`; session saved in secure storage; FIFO drain starts (`Syncing…` → `Synced` / `Pending upload`). On error: stays `local_only`, shows Retry. |
| Submit Claim (`Send code` → `Verify & Claim`) | Valid email + 6-digit OTP, online | Blocking progress dialog (*"Verifying…"* → *"Merging…"* → *"Finishing up…"*); `claim-account` atomic merge → `account_state = claimed`; clears `claim_idempotency_key`; success screen shows primary handle & merged counts; triggers push+pull. |
| Claim fails with `signature_invalid` / `signature_expired` / `5xx` | Network/crypto error | Stays in prior `account_state`; local rows/outbox/`claim_idempotency_key` retained; inline error + **"Retry"**. |
| Claim fails with `device_key_already_bound` | Key bound to another user | Stays in prior state; offers **"Sign In Instead"** (`/account/sign-in`) or *"Keep Using Locally"*. |
| Push or Claim hits `account_merged` | Source already merged server-side | Surfaces *"Account claimed — sign in to finish"* with shortcut to `/account/sign-in`; local data untouched. |
| Complete Sign In on new/reinstalled device | Valid email OTP, online | Binds device key (secondary if account has primary); preserves existing account primary handle; `account_state = claimed`; pushes local outbox + pulls all pages in dependency order + `reconcileAllHabits()`; shows restored/merged counts. |
| Toggle Visibility Tier while `local_only` | `account_state == local_only` | Control is disabled; helper *"Available when Cloud Sync is on."* |
| Toggle Visibility Tier while cloud enabled (offline) | `anonymous_cloud` or `claimed`, offline | Optimistic local update + `profile` outbox event queued; helper *"Will apply when synced"*. |
| Toggle Visibility Tier while cloud enabled (online) | `anonymous_cloud` or `claimed`, online | Optimistic local update + `profile` outbox event pushed via `sync_push`; reflects in `public_profiles`/`public_habits` on next query. |
| Confirm `"Remove Device"` on `/account/devices` | Non-current active device, online | Device binding revoked; list refreshes; revoked device rejected with `device_key_not_bound` on next sync. Offline: button disabled. |
| Confirm `"Turn Off Cloud Sync"` | `anonymous_cloud` | Sync worker stopped; remote copy retained; local data/outbox retained; `account_state = local_only`. |
| Confirm `"Sign Out on This Device"` | `claimed` | Local Supabase session cleared; remote account/data retained; local data/outbox retained; `account_state = local_only`. |
| Confirm `"Delete Cloud Copy"` | `anonymous_cloud` or `claimed`, online | `delete-cloud-account(scope: 'cloud_copy', confirm: true)` removes remote rows & revokes bindings (plus deletes Auth user only if anonymous); local session cleared; local data/outbox retained; `account_state = local_only`. |
| Confirm `"Delete Account & Cloud Data"` | `claimed`, online | `delete-cloud-account(scope: 'account', confirm: true)` removes remote rows, bindings, and Auth user; local session cleared; local data/outbox retained; `account_state = local_only`. |
| Permanent outbox rejection | Server returns `rejected` | Event marked `dead_at`, `last_error = code`; sync status shows **`Needs attention`** + banner + **"Retry"** (`retryDeadLetters()`). |
