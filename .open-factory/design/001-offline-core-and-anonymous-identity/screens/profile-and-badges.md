# Screen — profile-and-badges

## Purpose
- **Actor:** Returning Daily Tracker or Habit Manager auditing their anonymous identity, reviewing milestone badges, restoring archived habits, or checking upcoming cloud sync plans.
- **Job:** View and copy the cryptographic `public_key_fingerprint`, review the device-loss acknowledgment reminder, inspect all 7 milestone badges (unlocked vs locked), restore archived habits, and see a clear non-broken placeholder for Slice 2 Cloud Sync & Claim Account.
- **Entry point:** `/profile` (from `/` top bar Profile button) and `/badges` (from `/` top bar Badges button, with cross-navigation between `/profile` and `/badges`).
- **Observable success outcome:** User copies their fingerprint with immediate toast/snackbar feedback, distinguishes all 7 unlocked vs locked badges with dates/criteria, can unarchive any archived habit back to `/`, and encounters zero broken buttons on the Slice 2 informational card.

## Hierarchy and primary action

### Surface A: Badges (`/badges`)
1. **Top App Bar:** Back button, title (**"Milestone Badges"**), and unlocked summary counter (e.g., *"3 / 7 unlocked"* in tabular figures).
2. **Progress Summary Banner:** Compact progress bar showing overall milestone completion (`unlockedCount / 7`) with encouraging copy (*"Badges stay unlocked forever, even if a streak resets."* — reinforcing the monotonic badge invariant).
3. **7-Badge Catalog Grid/List:** Displays all 7 static catalog badges (`first_checkin`, `streak_3`, `streak_7`, `streak_14`, `streak_30`, `streak_100`, `shield_saver`), ordered unlocked-first or fixed progression order with unambiguous visual/textual status:
   - **Unlocked Badge Card:** Accent-tinted badge emblem, bold badge title (e.g., **"One Week Strong"**), **"Unlocked"** pill with checkmark, and formatted unlock date (e.g., *"Unlocked Dec 26, 2026"*).
   - **Locked Badge Card:** Muted monochrome emblem with lock icon, badge title, **"Locked"** pill, and explicit unlock criterion text:
     1. *First Step*: *"Complete your first check-in"*
     2. *Momentum*: *"Reach a 3-day or 3-week streak"*
     3. *One Week Strong*: *"Reach a 7-day or 7-week streak"*
     4. *Fortnight Flame*: *"Reach a 14-day or 14-week streak"*
     5. *Monthly Master*: *"Reach a 30-day or 30-week streak"*
     6. *Centurion*: *"Reach a 100-day or 100-week streak"*
     7. *Shield Saver*: *"Have a streak shield protect a missed day or week"*
4. **Primary action:** Informational/review surface; if `unlockedCount == 0`, include a secondary **"Back to Today"** CTA to record the first check-in.

### Surface B: Anonymous Profile & Settings (`/profile`)
1. **Top App Bar:** Back button, title (**"Profile & Privacy"**), and quick link to **Badges** (`/badges`).
2. **Anonymous Identity Card (Primary Card):**
   - Displays `display_handle` (prominent headline, e.g., `Swift-Falcon-4A9F`), `anonymous_id` (subtle monospace, e.g., `anon_9f86d081884c7d65`), and `public_key_fingerprint` in clear monospace groups (`XXXX-XXXX-XXXX-XXXX`).
   - **Primary action:** **"Copy Fingerprint"** button (`>= 48dp` height) that copies `public_key_fingerprint` to the OS clipboard and triggers a confirmation snackbar (*"Fingerprint copied"*).
3. **Device-Loss Reminder Card:**
   - Persistent informational/warning surface summarizing local-only key storage and displaying the recorded `disclosure_acknowledged_at` date (e.g., *"Device-loss notice acknowledged on Dec 26, 2026"*).
4. **Slice 2 Placeholder Card (Non-Broken Informational Card):**
   - Title: **"Cloud Sync & Claim Account — Coming in Slice 2"** with a clear **"Coming soon"** pill badge.
   - Body: Explains that optional cloud backup, multi-device sync, and cryptographic account claiming will arrive in Slice 2 using this device's existing keypair.
   - **Invariant:** Strictly informational — no dead buttons, no disabled-looking broken links, and no error popups on tap.
5. **Archived Habits Section:**
   - Shows count of archived habits (`watchArchivedHabits()`).
   - Lists archived habits (or opens an inline expandable list/sheet) where each row displays icon, color accent, title, archived date, and a **"Restore"** button (`unarchiveHabit`) that returns the habit to `/` with a confirmation snackbar (*"Restored '<Title>' to Today"*).
6. **Appearance Preference (Optional Light/Dark/System Selector):**
   - Clean 3-way `SegmentedButton` (`System` / `Light` / `Dark`) if theme switcher is exposed in Slice 1, defaulting to `System` so Light and Dark themes are both easily verifiable.

## Responsive and platform behavior
- **Compact (Mobile Phone, `< 600dp`):**
  - `/badges`: Single-column list or 2-column compact card grid (use single-column list cards on `< 400dp` or high text scale so badge titles and unlock criteria never clip).
  - `/profile`: Single-column vertical scroll (`16dp` horizontal padding, `16dp` card spacing). Monospace fingerprint wraps cleanly or scales cleanly without overflowing horizontally.
- **Medium (Tablet, `600dp..839dp`):**
  - `/badges`: 2-column card grid (`maxWidth: 720dp` centered).
  - `/profile`: Centered single-column (`maxWidth: 640dp`).
- **Wide (Large Tablet Landscape, `>= 840dp`):**
  - `/badges`: 3-column card grid (`maxWidth: 960dp` centered).
  - `/profile`: Two-column layout (`maxWidth: 960dp`): left column Identity + Device-Loss Reminder + Slice 2 card; right column Archived Habits + Appearance.
- **Touch targets and gestures:** **"Copy Fingerprint"**, **"Restore"**, Badges navigation link, and Appearance segments all meet `>= 48x48dp` touch targets; the Slice 2 informational card intentionally has no tap target or ripple; no swipe-only gestures.
- **Safe areas:** Respect top status bar and bottom gesture bar on iOS and Android.
- **Virtual keyboard:** N/A — no text inputs on `/badges` or `/profile`.
- **Orientation:** Preserves scroll position across portrait/landscape rotation.
- **Scroll behavior:** Single vertical scroll container per route.
- **Platform navigation:** Both `/profile` and `/badges` are push routes from `/` (and cross-linked cleanly) with native back support.
- **Offline & permissions:** 100% local SQLite reads + OS clipboard write (no runtime permissions required on iOS/Android).

## States
- **initial:** Displays top bar and skeleton cards while `identityProfile`, `badgeUnlocks`, and `archivedHabits` streams emit.
- **loading:** Brief skeleton placeholders on initial stream attach; tapping **"Restore"** on an archived habit disables only that row's button until the transaction completes.
- **success:**
  - `/badges`: Renders all 7 badges accurately with unlocked dates and locked criteria.
  - `/profile`: Renders identity card, copies fingerprint with `"Fingerprint copied"` snackbar, displays device-loss acknowledgment date, renders non-broken Slice 2 card, and lists archived habits with working **"Restore"** action.
- **empty:**
  - `/badges`: All 7 catalog badges always render (0 unlocked is shown as *"0 / 7 unlocked"* with all 7 in locked state and clear criteria — never an empty blank screen).
  - `/profile` Archived Habits section: When `archivedHabits.isEmpty`, displays a calm muted row (*"No archived habits — archived habits appear here so you can restore them anytime."*).
- **error:** If local DB stream fails for identity, badges, or archived habits, renders an inline recoverable error card with a **"Retry"** button. If OS clipboard write fails unexpectedly, shows a snackbar (*"Couldn't copy fingerprint"*).
- **disabled:** The Slice 2 *"Cloud Sync & Claim Account — Coming in Slice 2"* card is intentionally non-interactive (informational card with `"Coming soon"` badge, not a broken clickable button).

## Component mapping
- **Existing project components and tokens reused:** Greenfield repository (`.open-factory/domains/design-system.md` not yet created); reuses standard Flutter Material 3 components (`Scaffold`, `AppBar`, `FilledButton.tonalIcon`, `OutlinedButton`, `SegmentedButton`, `LinearProgressIndicator`, `SnackBar`) and proposed shared Slice 1 primitives (`SbSurfaceCard`, `SbWarningBanner`).
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbIdentityCard` — *Deviation rationale:* Formats `display_handle`, `anonymous_id`, and grouped monospace `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`) alongside a one-tap `"Copy Fingerprint"` button without clipping at 200% text scale.
  - `SbUpcomingFeatureCard` — *Deviation rationale:* Explicitly styles the Slice 2 `"Cloud Sync & Claim Account — Coming in Slice 2"` placeholder as non-interactive (muted border + `"Coming soon"` pill, no ripple) so users never mistake it for a broken button.
  - `SbBadgeCard` & `SbArchivedHabitRow` — *Deviation rationale:* Standardizes unlocked vs locked badge status (checkmark + date vs lock icon + unlock criterion) and one-tap archived habit restoration.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - Semantic tokens (`surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `brandPrimaryContainer`, `statusAtRiskContainer`), `codeMono` monospace typography (`14sp`), tabular figures for `3 / 7 unlocked`, and `spacing.lg` / `radii.card`/`pill` — *Rationale:* Ensures cryptographic fingerprints remain legible and unlocked vs locked badges meet WCAG AA contrast across Light & Dark themes; see `system-delta.md` (provisional until promoted into `.open-factory/domains/design-system.md`).

## Interaction and accessibility
- **Focus:**
  - `/badges`: Back -> Summary banner -> 7 Badge cards in logical progression order.
  - `/profile`: Back -> Badges link -> Identity Card -> **"Copy Fingerprint"** -> Device-Loss Reminder -> Slice 2 Info Card -> Archived Habits rows (each **"Restore"** button) -> Appearance selector.
- **Keyboard:** Full `Tab`/`Shift+Tab` traversal; `Enter`/`Space` activates **"Copy Fingerprint"**, **"Restore"**, and navigation actions.
- **Pointer/touch:** **"Copy Fingerprint"** and **"Restore"** buttons meet `>= 48dp` height; Slice 2 card has no misleading ripple or interactive cursor/hit feedback.
- **Labels/semantics:**
  - Fingerprint uses grouped monospace text and accessible label: `"Public key fingerprint: <characters>"`; **"Copy Fingerprint"** announces `"Copy public key fingerprint to clipboard"`.
  - Each badge card merges into a clear semantic summary: `"One Week Strong, unlocked on December 26, 2026"` or `"Centurion, locked. Unlock by reaching a 100-day or 100-week streak."`
  - Slice 2 card announces `"Cloud Sync and Claim Account, coming in Slice 2"` without button role.
  - Snackbar `"Fingerprint copied"` and `"Restored <Title> to Today"` trigger accessibility announcements.
- **Contrast:** Monospace fingerprint text, locked badge criteria (`onSurfaceVariant`), and `"Coming soon"` pill meet `>= 4.5:1` contrast in both Light and Dark themes. Unlocked vs locked badges are differentiated by icon (checkmark vs lock), explicit status pill text, AND color.
- **Reduced motion:** Badge cards and archived-habit list removals update cleanly without elaborate animations when `MediaQuery.disableAnimations` is true.

## Acceptance checks
- [ ] `/profile` displays `display_handle`, `anonymous_id`, and `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`); tapping **"Copy Fingerprint"** copies exact fingerprint and displays a confirmation toast/snackbar.
- [ ] `/profile` displays the Device-Loss Reminder Card with the recorded `disclosure_acknowledged_at` timestamp.
- [ ] `/profile` displays the *"Cloud Sync & Claim Account — Coming in Slice 2"* card clearly labeled as upcoming with zero dead buttons or error popups.
- [ ] `/badges` renders all 7 catalog badges, clearly distinguishing unlocked badges (with unlock date) from locked badges (with unlock criterion text).
- [ ] Archived habits appear in `/profile` and tapping **"Restore"** unarchives them back onto `/` immediately.
- [ ] At 200% text scaling, monospace fingerprint and all 7 badge criteria wrap cleanly without clipping or horizontal overflow.
