# Flows — 003-social-pulse-anonymous-reflections-global-heatmap-habit-grou

> **Layer 1 — Universal UX & User Flows** (platform- and visual-token-neutral). Authored before `screens/*.md` and `system-delta.md`. Covers **Social Pulse Core** (Phases 1–2): question pool, free writing, weekly quota, owner-only encrypted writings, recovery-code/passphrase key wrapping, sync/key-conflict states, and private online-only crisis support.

## Actors

- **Local-Only User (`local_only`):** Uses Streak Buddy offline on a single device with no cloud account. Can browse the bundled/cached question pool, write/edit/delete encrypted reflections, and enforce the 3/week quota locally. Automated crisis detection does **not** run for local-only users in this slice (online-only server classification).
- **Anonymous Cloud User (`anonymous_cloud`):** Enabled optional anonymous cloud sync with a device-bound Ed25519 identity. Writings sync as ciphertext via `pulse_push` / `pulse_pull` and are classified transiently server-side via `classify-pulse-writing`. Must set up a recovery code or passphrase before cross-device recovery is possible.
- **Claimed Account User (`claimed`):** Bound email via Supabase Auth OTP (email lives only in Auth, never in app tables). May sign in on a secondary device or claim an account that already has a different encryption key envelope (`pulse_key_envelopes`).
- **New-Device Returning User:** Signs into a claimed account on a fresh device whose local secure storage does not yet hold the account's data encryption key (DEK). Sees a truthful **locked** state for synced writings until unlocked with the recovery code or passphrase.

**Core constraints (shared across all actors):**
- Thoughts are readable **only by their author** (AES-256-GCM encrypted with per-account DEK). No feed, comments, replies, public reflection profile, or human moderation queue.
- Weekly quota: **3 newly created writings per local calendar week** (Monday–Sunday in device local time). `week_key` is computed once at creation and stays immutable across timezone/DST shifts.
- Extensions and edits of existing writings **never** consume quota.
- Deleting an active writing created in the current week **immediately refills** the slot and excludes its prior contribution on the next server aggregate refresh.
- Crisis support detection is **online-only** (runs strictly server-side inside `classify-pulse-writing`); UI never claims offline scanning.

## Journeys

> **Primary journeys first** (user-ordered core creation, editing, sync, and safety flows), followed by key-management and account-recovery journeys.

### 1. Browse Question Pool & Answer a Prompt
1. User navigates to **Question Browser** (`/pulse/questions`) from Pulse entry.
2. User sees the calm **Weekly Quota Indicator** (`0 / 3` .. `3 / 3 used this week`) with a concise note explaining unlimited edits and delete refill.
3. User filters questions by family (`All`, `Self-reflection`, `Societal`) and optionally by an active topic chip from the cached versioned taxonomy.
4. User selects an active question prompt.
5. **Writing Editor** (`/pulse/write`) opens in **create mode** showing the selected question header, `"Only you can ever read this"` assurance badge, `"Uses 1 of your 3 weekly slots"` indicator, and distraction-free text input (max `10,000` characters).
6. User types their reflection; draft autosaves locally as encrypted ciphertext (`pulse_drafts`, never counted in quota).
7. User selects **Save**:
   - Writing is encrypted with AES-256-GCM using a fresh 96-bit nonce and AAD (`writing_id || cipher_version`).
   - Draft is cleared, quota counter increments by 1 (e.g., `1 / 3`), and a `pulse_writing_upsert` outbox event is queued when cloud sync is enabled.
   - User receives calm confirmation and returns to **My Writings** (or stays on saved writing in edit mode).

### 2. Free Write (No Question Required)
1. From **Question Browser** (`/pulse/questions`) or **My Writings** (`/pulse/writings`), user activates the persistent **Free write** CTA.
2. **Writing Editor** (`/pulse/write`) opens in **create mode** with no question header and no forced topic picker.
3. User writes freely (up to `10,000` characters), draft autosaves encrypted locally.
4. User selects **Save**; behavior matches Journey 1 step 7 (`question_id = null`, shares the same 3/week cap).

### 3. Quota Exhausted (`3 / 3`) → Extend an Existing Writing
1. User already has 3 active (`deleted_at IS NULL`) writings in the current local Mon–Sun `week_key`.
2. On **Question Browser** (`/pulse/questions`), quota reads `3 / 3 used this week`.
3. **New writing** / **Free write** creation actions are cleanly disabled with a calm explainer: *"You've used all 3 new writings this week. You can still extend or edit any existing writing — edits never use a slot."* and an explicit action **"Extend an existing writing"** linking to `/pulse/writings`.
4. User opens an existing writing (`/pulse/writings/:id`) in **extend/edit mode**, which displays `"Extending — 0 slots used"`.
5. User adds text and selects **Save**.
6. A fresh random 96-bit nonce encrypts the updated body, `updated_at` advances, quota remains `3 / 3`, and (if synced) a `pulse_writing_upsert` event queues for push and re-classification on the new revision.

### 4. Delete Writing & Immediate Slot Refill
1. From **Writing Editor** (`/pulse/writings/:id`) or **My Writings** (`/pulse/writings`), user triggers **Delete**.
2. **Delete Confirmation Sheet** appears explaining all three consequences clearly:
   - Permanent removal from this device and cloud after sync.
   - If the writing is from the current week, **your weekly slot refills immediately** (e.g., `3 / 3` → `2 / 3`).
   - Any prior anonymized aggregate contribution is excluded on the next server refresh.
3. Safe action (**Keep writing**) is separated from destructive action (**Delete writing**).
4. On confirm:
   - Writing is soft-deleted (`deleted_at` set), draft removed, `pulse_writing_delete` outbox event queued (if synced).
   - If `week_key` matches current local week, quota immediately drops by 1 and creation re-enables.

### 5. Offline Writing & Cloud Sync States
1. User writes/edits/deletes while offline or in `CloudMode.unavailable`.
2. All operations succeed immediately on-device without waiting for network.
3. On **My Writings** (`/pulse/writings`), each row shows a truthful sync indicator pairing icon + text:
   - `Local` (`local_only`): saved only on this device (or rejected due to server quota overflow; preserved locally).
   - `Pending` (`pending`): queued in outbox awaiting `pulse_push`.
   - `Synced` (`synced`): pushed to cloud and current revision accepted.
   - `Needs attention` (`error`): transient/persistent push failure with retry guidance (never alarms or loses local text).
4. When connectivity resumes, outbox drains in `created_at` order via `pulse_push`, followed by `classify-pulse-writing` for newly synced non-deleted revisions.

### 6. Recovery Code / Passphrase Setup
1. User opens **Recovery Setup** (`/pulse/recovery`) from **My Writings**, **Profile / Account**, or the post-sync gentle reminder.
2. Screen explains why recovery exists: writings are encrypted with a key only the user holds, so losing both this device and the recovery secret permanently locks old ciphertext.
3. User chooses either:
   - **Generated recovery code** (formatted, readable, copyable) — requires checking **"I saved this recovery code somewhere safe"** before enabling save.
   - **Custom passphrase** (with confirmation field and clear strength guidance).
4. Client wraps the random DEK with Argon2id + random salt (`pulse_key_envelopes`), uploads the wrapped envelope (never plaintext DEK), and records `has_recovery_envelope = 1` locally.
5. Clear confirmation shows recovery is active while reminding the user not to share or lose the secret.

### 7. New-Device Sign-In & Unlock
1. User signs into a claimed account on a new device (`/account/sign-in`).
2. `pulse_pull` syncs existing `pulse_writings` rows and `pulse_key_envelopes` is detected, while local secure storage lacks the DEK.
3. **My Writings** (`/pulse/writings`) displays a truthful **Locked State** showing the count/week grouping and sync status of encrypted writings — **never** exposing raw ciphertext noise — with a primary CTA **"Unlock writings"** linking to `/pulse/recovery`.
4. User enters their recovery code or passphrase.
5. Client attempts Argon2id unwrap locally:
   - **Success:** DEK is stored in OS secure storage (`streak_buddy.pulse.dek_v1`), writings decrypt immediately, client-side search becomes active, and user returns to **My Writings**.
   - **Failure:** Clear non-destructive message (*"That recovery code or passphrase didn't match. Nothing was erased — check for typos and try again."*). Local data and encrypted rows remain completely intact.

### 8. Account Key Conflict During Claim / Sign-In (Re-Encrypt)
1. User had local writings encrypted under a device-generated DEK, then claims or signs into an account whose `pulse_key_envelopes` holds a **different** DEK (ADR 012).
2. Device keeps its existing local DEK, **holds outgoing `pulse_push` events** so server rows aren't overwritten with unreadable ciphertext, and displays a calm banner in **My Writings** / **Recovery** explaining that an account key unlock is required to merge safely.
3. User enters the account's recovery code or passphrase.
4. Client unwraps the account DEK, runs a **resumable, idempotent re-encryption** of local writings under the account DEK (fresh nonces, same AAD format), switches active DEK, and releases held `pulse_push` events.
5. If interrupted mid-process (app closed or crash), next launch resumes cleanly without losing any writing.

### 9. Private Crisis Support Trigger (Online-Only)
1. User saves a synced writing; `classify-pulse-writing` runs server-side on the transient plaintext.
2. Server detects self-harm/crisis match and returns `200 OK` with `safety_status: "crisis_support"`, `topic_ids: []`, and region-matched `helplines[]` (`IN`, `US`, `GB`, `CA`, `AU`, or `GLOBAL` fallback). No classification row is stored and no text is echoed.
3. Client presents the calm, non-judgmental **Private Crisis Support Sheet**:
   - Explicitly reassures the user: **no one else read what you wrote**, and this resource list is shown privately only on this device.
   - Displays region-tailored helpline names, hours/description where available, and accessible **Call** / **Copy number** / **Open link** actions.
   - Uses calm neutral/info styling — **never** alarmist red banners or shaming language.
   - User can dismiss freely without blocking editing or deletion.
4. For offline / `local_only` users, UI calmly notes (in privacy/help copy, not as an error banner) that automated crisis detection only runs when online classification is active.

## Recovery paths

- **Draft abandonment / app kill mid-write:** Encrypted draft in `pulse_drafts` auto-restores the next time the user opens the editor for that question/free write or existing writing ID.
- **Cancel delete:** Dismissing the **Delete Confirmation Sheet** leaves the writing, draft, quota, and sync state untouched.
- **Character limit reached (`10,000` chars):** Live counter clearly warns as user approaches/reaches `10,000`; save blocks gracefully with inline feedback without discarding text.
- **Server quota rejection (`weekly_quota_exceeded`) after offline multi-device race:** Rejected writing stays safely on-device marked `Local` (`local_only`) with a calm explanation that another device already filled that week's 3 slots; retried automatically only after a slot for that `week_key` is freed by a delete.
- **Classification rate limited (`429`) or rejected (`422 submission_rejected`):** Writing remains safely stored and readable by its author; UI does **not** surface red alarm errors for silent background classification outcomes or loop retries endlessly (`classified_revision` marks terminal outcome).
- **Wrong recovery secret:** Never wipes local encrypted rows, never deletes the cloud envelope, keeps focus on the input for retry.
- **No network during recovery unlock:** Account envelope fetch requires connectivity if not yet cached; shows calm offline notice with **Retry** while keeping local-only writings usable.
- **Lost both device and recovery secret:** Clearly disclosed *before* setup and on the unlock screen as an irreversible cryptographic consequence (no server backdoor exists to read plaintext).
- **Device-Loss Disclosure guard:** All `/pulse/*` routes respect GoRouter's existing onboarding disclosure guard; unacknowledged users cannot bypass `/onboarding`.
- **Empty catalog fallback:** If remote `pulse_catalog` fetch fails, bundled `assets/pulse/catalog.json` keeps Question Browser populated offline.

## State transitions

| Entity / Surface | From State | Action / Event | To State | Visible Feedback |
| --- | --- | --- | --- | --- |
| Weekly Quota (`week_key`) | `0..2 / 3` | Save new writing (question or free) | `count + 1 / 3` | Quota counter updates immediately (tabular numerals); at `3 / 3`, create CTAs disable with *"Extend an existing writing"* prompt. |
| Weekly Quota (`week_key`) | `3 / 3` | Edit / extend existing writing | `3 / 3` (unchanged) | Editor displays *"Extending — 0 slots used"*; save succeeds without quota error. |
| Weekly Quota (`week_key`) | `1..3 / 3` | Confirm soft-delete (current week) | `count - 1 / 3` | Immediate refill; create CTAs re-enable if previously at `3 / 3`. |
| Weekly Quota (`week_key`) | Any | Device timezone/DST shift | Unchanged | Stored `week_key` stays immutable; active count evaluates strictly against current local calendar Monday. |
| Writing Sync | `local_only` | Cloud sync enabled & queued | `pending` | Row badge changes `Local` → `Pending`. |
| Writing Sync | `pending` | `pulse_push` succeeds | `synced` | Row badge changes `Pending` → `Synced` (`revision` updated). |
| Writing Sync | `pending` | `pulse_push` rejects `weekly_quota_exceeded` | `local_only` (held) | Row shows `Local` + calm note that weekly cloud cap was already filled by another device. |
| Writing Sync | `pending` | Network / transient failure | `error` | Row shows `Needs attention` + non-destructive retry option. |
| Writings Vault | `unlocked` | Sign in on new device (no DEK, envelope exists) | `locked` | **My Writings** hides ciphertext and search; displays **Unlock writings** prompt. |
| Writings Vault | `locked` | Valid recovery code / passphrase | `unlocked` | Decrypts writings, enables client-side search, clears locked banner. |
| Writings Vault | `key_conflict` | Unlock account key | `re-encrypting` → `unlocked` | Resumable progress notice; releases held `pulse_push` queue once complete. |
| Classification | `unclassified` | `classify-pulse-writing` returns `safety_status: "crisis_support"` | `classified_revision` set (no aggregate row) | Calm **Private Crisis Support Sheet** opens privately; no text echoed; never added to heatmap. |
| Classification | `unclassified` | `classify-pulse-writing` returns `safety_status: "ok"` | `classified_revision` set (`topic_ids` cached) | Quietly updates local topic chips if desired; zero intrusive popups. |
