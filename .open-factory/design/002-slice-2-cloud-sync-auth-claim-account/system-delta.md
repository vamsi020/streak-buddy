# System Delta — 002-slice-2-cloud-sync-auth-claim-account

> **Posture:** Curated Layer 2 proposal grounded in the active **Slate Kinetic** design system (`.open-factory/domains/design-system.md`, `.open-factory/design/slate-kinetic-tokens.json`, and `lib/core/theme/`). Every new component and convention below is a **proposed reuse-or-deviation delta with rationale** — not a locked visual decision — to be promoted into `.open-factory/domains/design-system.md` only after user approval and `S2-11` implementation.

## Profile alignment
- **Living profile:** `.open-factory/domains/design-system.md` (`status: active`, paths: `lib/core/theme/`, `lib/features/`).
- **Framework:** Flutter (Dart), Material 3 (`ThemeData(useMaterial3: true)`), `package:material_ui/material_ui.dart`, Riverpod (`flutter_riverpod`), GoRouter (`go_router`).
- **Visual Direction:** Retain **Slate Kinetic** (Light & Dark) without redesign. Flat cards (`elevation: 0`), `1dp` hairline borders (`borderHairline`), `4dp` spacing grid, tabular figures (`AppTheme.tabularFigures`) on counts/timers/codes, monospace (`AppTheme.codeMono`) on cryptographic IDs/fingerprints/OTP slots.
- **Zero raw literals:** No raw hex color literals or arbitrary spacing literals in `lib/features/*/presentation/`. All colors, spacing, radii, and motion durations read exclusively from `context.sbColors`, `context.sbSpacing`, `context.sbRadii`, `context.sbDuration(...)`, and `Theme.of(context)`.

## Routes (GoRouter additions)

All new routes are guarded by the existing Slice 1 disclosure redirect (`identity_profile.disclosure_acknowledged_at != NULL`). Cloud authentication state **never** bypasses `/onboarding` and **never** redirects a user away from `/` or `/onboarding`.

| Route | Screen Contract | Guard / Behavior when `CloudMode.unavailable` |
| --- | --- | --- |
| `/profile` (updated) | `screens/profile-cloud-card.md` | Replaces `SbUpcomingFeatureCard` with static non-interactive unconfigured card. |
| `/onboarding` (updated) | `screens/onboarding-disclosure.md` | Retains exact Slice 1 local-only warning copy when `CloudMode.unavailable`. |
| `/account` (new) | `screens/account-hub-and-confirmations.md` | Renders static non-interactive unconfigured card + `"Back to Profile"` CTA. |
| `/account/claim` (new) | `screens/account-claim.md` | Renders static unconfigured state + `"Back to Profile"` CTA (zero network calls). |
| `/account/sign-in` (new) | `screens/account-sign-in.md` | Renders static unconfigured state + `"Back to Profile"` CTA (zero network calls). |
| `/account/devices` (new) | `screens/account-devices.md` | Renders static unconfigured state + `"Back to Profile"` CTA (zero network calls). |

**Navigation note:** `SbBottomNav` remains the 3-tab floating pill (`Today`, `Badges`, `Profile`). No 4th tab is added in Slice 2; `/account` and its sub-routes are push routes reached from `/profile` (keeping bottom navigation airy and free of dead/hidden tabs).

## Tokens

All existing tokens from `.open-factory/design/slate-kinetic-tokens.json` and `lib/core/theme/streak_buddy_tokens.dart` are reused verbatim. No new brand or accent hex colors are introduced.

| Token / Semantic Role | Existing Source Token | Usage in Slice 2 | Contrast / Rationale |
| --- | --- | --- | --- |
| Card surface | `colors.surfaceCard` (`18dp` radius via `radii.card`) | Cloud card, Account hub cards, Claim/Sign-In step cards, Device rows | Matches Slice 1 flat hairline card system. |
| Elevated / subtle well | `colors.surfaceSubtle` | `CloudMode.unavailable` card, disabled inputs, revoked device row, OTP slot fill | Visually quiet without implying interactivity. |
| Primary action | `colors.brandPrimary` / `colors.brandOnPrimary` | *"Enable Anonymous Sync"*, *"Claim Account"*, *"Send code"*, *"Verify & Claim"*, *"Continue"* | Existing Ember accent (`>= 4.5:1` contrast). |
| Sync `Local only` | `colors.textSecondary` on `colors.surfaceSubtle` (`cloud_off_outlined`) | Default local-only badge & status row | Neutral, calm — local-only is a valid nominal state, not an error. |
| Sync `Syncing` | `colors.statusProtected.foreground` on `colors.statusProtected.container` (small spinner / `sync_rounded`) | Active push/pull cycle | Non-blocking informational motion (`Duration.zero` pulse when reduced motion on). |
| Sync `Synced` | `colors.statusActive.foreground` on `colors.statusActive.container` (`cloud_done_rounded`) | Last completed cycle + relative time | Reuses verified WCAG AA `>= 4.5:1` active palette (Light/Dark). |
| Sync `Pending upload` | `colors.statusProtected.foreground` on `colors.statusProtected.container` (`cloud_upload_outlined`) | Queued changes waiting for cycle/backoff | Calm informational tone (never red). |
| Sync `Offline` | `colors.textSecondary` on `colors.surfaceSubtle` (`cloud_off_rounded`) | No connectivity + pending count | Explicitly **not** `error` red — offline is expected and safe. |
| Sync `Needs attention` | `colors.warning` / `colors.onWarningContainer` on `colors.warningContainer` (`warning_amber_rounded`) | Dead-letter count > 0 + *"Retry"* action | Distinct from fatal errors; reassures local data is safe. |
| Destructive actions | `colors.error` / `colors.errorContainer` / `colors.onErrorContainer` | *"Delete Cloud Copy"*, *"Delete Account & Cloud Data"*, *"Remove Device"*, inline error banners | Reserved strictly for irreversible remote deletions and failures. |
| Account `Claimed` reminder | `colors.statusActive.foreground` on `colors.statusActive.container` (`verified_user_outlined`) | State-aware storage reminder when `claimed` | Replaces amber warning with calm reassurance once recoverable. |
| Typography | `AppTheme.tabularFigures` & `AppTheme.codeMono` | Pending counts, resend countdown (`Resend in 60s`), merged counts, device fingerprints, 6-digit OTP | Prevents layout jitter during countdown ticks and ensures unambiguous character reading. |
| Spacing | `spacing.xs` (4) .. `spacing.xxxl` (32), `spacing.touchMin` (48) | `16dp` (`lg`) card padding, `12dp` (`md`) element gap, `>= 12dp` (`md`) separation between safe and destructive buttons | Zero arbitrary literals; enforces `>= 48x48dp` targets. |
| Radii | `radii.card` (18), `radii.heroCard` (22), `radii.control` (14), `radii.pill` (999), `radii.sheetTop` (24) | Confirmation bottom sheets use `radii.sheetTop` (`24dp`); status pills use `radii.pill`; OTP cells/buttons use `radii.control`. | Consistent with Slice 1 geometry. |

**Proposed minor token gap note (no hex invented):**
- Currently `StreakBuddyColors` provides `warning`, `warningContainer`, `onWarningContainer`, `error`, `errorContainer`, `onErrorContainer`, `statusActive`, `statusAtRisk`, `statusProtected`, and `statusBroken`. Slice 2 reuses these exact semantic slots — **no new hex token is required** in `slate-kinetic-tokens.json`.
- If a calm positive info banner (`SbInfoBanner`) is added for the `claimed` storage reminder (using `statusActive.container` + `statusActive.foreground`), it reuses existing `statusActive` colors directly rather than adding a new color token.

## Components

| Component | Location | Reuse vs. Proposed Delta | Rationale |
| --- | --- | --- | --- |
| `SbSurfaceCard` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Standard flat `18dp` hairline card for Cloud Sync card, Account hub sections, Claim/Sign-In cards, and device list. |
| `SbHeroCard` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Optional emphasis for the `/account/claim` & `/account/sign-in` success summary card (merged counts + primary handle). |
| `SbStatusChip` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse (or generalize)** | Currently typed to `StreakStatus`. Keep `SbStatusChip` unchanged for habits; reuse its visual pill recipe (`radii.pill`, icon `14dp` + `labelMedium` `w600`) in `SbSyncStatusRow` / role pills (`Primary`, `Secondary`, `This device`). |
| `SbWarningBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Used for `local_only` and `anonymous_cloud` Storage Reminder cards, `/onboarding` disclosure banner, and dead-letter reassurance banner (add optional trailing action slot only if needed, or pair with adjacent `OutlinedButton`). |
| `SbErrorBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Used for `cloud_account` read failure, claim/sign-in errors, and `/account/devices` fetch failure (`liveRegion: true` + `>= 48dp` Retry button built in). |
| `SegmentedButton` | Flutter M3 | **Reuse** | Matches `/profile` Appearance switcher verbatim for `Anonymous` / `Public (pseudonym)` visibility tier control. |
| `FilledButton`, `FilledButton.tonalIcon`, `OutlinedButton`, `TextButton`, `AlertDialog`, `SnackBar`, `LinearProgressIndicator` | Flutter M3 | **Reuse** | Standard accessible M3 controls styled by `AppTheme`. |
| **`SbSyncStatusRow`** | `lib/features/account/presentation/widgets/` *(or `lib/core/theme/widgets/`)* | **Proposed new reusable widget** | Displays one of the 6 sync states (`Local only`, `Syncing`, `Synced`, `Pending upload`, `Offline`, `Needs attention`) with icon + label + detail caption + optional trailing action (`Retry`). Shared between `/profile` Cloud card and `/account` hub. Enforces `Semantics(liveRegion: true)` for status transitions and never conveys state by color alone. |
| **`SbConfirmationSheet`** | `lib/features/account/presentation/widgets/` | **Proposed new reusable widget** | Bottom sheet / dialog scaffold (`radii.sheetTop: 24dp`, `SafeArea`, scrollable for `2.0x` text scale) for explicit multi-option confirmations (Enable Anonymous Sync sheet, Turn Off Cloud Sync, Sign Out, Delete Cloud Copy, Delete Account & Cloud Data, Remove Device). Enforces clear visual separation (`>= spacing.md`) between safe/primary and destructive buttons plus `>= 48dp` targets. |
| **`SbOtpCodeField`** | `lib/features/account/presentation/widgets/` | **Proposed new reusable widget** | Accessible 6-digit numeric OTP input supporting OS autofill (`AutofillHints.oneTimeCode`), full clipboard paste sanitization (strips whitespace/dashes, keeps 6 digits), tabular monospace display (`AppTheme.codeMono`), clear error border/message, and `>= 48dp` height. Used identically by `/account/claim` and `/account/sign-in`. |
| **`SbDeviceRow`** | `lib/features/account/presentation/widgets/` | **Proposed new reusable widget** | Renders a bound `device_identities` entry with `display_handle`, grouped monospace `public_key_fingerprint`, role pill (`Primary` / `Secondary`), optional `This device` pill, status (`Active` / `Revoked`), and conditional `Remove` button (`>= 48dp`, hidden on current/revoked devices, disabled offline). |
| **`SbInfoBanner`** | `lib/core/theme/widgets/sb_primitives.dart` *(optional)* | **Proposed minor variant** | Calm non-warning sibling of `SbWarningBanner` using `colors.statusActive` palette (`verified_user_outlined` icon) for the `claimed` recoverable-account reminder card and `CloudMode.unavailable` neutral info state (using `colors.surfaceSubtle`). Avoids misusing amber warning styling for positive states. |

## Removal / Replacement of Stale Slice 1 Copy

The following Slice 1 copy **must be replaced** during `S2-11` so no stale placeholder text remains:

| File / Surface | Current Slice 1 Copy | Slice 2 Replacement |
| --- | --- | --- |
| `lib/features/profile/presentation/profile_screen.dart` — `SbUpcomingFeatureCard` | `"Cloud Sync & Claim Account — Coming in Slice 2"`, badge `"Slice 2"`, body `"Optional cloud backup, multi-device sync, and cryptographic account claiming will arrive in Slice 2 using this device's existing keypair."` | Replaced by **Cloud Sync & Account Card** (`screens/profile-cloud-card.md`): live sync status/actions when `CloudMode.available`, or `"Cloud Sync isn't configured in this build — your data stays on this device."` when `CloudMode.unavailable`. Remove `SbUpcomingFeatureCard` usage (and remove dead widget once unused). |
| `lib/features/profile/presentation/profile_screen.dart` — `_DeviceLossReminderCard` | `"Your cryptographic key and streak history are stored only on this device in Slice 1..."` | Replaced by state-aware **Storage Reminder Card** (`screens/onboarding-disclosure.md`): `local_only` / `unavailable`, `anonymous_cloud` (device-bound backup warning), or `claimed` (calm recoverable-account reminder). |
| `lib/features/onboarding/presentation/onboarding_screen.dart` — `SbWarningBanner` | `"Anonymous local mode stores your cryptographic key and streak history only on this device... with no recovery in this version."` | When `CloudMode.unavailable`, retain exact local-only warning copy. When `CloudMode.available`, replace with 3-tier disclosure distinguishing local-only default, optional non-recoverable Anonymous Cloud Sync, and recoverable Claim Account via email OTP (`screens/onboarding-disclosure.md`). |
| `lib/features/profile/presentation/profile_screen.dart` — version caption | `"Streak Buddy · v1.0.0 (Offline Core)"` | Update mode suffix accurately (e.g., reflect `Cloud Enabled` vs `Local Only` without claiming Slice 1-only build when Supabase is configured; optional minor update). |

## Accessibility
- **Live regions (`liveRegion: true`):** Apply to `SbSyncStatusRow` on status transitions (`Syncing` → `Synced` / `Needs attention`), Claim/Sign-In atomic progress dialog step text, OTP resend cooldown expiration (announce once when *"Resend code"* becomes available — do **not** spam every second), and inline validation/network error messages.
- **Autofill & Paste:** `SbOtpCodeField` sets `keyboardType: TextInputType.number`, `textInputAction: TextInputAction.done`, `autofillHints: const [AutofillHints.oneTimeCode]`, and `FilteringTextInputFormatter.digitsOnly` with paste handling that trims spaces/hyphens before taking up to 6 digits.
- **Destructive Target Separation:** Every destructive button (`Delete Cloud Copy`, `Delete Account & Cloud Data`, `Remove Device`) is separated from safe actions by at least `spacing.md` (`12dp`) and never placed directly adjacent to `Sync Now` or `Continue`.
- **No Email Leakage:** Email input controllers are strictly local to `/account/claim` and `/account/sign-in` `State` and cleared on `dispose()` / route pop. No email is rendered on `/profile`, `/account`, or `/account/devices`.

## Living profile updates
When this handoff is approved and `S2-11` ships, update `.open-factory/domains/design-system.md` to:
1. Add Slice 2 Penpot page/board IDs once created and visually approved.
2. Add the 4 new routes (`/account`, `/account/claim`, `/account/sign-in`, `/account/devices`) to `## Contracts` → Navigation.
3. Add `SbSyncStatusRow`, `SbConfirmationSheet`, `SbOtpCodeField`, `SbDeviceRow`, and `SbInfoBanner` (if adopted) to the documented component list.
4. Note the removal of `SbUpcomingFeatureCard` and the updated state-aware storage reminder rule.
