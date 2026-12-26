# Screen — onboarding

## Purpose
- **Actor:** First-Time Anonymous User launching Streak Buddy before `disclosure_acknowledged_at` is set.
- **Job:** Understand the offline-first, zero-PII anonymous model, preview the locally generated anonymous handle, explicitly acknowledge the permanent device-loss warning, and unlock entry into the app.
- **Entry point:** Automatic GoRouter redirect to `/onboarding` whenever `identity_profile.disclosure_acknowledged_at == NULL`.
- **Observable success outcome:** User checks the acknowledgment checkbox, taps **"Start Tracking Offline"**, `disclosure_acknowledged_at` is persisted in SQLite, and the app replaces the route stack with `/` (Today Dashboard).

## Hierarchy and primary action
1. **Top brand & value proposition header:** Streak Buddy emblem, headline (*"Track streaks privately, completely offline"*), and concise 1-sentence zero-PII explanation (*"No account, email, or cloud required to start."*).
2. **Generated Anonymous Identity preview card:** Displays the deterministic `display_handle` (e.g., `Swift-Falcon-4A9F`) with a brief caption (*"Your device-bound anonymous handle"*) so the user sees their identity is already provisioned locally.
3. **Prominent No-Recovery Warning callout:** High-visibility warning surface with shield/warning icon and plain-language copy explaining that cryptographic keys and streak history are stored only on this device in Slice 1, and uninstalling the app, clearing app storage, or losing the device permanently destroys data with no cloud recovery.
4. **Mandatory Acknowledgment Control:** Full-width tappable checkbox row (*"I understand my anonymous data is stored only on this device and cannot be recovered if lost"*).
5. **Primary action:** Full-width filled button **"Start Tracking Offline"** pinned in the bottom action zone (disabled until acknowledgment is checked and identity is loaded).
6. **Secondary / destructive actions:** None (no skip, no bypass, no back navigation).

## Responsive and platform behavior
- **Compact (Mobile Phone, `< 600dp`):** Single-column scrollable body (`SingleChildScrollView`) with a sticky bottom action area containing the acknowledgment checkbox and primary CTA, separated by a 1dp hairline divider when content scrolls. Horizontal padding `20dp`.
- **Medium (Tablet / Foldables, `600dp..839dp`):** Centered single-column content card constrained to `maxWidth: 520dp` with generous vertical breathing room; sticky bottom CTA aligned to the card's max width.
- **Wide (Large Tablet Landscape / Desktop preview, `>= 840dp`):** Centered content column constrained to `maxWidth: 560dp` (no stretched full-bleed buttons or multi-column fragmentation).
- **Touch targets and gestures:** Full-width acknowledgment checkbox row (`>= 56dp` tall) and primary CTA (`>= 52dp` tall) exceed the `48x48dp` minimum touch target; zero hidden gestures required.
- **Safe areas:** Respect top status bar / Dynamic Island and bottom home indicator (`SafeArea`) across iOS and Android.
- **Virtual keyboard:** N/A — no text inputs on `/onboarding`.
- **Orientation:** Portrait and landscape supported; scrollable body ensures the warning, handle card, checkbox, and CTA remain reachable in short landscape viewports while preserving checkbox state on rotation.
- **Scroll behavior:** Vertical scroll owns body content; sticky bottom footer remains visible at all times so the primary CTA is never buried.
- **Platform navigation:** Hardware/OS back button or swipe-back cannot bypass `/onboarding` (exits app or is absorbed per OS convention); completing onboarding uses `context.go('/')` so `/onboarding` is removed from the back stack.
- **Offline & permissions:** Zero network calls and zero runtime OS permissions requested.

## States
- **initial:** Screen renders brand header and skeleton placeholder for the handle card while `IdentityService.ensureIdentity()` resolves; checkbox is unchecked and **"Start Tracking Offline"** is disabled.
- **loading:** While `ensureIdentity()` or `acknowledgeDeviceLossDisclosure()` is in flight, display a subtle inline progress indicator (inside the handle card during init, or replacing button label with an inline spinner during submit) and keep interactive controls disabled to prevent double-submission.
- **success:** `AnonymousIdentity` is loaded and displayed (`display_handle` visible); checking the disclosure checkbox enables **"Start Tracking Offline"**; tapping it persists `disclosure_acknowledged_at` and navigates to `/`.
- **empty:** N/A — an anonymous identity is always generated on first launch; there is no user-authored empty collection on this screen.
- **error:** If `IdentityService.ensureIdentity()` throws `IdentityStorageException` (OS Keychain/Keystore failure) or SQLite write fails, replace the handle preview with an inline error banner (*"Couldn't set up secure storage on this device"*, plain-language recovery tip without stack traces), keep the checkbox and **"Start Tracking Offline"** disabled/hidden, and show a prominent **"Retry"** button that re-runs `ensureIdentity()`. Never bypass `/onboarding`.
- **disabled:** **"Start Tracking Offline"** remains visually and semantically disabled whenever `identity == null`, `isSubmitting == true`, or `disclosureAccepted == false`.

## Component mapping
- **Existing project components and tokens reused:** Greenfield repository (`.open-factory/domains/design-system.md` not yet created); reuses standard Flutter Material 3 components (`Scaffold`, `SafeArea`, `CheckboxListTile`, `FilledButton`, `OutlinedButton`) and standard M3 `ColorScheme` / `TextTheme` slots.
- **Proposed new components (reuse-versus-deviation rationale):**
  - `SbSurfaceCard` (wrapper around M3 `Card`) — *Deviation rationale:* Standard M3 filled cards lack consistent 1dp hairline border hierarchy across Light/Dark; a thin wrapper guarantees uniform `16dp` radius and `elevation: 0` across all 5 screens.
  - `SbWarningBanner` & `SbErrorBanner` — *Deviation rationale:* M3 `MaterialBanner` is tied to top app-bar slots and cannot sit inline inside a scrollable disclosure gate; inline semantic banners ensure the No-Recovery Warning and Retry error remain prominent beside the checkbox.
- **Proposed design tokens (reuse-versus-deviation rationale):**
  - `surfaceCanvas`, `surfaceCard`, `borderHairline`, `brandPrimary`, `brandOnPrimary`, `statusAtRisk` / `statusAtRiskContainer`, `errorContainer`, `spacing.xl` (`20dp`), `radii.card` (`16dp`), `radii.control` (`12dp`) via `StreakBuddyColors` / `StreakBuddySpacing` / `StreakBuddyRadii` `ThemeExtension`s — *Rationale:* M3 `ColorScheme` does not provide dedicated semantic warning/streak-status tokens; see `system-delta.md` (provisional until promoted into `.open-factory/domains/design-system.md`).

## Interaction and accessibility
- **Focus:** Logical top-to-bottom order: Header -> Anonymous Handle Card -> No-Recovery Warning -> Acknowledgment Checkbox -> **"Start Tracking Offline"** CTA (or **"Retry"** button in error state). On error, move focus to the error banner/Retry button.
- **Keyboard:** `Tab` / `Shift+Tab` navigates between checkbox and CTA (or Retry); `Space` toggles checkbox; `Enter` activates enabled CTA.
- **Pointer/touch:** Checkbox row hit target is full width and `>= 56dp` tall; CTA is `>= 52dp` tall; clear pressed ripple/opacity state on both iOS and Android.
- **Labels/semantics:**
  - Screen heading marked with `Semantics(header: true)`.
  - Warning banner uses explicit semantic label prefixed with `"Warning: "`.
  - Checkbox exposes `checked` state and full disclosure sentence as its accessible label.
  - Disabled CTA announces disabled state and hint (*"Confirm the device-loss notice above to continue"*).
  - Error banner uses `liveRegion: true` so TalkBack/VoiceOver announces secure-storage errors immediately.
- **Contrast:** All text, icons, checkbox border, warning banner text, and button labels meet `>= 4.5:1` contrast in both Light and Dark themes; warning status pairs icon + `"Important: No cloud recovery"` heading rather than relying on amber color alone.
- **Reduced motion:** When `MediaQuery.disableAnimations` is true, replace handle-load shimmer/fade with an instant state swap.

## Acceptance checks
- [ ] Launching with `disclosure_acknowledged_at == NULL` redirects to `/onboarding` regardless of requested route.
- [ ] Generated `display_handle` (matching `<Adjective>-<Noun>-<4 UPPER HEX>`) is displayed before acknowledgment.
- [ ] **"Start Tracking Offline"** is disabled initially, enables only when the disclosure checkbox is checked, and disables again if unchecked.
- [ ] Tapping **"Start Tracking Offline"** persists `disclosure_acknowledged_at` and navigates to `/`; pressing Back from `/` does not return to `/onboarding`.
- [ ] Simulating `IdentityStorageException` displays the non-technical error banner with a working **"Retry"** button and blocks entry to `/`.
- [ ] At 200% text scale and in landscape orientation, all copy wraps cleanly without clipping and the checkbox + CTA remain reachable.
