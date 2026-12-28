# Design Handoff — 002-slice-2-cloud-sync-auth-claim-account

> **Status:** `approved` (Penpot boards updated on `Refined - Slate Kinetic (Slice 2)` and user authorized moving forward to S2-11)
> **Tier chosen:** `Design tier: handoff` — required by Spec `002-slice-2-cloud-sync-auth-claim-account` (GitHub Issue #8) because Slice 2 introduces new multi-screen cloud sync, email OTP Claim Account, new-device recovery, device management, destructive confirmation dialogs, visibility tier controls, and proposed reusable UI primitives.

## Scope
This two-layer UX/UI design handoff covers **Slice 2: Cloud Sync, Auth & Claim Account** (`002-slice-2-cloud-sync-auth-claim-account`, Issue #8):

- **Universal UX (Layer 1):** [flows.md](flows.md) — actors, 8 journeys in user order (local-only build, enable anonymous sync, claim account OTP, new-device sign-in, manage devices, visibility tier toggle, destructive scope matrix, onboarding/profile disclosure variants), recovery paths, and state transitions.
- **Layer 2 System Delta:** [system-delta.md](system-delta.md) — proposed reuse-or-deviation deltas against existing Slate Kinetic tokens and `lib/core/theme/` components, proposed new reusable components (`SbSyncStatusRow`, `SbConfirmationSheet`, `SbOtpCodeField`, `SbDeviceRow`), exact GoRouter routes, and stale Slice 1 copy removals.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/profile-cloud-card.md](screens/profile-cloud-card.md) — `/profile` Cloud Sync & Account card (replaces Slice 1 `SbUpcomingFeatureCard`), visibility tier selector, and state-aware storage reminder card.
  2. [screens/account-claim.md](screens/account-claim.md) — `/account/claim` (Entry/explanation, email OTP + paste + resend cooldown, atomic merge progress dialog, success merged counts, all failure/recovery states).
  3. [screens/account-sign-in.md](screens/account-sign-in.md) — `/account/sign-in` (New-device recovery, handle preservation rule, union merge explanation, email OTP, secondary device bind, restored summary).
  4. [screens/account-devices.md](screens/account-devices.md) — `/account/devices` (Bound devices list, primary vs secondary, current device badge, revoke confirmation, offline disabled state).
  5. [screens/account-hub-and-confirmations.md](screens/account-hub-and-confirmations.md) — `/account` hub, Enable Anonymous Sync confirmation sheet, Turn Off Cloud Sync, Sign Out on This Device, Delete Cloud Copy (anonymous vs claimed), and Delete Account & Cloud Data dialogs with exact scope copy.
  6. [screens/onboarding-disclosure.md](screens/onboarding-disclosure.md) — `/onboarding` disclosure copy variants (`CloudMode.available` vs `CloudMode.unavailable`) and state-aware storage reminder alignment.
- **Out of scope / Non-goals:** No workout photo proof uploads, media galleries, or Supabase Storage UI (explicitly deferred out of Slice 2 per ADR 007). No group challenges, leaderboards, squad chat, Realtime subscriptions, or password/recovery-phrase auth.

## Approved Design System & Token Source
- **Living design system profile:** `.open-factory/domains/design-system.md` (status: `active`, **not modified** in this handoff — promote confirmed deltas only after user approval / `S2-11` implementation).
- **Canonical token handoff:** `.open-factory/design/slate-kinetic-tokens.json` (**Slate Kinetic v1.0.0**, Light & Dark).
- **Implemented runtime theme:** `lib/core/theme/streak_buddy_tokens.dart`, `lib/core/theme/app_theme.dart`, `lib/core/theme/widgets/sb_primitives.dart`.

## Penpot Source References & Visual Export Status
- **Existing Approved Penpot File (Slice 0 & Slice 1):**
  - File ID: `6dc54a08-32ae-8112-8009-288afd111cfa`
  - Page `Refined - Slate Kinetic`: `9297c3a8-3dfe-8025-8009-290b27f24c65` (token sets `SlateKinetic-Dark`, `SlateKinetic-Light`)
  - Page `Refined - Slate Kinetic (Slice 1)`: `9297c3a8-3dfe-8025-8009-29b4c138f04a`
    - Board 1 (`Slate Kinetic Slice 1 — Onboarding, Habit Form & Detail`): `9297c3a8-3dfe-8025-8009-29b4f0bbf888`
    - Board 2 (`Slate Kinetic Slice 1 — Badges & Profile`): `9297c3a8-3dfe-8025-8009-29b528cc8d2f`
- **Slice 2 Penpot Extension (`Refined - Slate Kinetic (Slice 2)`):**
  - **Page ID:** `e186197b-8246-8025-8009-2aa0de5728fd`
  - **Visual Export Status:** Exported & visually inspected — **`draft — awaiting user approval`** (no tofu boxes, clipping, or overlap observed; `S2-11` Flutter UI waits for explicit user approval).
  - **Boards & Exported PNGs:**
    1. **Board 1 (`Slate Kinetic Slice 2 — Profile Cloud Card & States (Dark & Light)`):** `e186197b-8246-8025-8009-2aa103753a44` → [prototype/exports/board-1-profile-cloud-card-states.png](prototype/exports/board-1-profile-cloud-card-states.png)
    2. **Board 2 (`Slate Kinetic Slice 2 — Claim Account & Sign-In OTP Flows (Dark & Light)`):** `e186197b-8246-8025-8009-2aa1789c5f82` → [prototype/exports/board-2-claim-and-sign-in-otp-flows.png](prototype/exports/board-2-claim-and-sign-in-otp-flows.png)
    3. **Board 3 (`Slate Kinetic Slice 2 — Devices, Confirmations & Onboarding Disclosure (Dark & Light)`):** `e186197b-8246-8025-8009-2aa1a62e0ce6` → [prototype/exports/board-3-devices-confirmations-onboarding.png](prototype/exports/board-3-devices-confirmations-onboarding.png)

## Platforms
- **Primary:** Native Mobile — Flutter (Dart) targeting **iOS & Android** (`ThemeData(useMaterial3: true)`), phones (Compact `< 600dp`) and tablets (Medium `600–839dp`, Wide `>= 840dp`), portrait and landscape orientations, Light / Dark / System themes.
- **Responsive Breakpoints:**
  - **Compact (`< 600dp`):** Single-column scrollable layout, `16–20dp` horizontal padding, full-width stacked actions and confirmation buttons.
  - **Medium (`600–839dp`):** Centered single-column container (`maxWidth: 520–640dp`) with comfortable horizontal margins.
  - **Wide (`>= 840dp`):** Centered `maxWidth: 960dp` two-column layout on `/profile` and `/account`; centered single-column form container (`maxWidth: 560dp`) on `/account/claim` and `/account/sign-in` so inputs and OTP boxes never stretch awkwardly.
- **Accessibility Baseline:**
  - **Minimum touch target:** `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`) on every button, icon button, checkbox, segmented control, OTP resend action, and device row action.
  - **Contrast:** WCAG 2.1 AA minimum — `>= 4.5:1` for normal text, `>= 3:1` for large text, UI borders, and focus rings in both Light and Dark themes.
  - **Never color alone:** Every sync status (`Local only`, `Syncing`, `Synced`, `Pending upload`, `Offline`, `Needs attention`), visibility tier, device role, and warning pairs icon + explicit text label + semantic color.
  - **Text scaling:** Unclipped, zero-overflow layouts up to `2.0x` (`TextScaler.linear(2.0)`). Avoid fixed-height cards or rigid horizontal `Row`s around long labels; use `Wrap` / stacked fallbacks.
  - **Reduced motion:** Respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`, collapsing transitions/spinners/shimmers to instant swaps where appropriate.
  - **Semantics & Live Regions:** `Semantics(header: true)` on section/screen headings; `liveRegion: true` on sync status changes, dead-letter banners, OTP resend countdown announcements, blocking merge progress step labels, and inline error banners.
  - **Privacy invariant:** Email addresses are displayed **only** transiently inside `/account/claim` and `/account/sign-in` during active authentication; never displayed on `/profile`, `/account`, `/account/devices`, or stored in SQLite/logs/outbox.

## Tool fallbacks
- **Penpot MCP session:** Connected to `streak-app-designs` (`6dc54a08-32ae-8112-8009-288afd111cfa`). All 3 Slice 2 boards were built on page `Refined - Slate Kinetic (Slice 2)` (`e186197b-8246-8025-8009-2aa0de5728fd`), exported as board-scoped PNGs, and visually inspected.
- **Browser / mobile emulator verification:** Not run in this read-only design session. Runtime WCAG AA contrast, `2.0x` text scale reflow, keyboard insets, and VoiceOver/TalkBack semantics must be verified via Flutter widget/accessibility tests and black-box QA during `S2-11` / `S2-12`.

## Living profile updates
- `.open-factory/domains/design-system.md` is intentionally **left untouched** in this task. Once the user approves this handoff (and Penpot boards are inspected) and `S2-11` delivers the new components and routes, promote the confirmed deltas listed in [system-delta.md](system-delta.md) into `.open-factory/domains/design-system.md`.
