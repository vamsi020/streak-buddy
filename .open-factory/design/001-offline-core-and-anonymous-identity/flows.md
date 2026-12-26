# Flows — 001-offline-core-and-anonymous-identity

## Actors

1. **First-Time Anonymous User**
   - **Context:** Newly installed Streak Buddy on iOS or Android, potentially offline or unwilling to create an account or share email/phone.
   - **Job-to-be-done:** Start tracking daily or weekly habits immediately with zero personal information while clearly understanding the local-only data permanence trade-off.
   - **Observable success:** Sees deterministic anonymous handle, explicitly acknowledges device-loss disclosure, enters the Today Dashboard, creates a first habit, and records a first check-in.
   - **Constraints:** One-handed mobile ergonomics, strict privacy skepticism, potential low-battery/offline state, accessibility settings (Dynamic Type / TalkBack / VoiceOver).

2. **Returning Daily Tracker**
   - **Context:** Opens the app 1–3 times daily on phone (or tablet) for 10–30 seconds to log completed habits, review streak/shield status, or jot a brief reflection note.
   - **Job-to-be-done:** Complete today's check-ins in one tap per habit, understand which streaks are active, at risk, or shield-protected, and undo accidental taps without penalty.
   - **Observable success:** Today's check-in toggles immediately (< 16 ms UI update), streak and weekly `X/Y` counters recalculate deterministically, optional notes save cleanly, and newly earned badges appear without interrupting flow.
   - **Constraints:** Time pressure (in-motion/post-workout taps), accidental double-taps, midnight rollovers, timezone travel, and long habit titles or notes.

3. **Habit Manager & Self-Auditor**
   - **Context:** Periodically reviews habit history, adjusts weekly targets/rest days, archives seasonal habits, deletes unwanted habits, verifies cryptographic fingerprint, or checks milestone badge progress.
   - **Job-to-be-done:** Inspect chronological check-ins and shield-protected dates, safely edit or archive habits without losing history, or inspect anonymous identity details for future Slice 2 Claim Account readiness.
   - **Observable success:** History clearly differentiates check-ins from shield-used dates; edits preserve past check-ins; archive removes a habit from Today while keeping it restorable from Profile; fingerprint copies to clipboard with confirmation.
   - **Constraints:** Preventing accidental irreversible deletion, preserving unsaved form input during interruptions, and avoiding dead-end UI for upcoming Slice 2 features.

## Journeys

### Primary Journeys (in user order)

#### Journey 1: First-Launch Anonymous Onboarding & Device-Loss Disclosure Gate
1. **Entry:** User launches the app for the first time (`identity_profile.disclosure_acknowledged_at == NULL`). GoRouter redirects any route to `/onboarding`.
2. **System Initialization:** App invokes `IdentityService.ensureIdentity()` to generate (or reconcile) an Ed25519 keypair in OS secure storage and persist the public `identity_profile` row in local SQLite.
3. **Orientation & Handle Preview:** Screen presents the offline-first, zero-PII value proposition and displays the generated deterministic `display_handle` (e.g., `Swift-Falcon-4A9F`).
4. **Disclosure Review:** User reads the prominent plain-language **No-Recovery Warning** explaining that keys and streak history live exclusively on this device in Slice 1 and cannot be recovered if the app is uninstalled, app storage is cleared, or the device is lost.
5. **Explicit Acknowledgment:** User toggles the mandatory acknowledgment checkbox (*"I understand my anonymous data is stored only on this device and cannot be recovered if lost"*).
6. **Primary Action:** The *"Start Tracking Offline"* CTA transitions from disabled to enabled. User taps it.
7. **Completion:** App persists `disclosure_acknowledged_at = nowUtc()` in `identity_profile` and navigates to `/` (Today Dashboard), replacing the onboarding route in the back stack so pressing Back never returns to `/onboarding`.

#### Journey 2: Create First Habit (Daily or Weekly)
1. **Entry:** From `/` (either the empty-state *"Create your first habit"* CTA or the header/FAB *"New Habit"* action), user navigates to `/habits/new`.
2. **Configuration:**
   - User enters a **Title** (required, 1–60 chars, live counter `0/60`).
   - User optionally enters a **Description** (0–200 chars, live counter `0/200`).
   - User picks an **Icon** (from 12 allowlisted `icon_key`s) and **Accent Color** (from 6 allowlisted `color_key`s).
   - User selects **Frequency**: `Daily` (7 days/week, 0 rest days) or `Weekly` (reveals `Target days per week` selector `1..6` with live helper text, e.g., *"4 days/week — 3 rest days built in"*).
3. **Primary Action:** User taps *"Create Habit"*.
4. **Validation & Persistence:** App validates inputs (trimming whitespace, normalizing empty description to `NULL`), writes the `habits` row and `sync_outbox` entry in a single SQLite transaction, and navigates back to `/`.
5. **Completion:** New habit appears immediately in the Today Dashboard list with `currentStreak = 0`, `shieldsRemaining = 1`, and ready for today's check-in.

#### Journey 3: One-Tap Daily Check-In, Optional Note & Same-Day Undo
1. **Entry:** User opens `/` (Today Dashboard) and sees today's local date and active habit cards with current streak, status indicator, shields, and weekly progress (`X / Y days this week` for weekly habits).
2. **Primary Action (Check-In):** User taps the habit card's dedicated check-in control.
3. **Immediate Feedback:**
   - App executes idempotent `checkInToday(habitId)` inside a Drift transaction (writing `check_ins`, `sync_outbox`, any newly applied `shield_usages`, and any newly unlocked `badge_unlocks`).
   - Card updates within 1 frame: check-in control switches to completed visual state, streak count and `weeklyProgressCount` increment, and `streakStatus` updates to `active`.
   - A transient snackbar appears with confirmation (e.g., *"Checked in: Morning Run"*) plus two lightweight actions: **"Add note"** and **"Undo"** (and if a milestone badge unlocked, a non-blocking banner/snackbar announces the badge title with a link to `/badges`).
4. **Optional Note Path:** Tapping **"Add note"** opens a focused bottom sheet (or inline editor on `/habits/:id`) with a 280-character counter (`0/280`). Saving calls `updateTodayNote(habitId, note)` and confirms with a brief status update.
5. **Undo Path:** Tapping **"Undo"** (on the snackbar) or tapping the completed check-in control again calls `undoCheckInToday(habitId)` (soft-deleting today's `check_ins` row), reverts the card's completed state and streak snapshot immediately, and never revokes any already-unlocked milestone badges (monotonic badge invariant).

### Secondary Journeys

#### Journey 4: Inspect Habit Detail, History & Shield Protection
1. **Entry:** User taps a habit card body on `/` to navigate to `/habits/:id`.
2. **Summary Review:** User views the habit's summary header: current streak, longest streak, shields remaining (`X / 3`), total check-ins, and weekly progress bar (for `weekly` habits).
3. **Today's Check-In & Note:** User can toggle today's check-in directly from the Today card and add or edit today's note (0–280 chars) without leaving the screen.
4. **History Inspection:** User scrolls the chronological history list showing past active check-ins (date + full wrapped note) interleaved with shield-protected dates clearly badged as **"Shield used"** (distinguishing `missed_day` vs `missed_week`).
5. **Edit Entry:** User taps the Edit action in the top app bar to navigate to `/habits/:id/edit`.

#### Journey 5: Edit, Archive, Unarchive, or Soft-Delete a Habit
1. **Entry:** From `/habits/:id`, user taps **Edit** (`/habits/:id/edit`).
2. **Edit Metadata:** User updates title, description, icon, color, or frequency/weekly target and taps **"Save Changes"**. Past check-ins remain intact; `StreakEngine` re-evaluates immediately on return.
3. **Archive Path:** User taps **"Archive Habit"**. Habit is marked `archived_at = nowUtc()`, removed from `/`, and user returns to `/` with a snackbar (*"Habit archived"* + *"Undo"* action). History is preserved.
4. **Unarchive Path:** From `/profile`, user opens **Archived Habits**, locates the archived habit, and taps **"Restore"** (`unarchiveHabit`), returning it to `/`.
5. **Delete Path:** User taps **"Delete Habit"**. App presents an explicit destructive confirmation dialog stating that the habit will be removed from active and archived views (soft-deleted locally). Only after tapping **"Delete"** does the app call `softDeleteHabit`, write the tombstone + outbox entry, and return to `/`.

#### Journey 6: Review Anonymous Identity, Badges & Slice 2 Roadmap
1. **Entry:** From `/` header or navigation destination, user navigates to `/badges` or `/profile`.
2. **Badges Review (`/badges`):** User views all 7 catalog badges grouped or ordered clearly, distinguishing **Unlocked** badges (accented icon + unlock date) from **Locked** badges (muted icon + explicit unlock criterion text, e.g., *"Reach a 7-day or 7-week streak"*).
3. **Identity & Fingerprint (`/profile`):** User views their **Anonymous Identity Card** (`display_handle`, `anonymous_id`, and `public_key_fingerprint` formatted `XXXX-XXXX-XXXX-XXXX`). Tapping **"Copy Fingerprint"** copies the fingerprint to the OS clipboard and shows a confirmation snackbar (*"Fingerprint copied"*).
4. **Disclosure Reminder & Slice 2 Placeholder (`/profile`):** User sees the persistent **Device-Loss Reminder Card** displaying their `disclosure_acknowledged_at` date, plus the informational **"Cloud Sync & Claim Account — Coming in Slice 2"** card (non-interactive / informational badge, zero dead buttons or error popups).

## Recovery paths

- **Onboarding Secure-Storage Failure:** If `flutter_secure_storage` throws `IdentityStorageException` during key generation/read on `/onboarding`, display an inline high-contrast error banner explaining that secure key storage could not be accessed on this device, keep the disclosure gate locked (never bypass `/onboarding` without a valid keypair), and provide a primary **"Retry"** button that re-invokes `ensureIdentity()`.
- **Accidental Check-In Tap / Double-Tap:** `checkInToday` is idempotent on `(habit_id, todayLocalDate)`, so rapid double-taps never create duplicate rows or inflate streaks. A single tap on **"Undo"** in the snackbar (or tapping the completed toggle again) cleanly soft-deletes today's row; re-checking-in today resurrects the same row cleanly.
- **Form Cancellation with Unsaved Edits:** On `/habits/new` and `/habits/:id/edit`, if the user has unsaved changes and taps Back/Close, prompt a lightweight confirmation dialog (*"Discard changes?"* with **"Keep editing"** / **"Discard"**) so typed titles/descriptions are not lost accidentally.
- **Validation Errors on Habit Form & Note Editor:** Inline field-level error messages surface on blur and submit for `title_empty`, `title_too_long` (> 60), `description_too_long` (> 200), `note_too_long` (> 280), or `invalid_target_days`. Zero database writes occur until validation succeeds; focus moves to the first invalid field.
- **Database Stream / Query Failure:** If a local Drift stream or mutation fails unexpectedly on `/`, `/habits/:id`, `/badges`, or `/profile`, show a non-technical recoverable error view with a **"Retry"** button that invalidates and re-subscribes the Riverpod provider without losing navigation state.
- **Offline / Airplane Mode Operation:** Slice 1 is 100% local and requires zero network permissions or calls. Offline is the nominal state; no "offline warning" banners are shown, and all CRUD, check-ins, shield evaluations, and badge unlocks work identically in Airplane Mode.
- **Empty / First-Run States:**
  - Today Dashboard with 0 active habits shows an encouraging empty state with a single primary **"Create your first habit"** CTA (plus a secondary link to **Archived habits** if `archivedHabits.isNotEmpty`).
  - Habit Detail with 0 check-ins shows *"No check-ins yet — tap Check in above to start your streak."*
  - Archived Habits sheet/list with 0 archived habits shows *"No archived habits."*
- **Overflow, Truncation & Timezone Edge Cases:**
  - Habit titles (up to 60 chars) wrap up to 2 lines with ellipsis on dashboard cards without shifting the trailing check-in button off-screen; full title is visible on `/habits/:id`.
  - Habit descriptions (up to 200 chars) and check-in notes (up to 280 chars) wrap cleanly inside multi-line containers without clipping or horizontal overflow, even at 200% font scale.
  - Future-dated check-ins (from westward timezone travel) are ignored safely by `StreakEngine` without crashing or displaying negative streak counts.
  - Attempting a check-in on an archived or deleted habit (e.g., via stale UI state) catches `HabitStateException('habit_not_active')`, shows a gentle snackbar (*"Restore this habit to check in"*), and refreshes the view.

## State transitions

| Trigger / Action | Guard / Precondition | Resulting State & Visible Feedback |
| --- | --- | --- |
| App launch / any route navigation | `disclosure_acknowledged_at == NULL` | GoRouter redirects to `/onboarding`; main shell inaccessible. |
| Toggle disclosure checkbox on `/onboarding` | Valid `AnonymousIdentity` loaded | `"Start Tracking Offline"` CTA transitions `disabled` -> `enabled` (or reverse if unchecked). |
| Tap `"Start Tracking Offline"` | Checkbox checked & identity loaded | Persists `disclosure_acknowledged_at`, navigates to `/` (replaces stack). |
| Tap habit check-in control (unchecked) | Habit is active (`archived_at == NULL`, `deleted_at == NULL`) | Calls `checkInToday`; control animates to checked; `currentStreak` & `weeklyProgressCount` update; `streakStatus` -> `active`; snackbar offers `"Add note"` & `"Undo"`. |
| Tap habit check-in control (checked) or snackbar `"Undo"` | Checked in on `todayLocalDate` | Calls `undoCheckInToday`; control reverts to unchecked; `StreakEngine` recalculates `currentStreak` and `streakStatus` (`atRisk` / `protected` / `broken`); unlocked badges remain unlocked. |
| Midnight rollover (missed past day/week) | `runningStreak > 0 && shieldsRemaining > 0` | `StreakEngine` consumes 1 shield (`shieldsRemaining -= 1`), persists `shield_usages`, preserves `runningStreak`, sets `streakStatus = protected`, and unlocks `shield_saver` badge if not yet unlocked. |
| Midnight rollover (missed past day/week) | `runningStreak > 0 && shieldsRemaining == 0` | `StreakEngine` resets `currentStreak = 0`, sets `streakStatus = broken`; longest streak and past history remain preserved. |
| 7 consecutive daily check-ins OR 2 consecutive weekly targets met | `shieldsRemaining < 3` | `StreakEngine` increments `shieldsRemaining += 1` (capped at `3`); shield badge count updates on card and detail header. |
| Save note on today's check-in | `note.trim().length <= 280` | Calls `updateTodayNote`; empty/whitespace normalizes to `NULL`; detail view and history row update immediately. |
| Confirm `"Delete Habit"` dialog | Explicit dialog confirmation | Soft-deletes habit (`deleted_at = nowUtc()`), writes `sync_outbox`, navigates to `/`, shows `"Habit deleted"` snackbar. |
| Tap `"Copy Fingerprint"` on `/profile` | Identity loaded | Copies `XXXX-XXXX-XXXX-XXXX` to clipboard; displays `"Fingerprint copied"` snackbar. |
