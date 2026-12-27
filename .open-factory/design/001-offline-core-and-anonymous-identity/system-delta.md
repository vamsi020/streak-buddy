# System Delta — 001-offline-core-and-anonymous-identity

> **Historical note (2026-12-27):** This document records the original Focused Momentum starter proposal from before design exploration and remains for history only. The approved, current design system is **Slate Kinetic**, defined in `.open-factory/design/slate-kinetic-tokens.json` and promoted in `.open-factory/domains/design-system.md`; follow those sources for all implementation work.

> **Posture:** Greenfield starter design system proposal. `.open-factory/domains/design-system.md` does not yet exist. Every token, component, and Flutter Material 3 theme convention below is a **proposed delta with rationale** for user sign-off prior to `S1-5`, to be promoted into `.open-factory/domains/design-system.md` by `orchestrator` via `factory_domain_save` once confirmed.

## Profile alignment
- **Living profile status (`domains/design-system.md`):** `.open-factory/domains/design-system.md` does not yet exist because Streak Buddy is a greenfield repository (`README.md` only; `lib/`, `test/`, and `pubspec.yaml` will be scaffolded in `S1-1` per ADR 003). This `system-delta.md` establishes the initial starter profile proposal mapped to `domains/design-system.md` (`paths: ["lib/core/theme/", "lib/features/"]`) for user review and promotion prior to `S1-5`.
- **Target stack (grounded in `.open-factory/context.md` & ADR 003):**
  - **Framework:** Flutter (Dart), targeting iOS & Android (`ThemeData(useMaterial3: true)`).
  - **State & Navigation:** Riverpod (`flutter_riverpod`) + GoRouter (`go_router`).
  - **Theme & UI Source Prefixes:** `lib/core/theme/` and `lib/features/`.
- **Proposed Visual Direction — "Focused Momentum":**
  - **Tone:** Calm, honest, athletic-logbook clarity — motivating without gamification clutter, neon overload, or guilt-tripping copy.
  - **Surface Character:** Warm off-white paper canvas in Light mode (`#FAF9F6`) with crisp pure-white flat cards (`#FFFFFF`) and 1dp hairline borders; deep charcoal-slate canvas in Dark mode (`#111315`) with lifted graphite cards (`#1B1F23`) and 1dp dividers.
  - **Density & Hierarchy:** Generous breathing room (`16dp` outer margins, `12–16dp` card padding), tabular figures (`FontFeature.tabularFigures()`) on all streaks/counters, and clear separation between card navigation taps and one-tap check-in targets.
  - **Motion & Tactile Restraint:** Short, purposeful transitions (`120–220ms`, `Curves.easeOutCubic`) paired with subtle platform haptics on check-in and badge unlock; zero decorative parallax or auto-playing loops.

## Tokens

All tokens below are **proposed starter deltas** structured for Flutter `ThemeData` (`ColorScheme` + `TextTheme`) and custom `ThemeExtension`s under `lib/core/theme/`:
- `StreakBuddyColors extends ThemeExtension<StreakBuddyColors>`
- `StreakBuddySpacing extends ThemeExtension<StreakBuddySpacing>`
- `StreakBuddyRadii extends ThemeExtension<StreakBuddyRadii>`

### 1. Semantic Surface, Text & Brand Color Tokens (Proposed)

| Token | Light Mode | Dark Mode | Usage & Rationale |
| --- | --- | --- | --- |
| `brandPrimary` (`colorScheme.primary`) | `#D9480F` | `#FF7849` | Ember Flame — primary CTAs, active nav accent, streak highlight. WCAG AA (`>= 4.5:1`) with `onPrimary`. |
| `brandOnPrimary` (`colorScheme.onPrimary`) | `#FFFFFF` | `#1A0A00` | High-contrast foreground on primary buttons/badges (`5.1:1` light, `7.2:1` dark). |
| `brandPrimaryContainer` | `#FFF0E6` | `#3D1C0E` | Soft tinted containers for brand highlights & unlocked badges. |
| `brandOnPrimaryContainer` | `#8C2D04` | `#FFD6C4` | Accessible text/icon on primary container (`>= 7:1`). |
| `surfaceCanvas` (`scaffoldBackgroundColor`) | `#FAF9F6` | `#111315` | Warm off-white / charcoal-slate base canvas; reduces glare vs pure `#FFF`/`#000`. |
| `surfaceCard` (`colorScheme.surface`) | `#FFFFFF` | `#1B1F23` | Elevated flat card surface for habit cards, metrics, and profile cards. |
| `surfaceSubtle` (`colorScheme.surfaceContainerLow`) | `#F3F1EC` | `#23282E` | Secondary wells, input fills, locked badge backgrounds, skeletons. |
| `borderHairline` (`colorScheme.outlineVariant`) | `#E7E5E0` | `#2B3036` | 1dp structural card borders and dividers (replaces heavy drop shadows). |
| `borderStrong` (`colorScheme.outline`) | `#949088` | `#636B75` | Input borders, unchecked checkboxes, secondary button outlines (`>= 3:1` UI contrast). |
| `textPrimary` (`colorScheme.onSurface`) | `#18181B` | `#F4F4F5` | Headings, habit titles, metric values (`>= 14:1` contrast). |
| `textSecondary` (`colorScheme.onSurfaceVariant`) | `#52525B` | `#A1A1AA` | Metadata, helper text, locked badge criteria (`>= 6.5:1` contrast). |
| `error` (`colorScheme.error`) | `#C81E1E` | `#F87171` | Destructive delete actions, validation errors, storage error icons. |
| `errorContainer` (`colorScheme.errorContainer`) | `#FEF2F2` | `#3F1515` | Recoverable error banners on onboarding/dashboard. |
| `onErrorContainer` (`colorScheme.onErrorContainer`) | `#7F1D1D` | `#FECACA` | High-contrast error banner copy (`>= 7:1`). |

### 2. Allowlisted Habit Accent Color Tokens (`color_key`, Proposed)

Maps 1:1 to Spec `001` allowlist (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`). Each key defines `accent` (check-in button fill / progress bar / icon), `container` (soft icon badge fill), and `onContainer` (icon/label on container, WCAG AA `>= 4.5:1`):

| `color_key` | Light `accent` / `container` / `onContainer` | Dark `accent` / `container` / `onContainer` | Semantic Label |
| --- | --- | --- | --- |
| `ember` | `#D9480F` / `#FFF0E6` / `#8C2D04` | `#FF7849` / `#3D1C0E` / `#FFD6C4` | Ember orange |
| `ocean` | `#0B6E99` / `#E6F4FA` / `#064461` | `#4DB8E8` / `#0E2C3B` / `#C7ECFC` | Ocean blue |
| `forest` | `#1E7A4C` / `#E7F6EE` / `#0F4D2E` | `#4CC988` / `#0F2E1E` / `#C8F2DC` | Forest green |
| `sunset` | `#B45309` / `#FEF3C7` / `#78350F` | `#F5A623` / `#382508` / `#FDE68A` | Sunset amber |
| `violet` | `#6D28D9` / `#F3E8FF` / `#4C1D95` | `#A78BFA` / `#261842` / `#E9D5FF` | Violet purple |
| `slate` | `#475569` / `#F1F5F9` / `#1E293B` | `#94A3B8` / `#1E293B` / `#E2E8F0` | Slate gray |

### 3. Streak Status Semantic Tokens (`StreakStatus`, Proposed)

Always paired with a distinct Material icon + concise text label (never color alone):

| `StreakStatus` | Light `fg` / `container` | Dark `fg` / `container` | Paired Icon & Default Label |
| --- | --- | --- | --- |
| `active` | `#166534` / `#E7F6EE` | `#86EFAC` / `#0F2E1E` | `Icons.check_circle_rounded` — `"Active"` |
| `atRisk` | `#92400E` / `#FEF3C7` | `#FDE68A` / `#382508` | `Icons.schedule_rounded` — `"At risk"` |
| `protected` | `#075985` / `#E6F4FA` | `#BAE6FD` / `#0E2C3B` | `Icons.shield_rounded` — `"Protected"` |
| `broken` | `#475569` / `#F1F5F9` | `#CBD5E1` / `#1E293B` | `Icons.restart_alt_rounded` — `"Start fresh"` |

### 4. Typography Scale (Proposed)
- **Font Families:** Platform-native sans-serif (`SF Pro` on iOS, `Roboto` on Android) for zero offline bundle overhead and native OS Dynamic Type; platform monospace (`SF Mono` / `Roboto Mono` via `fontFamily: 'monospace'`) for `public_key_fingerprint` and `anonymous_id`.
- **Tabular Figures:** Apply `fontFeatures: [FontFeature.tabularFigures()]` on all streak counts, weekly `X / Y` counters, shield counts (`X / 3`), character counters (`0/60`, `0/200`, `0/280`), and badge progress (`3 / 7`).
- **Scale:**
  - `displayMetric` (`28sp`, Bold, line-height `1.15`): Primary streak numbers on Detail metric tiles.
  - `headlineMedium` (`24sp`, Bold, line-height `1.25`): Screen titles (`Today`, Onboarding headline).
  - `titleLarge` (`20sp`, SemiBold, line-height `1.3`): Section headings, `display_handle`, dialog titles.
  - `titleMedium` (`16sp`, SemiBold, line-height `1.35`): Habit card titles (max 2 lines on `/`, unwrapped on `/habits/:id`).
  - `bodyMedium` (`15sp`, Regular, line-height `1.45`): Descriptions, check-in notes, warning copy, badge criteria.
  - `labelLarge` (`14sp`, SemiBold, line-height `1.25`): Primary/secondary button labels, segmented buttons.
  - `labelMedium` (`12sp`, Medium, line-height `1.25`): Status chips, shield pills, character counters, dates.
  - `codeMono` (`14sp`, Medium monospace, letter-spacing `0.5`): `public_key_fingerprint` (`XXXX-XXXX-XXXX-XXXX`) and `anonymous_id`.

### 5. Spacing, Radii, Elevation & Motion Scales (Proposed)
- **Spacing (4dp base grid):** `xs = 4`, `sm = 8`, `md = 12`, `lg = 16`, `xl = 20`, `xxl = 24`, `xxxl = 32`, `touchMin = 48`.
- **Border Radii:** `card = 16dp`, `control = 12dp` (buttons, text fields, icon tiles), `pill = 999dp` (status chips, shield badges, progress bars), `sheetTop = 24dp` (bottom sheets).
- **Elevation / Surface Hierarchy:**
  - `level0` (`elevation: 0`): Canvas (`surfaceCanvas`).
  - `level1` (`elevation: 0` + `1dp` `borderHairline`): Cards (`surfaceCard`) — crisp, shadow-free hierarchy across Light & Dark.
  - `level2` (`elevation: 3`): Floating Action Button, bottom sheets, dialogs, and floating snackbars.
- **Motion & Haptics:**
  - Micro-interactions (check-in toggle, chip select): `120ms`, `Curves.easeOutCubic` + `HapticFeedback.lightImpact()` (check-in) / `HapticFeedback.selectionClick()` (pickers).
  - Card/layout transitions (weekly selector reveal, progress fill): `220ms`, `Curves.easeOutCubic`.
  - Sheets/dialogs: `280ms`, `Curves.easeOutCubic`; badge unlock: `HapticFeedback.mediumImpact()`.
  - Reduced motion: `MediaQuery.disableAnimations` sets durations to `Duration.zero` and disables skeleton shimmer.

### 6. Allowlisted Habit Icon Mapping (`icon_key`, Proposed)
Uses standard Flutter `Icons.*_rounded` (zero third-party icon font bloat, consistent rounded geometry):
`flame` -> `local_fire_department_rounded`, `run` -> `directions_run_rounded`, `book` -> `menu_book_rounded`, `water` -> `water_drop_rounded`, `meditate` -> `self_improvement_rounded`, `gym` -> `fitness_center_rounded`, `code` -> `code_rounded`, `sleep` -> `bedtime_rounded`, `bike` -> `directions_bike_rounded`, `walk` -> `directions_walk_rounded`, `music` -> `music_note_rounded`, `journal` -> `edit_note_rounded`.

## Components

All components below are **proposed starter components** under `lib/core/theme/` and shared feature widgets, maximizing standard Material 3 widgets and introducing focused wrappers only where domain semantics require them:

| Component | Reuse vs. Proposed Delta | Rationale |
| --- | --- | --- |
| `FilledButton`, `OutlinedButton`, `TextButton`, `SegmentedButton`, `CheckboxListTile`, `TextFormField`, `AlertDialog`, `SnackBar` | **Reuse (Flutter M3 standard)** | Styled globally via `ThemeData` (`minHeight: 48–52dp`, `12dp` radius) for native iOS/Android ergonomics and accessibility out of the box. |
| `SbSurfaceCard` | **Proposed wrapper** | Standardizes `surfaceCard` fill, `16dp` radius, `1dp` `borderHairline`, `elevation: 0`, and optional `InkWell` ripple across all 5 screens. |
| `SbHabitCard` + `SbCheckInButton` | **Proposed composite** | Enforces non-overlapping card navigation tap vs `>= 48x48dp` one-tap check-in target, 2-line title ellipsis, tabular streak metrics, and weekly progress bar. |
| `SbStatusChip` & `SbShieldPill` | **Proposed primitive** | Enforces WCAG AA icon + text pairing for all 4 `StreakStatus` values and `0..3` shield counts so status is never conveyed by color alone. |
| `SbIconPickerGrid` & `SbColorPickerRow` | **Proposed form controls** | Maps the 12 allowlisted `icon_key`s and 6 allowlisted `color_key`s with `>= 48x48dp` tiles, semantic labels, and non-color selection indicators. |
| `SbWarningBanner` & `SbErrorBanner` | **Proposed feedback surfaces** | Consistent high-contrast warning (Device-Loss Disclosure & Reminder) and recoverable error (with Retry button) surfaces. |
| `SbHistoryRow` | **Proposed list item** | Unambiguously distinguishes check-in rows (date + full wrapped note up to 280 chars) from shield-used rows (shield icon + `"Shield used"` badge). |
| `SbBadgeCard` | **Proposed catalog card** | Standardizes unlocked (accented + checkmark + date) vs locked (muted + lock icon + criterion) milestone presentation across `/badges`. |

## Accessibility
- **Touch targets:** Minimum `48x48dp` hit target on all buttons, icon actions, check-in toggles, picker tiles, and checkboxes (`MaterialTapTargetSize.padded` enforced globally in `ThemeData`).
- **Contrast:** WCAG 2.1 AA minimum (`>= 4.5:1` normal text, `>= 3:1` large text & UI boundaries/focus rings) across both Light and Dark themes; status never relies on color alone.
- **Dynamic Text Scaling:** All layouts tested up to `2.0x` (`TextScaler.linear(2.0)`): no fixed-height cards that clip wrapped text; flexible `Row`/`Wrap` fallbacks prevent horizontal overflow.
- **Screen Readers (TalkBack & VoiceOver):** Explicit `Semantics` headers, merged card summaries, distinct labels for check-in toggle vs card open, `liveRegion: true` on error banners and dynamic rest-day helper text, and full human-readable labels for all 12 icons and 6 colors.
- **Reduced Motion:** Global helper checking `MediaQuery.disableAnimationsOf(context)` collapses animation durations to `Duration.zero` and disables shimmer animations.

## Living profile updates

When the user approves this starter design system proposal, `orchestrator` should promote it via `factory_domain_save` with:
- **`id`:** `design-system`
- **`title`:** `Design System & Flutter UI Conventions`
- **`status`:** `active`
- **`paths`:** `["lib/core/theme/", "lib/features/"]`
- **`content`:** Promote the confirmed sections below:
  - `## Purpose`: Governs Streak Buddy's cross-platform Flutter Material 3 visual language, Light/Dark themes, semantic tokens, responsive breakpoints, shared UI primitives, and accessibility invariants across iOS & Android.
  - `## Contracts`:
    - **Framework & Theme Architecture:** Flutter Material 3 (`ThemeData(useMaterial3: true)`) with `ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, and `StreakBuddyRadii` in `lib/core/theme/`.
    - **Visual Direction ("Focused Momentum"):** Warm off-white (`#FAF9F6`) / charcoal-slate (`#111315`) canvases, flat `16dp` cards with `1dp` hairline borders (`elevation: 0`), Ember Flame (`#D9480F` / `#FF7849`) brand accent, platform sans-serif + monospace for cryptographic IDs, tabular figures on all metrics.
    - **Color Tokens:** Confirmed Light/Dark semantic tokens, 6 allowlisted habit accent keys (`ember`, `ocean`, `forest`, `sunset`, `violet`, `slate`), and 4 `StreakStatus` tokens (`active`, `atRisk`, `protected`, `broken`).
    - **Iconography:** Rounded Material icons mapped 1:1 to the 12 allowlisted `icon_key` values.
    - **Responsive Breakpoints:** Compact `< 600dp` (single column), Medium `600..839dp` (constrained column / 2-col grid), Wide `>= 840dp` (max-width `960–1040dp` 2-col / master-detail).
    - **Navigation:** GoRouter declarative stack with disclosure redirect guard (`/` root, push routes `/habits/new`, `/habits/:id`, `/habits/:id/edit`, `/badges`, `/profile`).
  - `## Invariants`:
    - Every interactive target is `>= 48x48dp`.
    - WCAG AA contrast (`>= 4.5:1` text, `>= 3:1` UI borders) in both Light and Dark themes; status never conveyed by color alone.
    - Layouts remain unclipped at `2.0x` text scaling and respect `SafeArea`, virtual keyboard insets, and `MediaQuery.disableAnimations`.
    - Never hardcode raw hex colors or spacing literals inside `lib/features/*/presentation/`; always read from `Theme.of(context)` / `ThemeExtension`s.
  - `## Pitfalls`:
    - Avoid fixed-height habit cards that clip 60-char titles or break at `2.0x` font scale.
    - Avoid overlapping the habit card tap target with the trailing one-tap check-in button without `>= 12dp` visual/hit separation.
    - Never render interactive-looking dead buttons for Slice 2 upcoming features.
