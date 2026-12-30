# Screen — my-writings

> **Route:** `/pulse/writings` (also `/pulse` hub entry point)
> **Behaves offline:** Yes — author-only decrypted list with client-side search when unlocked, and truthful locked state when DEK is absent.

## Purpose
Give the author a private, calm archive of their own encrypted writings grouped by local calendar week (`Mon–Sun`), with accurate sync status per entry (`Local`, `Pending`, `Synced`, `Needs attention`), client-side search over decrypted text (only when unlocked), quick **Extend** / **Delete** access, and a clear **Locked State** on a new device or key-conflict state that never exposes ciphertext noise.

## Hierarchy and primary action
1. **Top App Bar:** Title (`"My writings"`), navigation to **Questions** (`/pulse/questions`) and **Recovery** (`/pulse/recovery` icon/status action).
2. **Weekly Quota Summary Strip (compact):** Reuses `SbPulseQuotaCard` compact variant (`0 / 3` .. `3 / 3 used this week`) with a direct **`Free write`** CTA (disabled with calm explainer at `3 / 3`).
3. **Vault / Key Status Banner (conditional):**
   - **Locked state (new device, envelope exists, no DEK):** Calm `SbInfoBanner` with lock icon: *"Your writings are encrypted. Enter your recovery code or passphrase to unlock them on this device."* + primary CTA **`Unlock writings`** (`/pulse/recovery`).
   - **Key conflict state (claim/sign-in with different account key):** Calm informational banner: *"Another key is attached to this account. Outgoing sync is paused safely until you unlock your account key."* + primary CTA **`Unlock & merge`** (`/pulse/recovery`).
   - **No recovery set yet (optional gentle nudge for cloud users):** Quiet non-alarming prompt linking to `/pulse/recovery` (*"Set up a recovery code so you never lose access on a new device"*).
4. **Search Field (shown ONLY when unlocked):** Client-side search input filtering decrypted local bodies and question prompts. Explicitly hidden/disabled in the **Locked State** so users are never misled about searching ciphertext.
5. **Writings List Grouped by Week:**
   - Section headers per `week_key` (e.g., `"This week · Dec 28 – Jan 3"`, `"Previous week · Dec 21 – Dec 27"`).
   - Each writing card (`18dp` radius, hairline border) displays:
     - **Unlocked:** Optional question label (or `"Free writing"`), 2-line calm text preview, date/time, and single sync status chip (`Local`, `Pending`, `Synced`, or `Needs attention`).
     - **Locked:** Lock icon + `"Encrypted writing"` placeholder + date/week + sync status chip — **never** base64/ciphertext strings.
   - Trailing overflow or card action menu (unlocked) provides **Extend/Edit** and **Delete** (opens **Delete Confirmation Sheet**).
6. **Quiet Privacy Footnote (bottom of list):** Calm note explaining automated crisis support runs only when online classification is active (local-only writings are not scanned on-device).

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scrollable list with sticky or inline week headers, bottom `SafeArea` clearance for persistent `Free write` button.
- **Medium (`600..839dp`):** Centered column (`maxWidth: 680dp`) with comfortable horizontal margins.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp` layout — optional 2-column grid for writing cards or master-detail (list on left, `/pulse/writings/:id` editor preview on right).
- **Mobile & Native (phone/tablet):** Pull-to-refresh triggers `pulse_pull` / catalog refresh when cloud sync is enabled (graceful no-op offline); respects `SafeArea` (safe areas for notch/home indicator), **touch** targets `>= 48x48dp` (`spacing.touchMin`), **virtual keyboard** insets (`viewInsets.bottom`) during client-side search, **orientation** (portrait and landscape reflow without clipping), **scroll** headers & `fabClearance`, **platform navigation** (native back gesture/button and GoRouter push stack behind Device-Loss Disclosure guard), and `2.0x` text scaling without clipping week headers, previews, or sync pills.

## States
- **initial:** Reads local `pulse_writings` (non-deleted), checks whether local DEK is present and matches any `pulse_key_envelopes` state.
- **loading:** Subtle skeleton cards while decrypting local previews; avoids flashing ciphertext.
- **success:**
  - *Unlocked:* Shows grouped weekly sections, search bar, decrypted previews, and per-row sync status chips.
  - *Locked:* Shows truthful locked banner, **`Unlock writings`** primary button, and locked placeholder cards (date + sync status only, zero ciphertext).
- **empty:**
  - *No writings yet:* Calm empty illustration/icon, *"Your reflections stay private here."*, primary CTA **`Browse questions`**, secondary CTA **`Free write`**.
  - *Search has no matches:* *"No writings match '<query>'."* + **`Clear search`** button.
- **error:**
  - Local DB read error: `SbErrorBanner` (`liveRegion: true`) with **`Retry`**.
  - Individual writing sync failure (`sync_state == 'error'`): calm `Needs attention` chip on that row (never red alarm banner across the whole page) with retry action on tap.
  - Server quota rejection (`weekly_quota_exceeded`): row shows `Local` with calm inline caption explaining another device filled that week's 3 slots.
- **disabled:** Search input is hidden/disabled when vault is **locked**; `Free write` CTA disables cleanly when current week quota is `3 / 3`.

## Component mapping
- **Reused project components:**
  - `SbSurfaceCard` for empty-state card and base row framing.
  - `SbInfoBanner` for locked state, key-conflict hold banner, and optional recovery setup nudge.
  - `SbErrorBanner` for DB load failures.
  - `SbSyncStatusRow` (visual recipe: icon + label + semantic palette, never color alone) adapted compactly for per-writing sync badges (`Local`, `Pending`, `Synced`, `Needs attention`).
  - `SbConfirmationSheet` for row-triggered Delete confirmation.
- **Reused project design tokens:** `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.surfaceSubtle`, `colors.borderHairline`, `colors.statusActive`, `colors.statusProtected`, `colors.warning`, `colors.textPrimary`, `colors.textSecondary`, `spacing.xs..fabClearance`, `spacing.touchMin`, `radii.card`, `radii.pill`, `AppTheme.tabularFigures`.
- **Proposed new components (provisional — see `system-delta.md`):**
  - **`SbPulseQuotaCard`** (compact variant) — **Deviation decision:** new shared component rather than duplicating quota math/bar UI inside `SbInfoBanner`. **Rationale:** Shares identical tabular numeral counter and `3 / 3` behavior with `/pulse/questions`.
  - **`SbPulseWritingCard`** — **Deviation decision:** new component rather than overloading habit cards. **Rationale:** Must enforce two distinct safe modes — unlocked preview and locked placeholder (`"Encrypted writing"`, zero ciphertext exposure) — with integrated per-row sync chip and row actions.

## Interaction and accessibility
- **Focus:** Top bar (`Questions`, `Recovery`) → Quota strip → Conditional vault banner (`Unlock writings`) → Search input (when unlocked) → Week headers → Writing cards (and row actions) → `Free write`.
- **Keyboard:** Full traversal; typing in search filters live; clearing search via accessible button returns focus to input.
- **Pointer/touch:** Every card, search clear button, overflow menu, sync retry action, and `Unlock writings` CTA is `>= 48x48dp`.
- **Labels/semantics:** `Semantics(header: true)` on `"My writings"` and week headers; locked card announces `"Encrypted writing from <date>, locked. Unlock with your recovery code or passphrase to read."`; sync badge announces icon meaning (`"Sync status: Pending"` / `"Local only"` / `"Synced"`).
- **Contrast:** Sync chips reuse verified Light/Dark WCAG AA `>= 4.5:1` pairs from `design-system.md`.
- **Reduced motion:** Search filtering, pull-to-refresh, and state transitions respect `MediaQuery.disableAnimationsOf(context)`.

## Acceptance checks
- [ ] Groups non-deleted writings by local `week_key` (`Mon–Sun`).
- [ ] Sync status badge clearly differentiates `Local`, `Pending`, `Synced`, and `Needs attention` using icon + text + color.
- [ ] Locked state on a new device shows **Unlock writings** CTA, hides search, and **never** renders ciphertext strings.
- [ ] Key-conflict state clearly informs user outgoing sync is safely paused until account key unlock.
- [ ] Client-side search filters decrypted writings instantaneously when unlocked and shows a clear empty-search recovery action.
- [ ] Zero overflow or clipped chips at `2.0x` text scale in Light and Dark themes; all targets `>= 48x48dp`.
