---
id: design-system
title: Design System & Flutter UI Conventions
status: active
paths: [lib/core/theme/, lib/features/]
updated: 2026-12-30T12:00:00.000Z
---
## Purpose
Governs Streak Buddy's cross-platform Flutter visual language (**"Slate Kinetic"** — refined Light & Dark themes), semantic color/spacing/radii tokens, responsive breakpoints, Penpot-first design refinement gate, and accessibility invariants across iOS & Android.

## Contracts
- **Penpot-First Design Gate:** Before writing or modifying Flutter UI code for new screens or visual redesigns, agents must explore, refine, and visually inspect the design in **Penpot** (via the Penpot MCP server), export PNG previews, and obtain explicit user approval. Canonical token handoff: `.open-factory/design/slate-kinetic-tokens.json`.
  - **Approved Penpot Source:** File `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic` (`9297c3a8-3dfe-8025-8009-290b27f24c65`, Today & Squad Dark/Light), token sets `SlateKinetic-Dark` & `SlateKinetic-Light`.
  - **Slice 1 Penpot Extension:** Page `Refined - Slate Kinetic (Slice 1)` (`9297c3a8-3dfe-8025-8009-29b4c138f04a`) — Board 1 `Slate Kinetic Slice 1 — Onboarding, Habit Form & Detail` (`9297c3a8-3dfe-8025-8009-29b4f0bbf888`) and Board 2 `Slate Kinetic Slice 1 — Badges & Profile` (`9297c3a8-3dfe-8025-8009-29b528cc8d2f`).
  - **Slice 2 Penpot Extension:** Page `Refined - Slate Kinetic (Slice 2)` (`e186197b-8246-8025-8009-2aa0de5728fd`) — Board 1 `Slate Kinetic Slice 2 — Profile Cloud Card & States (Dark & Light)` (`e186197b-8246-8025-8009-2aa103753a44`), Board 2 `Slate Kinetic Slice 2 — Claim Account & Sign-In OTP Flows (Dark & Light)` (`e186197b-8246-8025-8009-2aa1789c5f82`), and Board 3 `Slate Kinetic Slice 2 — Devices, Confirmations & Onboarding Disclosure (Dark & Light)` (`e186197b-8246-8025-8009-2aa1a62e0ce6`).
  - **Implemented Slice 1 Screens (Issue #11):** All 6 Slice 1 Flutter screens (`OnboardingScreen`, `TodayDashboardScreen`, `HabitFormScreen`, `HabitDetailScreen`, `BadgesScreen`, `ProfileScreen`) implement the approved Slate Kinetic Light/Dark system via `SbSurfaceCard`, `SbHeroCard` (`22dp`), `SbStatusChip`, `SbShieldPill`, `SbBottomNav` (`20dp` floating pill with the 3 real Slice 1 tabs: `Today`, `Badges`, `Profile` — no dead `Squad` tab), `radii.iconBox` (`12dp`), and circular `>= 48x48dp` `SbCheckInButton`.
  - **Implemented Slice 2 Cloud & Account Components (S2-11, Issue #8):** Added `SbInfoBanner` (`lib/core/theme/widgets/sb_primitives.dart`), `SbSyncStatusRow`, `SbConfirmationSheet`, `showSbConfirmDialog`, `SbOtpCodeField` (`lib/core/theme/widgets/sb_cloud_widgets.dart`), and `SbDeviceRow` (`lib/features/account/presentation/widgets/sb_device_row.dart`). Replaced `SbUpcomingFeatureCard` (removed) on `/profile` with `CloudSyncCard` and replaced static `_DeviceLossReminderCard` with state-aware `CloudStorageReminderCard`.
- **Framework & Theme Architecture:** Flutter Material 3 (`ThemeData(useMaterial3: true)`) with `ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, and `StreakBuddyRadii` in `lib/core/theme/`, derived from and extending `.open-factory/design/slate-kinetic-tokens.json` (Slate Kinetic v1.0). The extensions normalize approved tokens for runtime use (e.g., `bg`→`surfaceCanvas`, `elevated`→`surfaceSubtle`, `primarySoft`→`brandPrimaryContainer`) and add component-needed semantic tokens (warning colors, streak status palettes, `fabClearance: 88`, `touchMin: 48`) that are not all present verbatim in the JSON handoff.
- **Theme Mode Control:** Supports Light, Dark, and System modes, with an in-app `SegmentedButton` switcher (`System` / `Light` / `Dark`, defaulting to `System`) on `/profile`.
- **Visual Direction ("Slate Kinetic" — Modern, Airy, Dual-Theme):**
  - **Dark Mode (Lifted Slate — never pitch-black):** Canvas `#161920`, Surface `#1E222B`, Elevated `#262B37`, Hairline Border `#313746`, Strong Border `#6E7787`, Primary `#FF6B3D` (`onAccent: #161920`), Primary Container `#2E1E19`, Streak `#F5B73B` (soft `#2B2416`), Shield `#4CC3F7` (soft `#162936`, border `#274B63`), Success `#34D399` (soft `#132B24`, border `#215342`), Text `#F3F4F6` / `#A1A8B5` / `#6E7787`.
  - **Light Mode (Crisp Off-White):** Canvas `#F6F7F9`, Surface `#FFFFFF`, Elevated `#EFF1F5`, Hairline Border `#E2E6EC`, Strong Border `#858E9E`, Primary `#E85426` (`onAccent: #161920`), Primary Container `#FDEEE8`, Streak `#C9820B` (soft `#FEF6E6`), Shield `#0E7AA8` (soft `#EAF6FC`, border `#BDE0F0`), Success `#14805A` (soft `#EAF7F2`, border `#BCE3D3`), Text `#161920` / `#525A69` / `#858E9E`.
  - **Typography:** Target pairing `Space Grotesk` (700, `FontFeature.tabularFigures()`) · `DM Sans` (400–700) · `Space Mono` (400/700), currently using platform-default fallback until font assets are bundled in `pubspec.yaml`. `AppTheme` defines `labelSmall` (11sp caption) and `codeMono` (14sp medium monospace, letter-spacing `0.5`, using platform `monospace` fallback) for cryptographic IDs/fingerprints and metric captions.
  - **Radii & Elevation:** Cards `18dp`, controls/inputs `14dp`, pills/check-in rings `999dp`, bottom sheet top `24dp`, flat `elevation: 0` with `1dp` hairline borders, `4dp` spacing grid (`touchMin: 48`, `fabClearance: 88`).
- **Allowlisted Habit Accent Colors (`color_key`):**
  - `ember`: Light `#E85426` (`onAccent: #161920`) · Dark `#FF6B3D` (`onAccent: #161920`)
  - `ocean`: Light `#0E7AA8` (`onAccent: #FFFFFF`) · Dark `#4CC3F7` (`onAccent: #161920`)
  - `forest`: Light `#14805A` (`onAccent: #FFFFFF`) · Dark `#34D399` (`onAccent: #161920`)
  - `sunset`: Light `#C9820B` (`onAccent: #161920`) · Dark `#F5B73B` (`onAccent: #161920`)
  - `violet`: Light `#6D28D9` (`onAccent: #FFFFFF`) · Dark `#A78BFA` (`onAccent: #161920`)
  - `slate`: Light `#525A69` (`onAccent: #FFFFFF`) · Dark `#A1A8B5` (`onAccent: #161920`)
- **Streak Status Tokens (`StreakStatus` — always icon + text, WCAG AA >= 4.5:1 in both themes):**
  - `active`: Light `#0D5C40` on `#EAF7F2` · Dark `#34D399` on `#132B24` + `check_circle_rounded` + `"Active"`
  - `atRisk`: Light `#8C2D04` on `#FDEEE8` · Dark `#FF6B3D` on `#2E1E19` + `schedule_rounded` + `"At risk"`
  - `protected`: Light `#085475` on `#EAF6FC` · Dark `#4CC3F7` on `#162936` + `shield_rounded` + `"Protected"`
  - `broken`: Light `#525A69` on `#EFF1F5` · Dark `#A1A8B5` on `#262B37` + `restart_alt_rounded` + `"Start fresh"`
- **Iconography (`icon_key`):** Rounded Material icons mapped 1:1 to `flame`, `run`, `book`, `water`, `meditate`, `gym`, `code`, `sleep`, `bike`, `walk`, `music`, `journal`.
- **Responsive Breakpoints:** Compact `< 600dp` (single column), Medium `600..839dp` (constrained column / 2-col grid), Wide `>= 840dp` (max-width `960–1040dp` 2-col / master-detail).
- **Navigation:** GoRouter declarative stack with disclosure redirect guard (`/` root, push routes `/habits/new`, `/habits/:id`, `/habits/:id/edit`, `/badges`, `/profile`, `/account`, `/account/claim`, `/account/sign-in`, `/account/devices`, `/pulse`, `/pulse/questions`, `/pulse/write`, `/pulse/writings`, `/pulse/writings/:id`, `/pulse/recovery`, `/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology`). Cloud authentication state never bypasses `/onboarding`.

## Invariants
- Never modify Flutter UI code for a redesign or new screen without an approved Penpot design & exported token update.
- Every interactive target is `>= 48x48dp` (`MaterialTapTargetSize.padded`).
- WCAG AA contrast (`>= 4.5:1` normal text, `>= 3:1` UI borders) across both Light and Dark themes; status is never conveyed by color alone.
- Keep habit cards airy and uncluttered (one crisp metadata line instead of stacked micro-badges).
- Layouts remain unclipped at `2.0x` text scaling and respect `SafeArea`, virtual keyboard insets, and `MediaQuery.disableAnimations`.
- Never hardcode raw hex colors or arbitrary spacing-grid literals inside `lib/features/*/presentation/` (use `spacing.xs..xxxl`, `spacing.touchMin`, `spacing.fabClearance`, `radii.*`, and theme text styles). Component-local fixed geometry (icon/avatar container sizes, icon glyph sizes, skeleton heights, progress-bar min heights, responsive max-width constraints) is allowed when layouts remain unclipped at `2.0x` text scaling; scale-dependent text spacing must stay flexible/wrappable (no fixed-width Rows around long labels).

## Pitfalls
- Penpot MCP exports of `shapeId: "page"` can zoom into a clipped corner; always export specific board IDs for visual inspection.
- In Penpot, prefer `DM Sans` over `Inter` for pills/icons with Unicode symbols to avoid missing-glyph tofu boxes, and use explicit widths on pill boards instead of auto-width flex sizing. For checkmarks (`✓`), prefer inline SVG vector paths (`penpot.createShapeFromSvg`) so checkboxes and history dots never render as tofu boxes across fonts/renderers.
- Avoid fixed-height habit cards that clip 60-char titles or break at `2.0x` font scale.
- Avoid overlapping the habit card tap target with the trailing one-tap check-in button without `>= 12dp` separation.
- Never render interactive-looking dead buttons for Slice 2 upcoming features.
- In Flutter 3.50+, prefer `package:material_ui/material_ui.dart` over deprecated `package:flutter/material.dart` to keep `flutter analyze` warning-free.

## Slice 3 Social Pulse Core Extension (Spec 003 / Issue #14)
- **Approved Penpot Source:** File `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 3 — Social Pulse Core)` (`f4457407-fc3d-80df-8009-2c54fce012ae`), 4 Light/Dark boards exported to `.open-factory/design/003-social-pulse-anonymous-reflections-global-heatmap-habit-grou/prototype/exports/` and approved by user.
- **Implemented Screens & Components:** `PulseQuestionsScreen`, `PulseWritingEditorScreen`, `PulseMyWritingsScreen`, `PulseRecoveryScreen`, `SbPulseQuotaCard`, `SbPrivacyBadge`, `SbPulseWritingCard`, `showPulseDeleteConfirmationSheet`, and calm `SbCrisisSupportSheet` (`statusProtected` accents, ZERO alarmist red banners, explicit *"No one else has read what you wrote."*, `Call`/`Copy`/`Visit` with graceful copy fallback, online-only crisis detection in this slice). Entry card `_PulseReflectionsCard` on `/profile`.

## Slice 4 Global Heatmap & Methodology Extension (Spec 004 / Issue #15)
- **Approved Penpot Source:** File `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)` (`f4457407-fc3d-80df-8009-2cdee57ea5db`), 6 Light/Dark boards exported to `.open-factory/design/004-social-pulse-global-heatmap-topic-trends-wellbeing-index/prototype/exports/` and approved by user:
  - `Slate Kinetic Slice 4 — Global Heatmap (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce08125fc8c`)
  - `Slate Kinetic Slice 4 — Heatmap States: Offline, Error & Loading (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce091a829e3`)
  - `Slate Kinetic Slice 4 — Topic Drill-Down (Dark & Light)` (`f4457407-fc3d-80df-8009-2cdfd6df4c51`)
  - `Slate Kinetic Slice 4 — Drill-Down Offline & Pulse Entry (Dark & Light)` (`f4457407-fc3d-80df-8009-2cdffecf7ef5`)
  - `Slate Kinetic Slice 4 — Wellbeing Index & Methodology (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce02dab2d6e`)
  - `Slate Kinetic Slice 4 — Methodology Offline & Drill-Down Loading (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce0e750bb4b`)
- **Routes (behind Device-Loss Disclosure guard):** `/pulse/heatmap`, `/pulse/heatmap/:topicId?window=7d|30d|all` (drill-down follows selected heatmap window; default `30d`), `/pulse/methodology`. `Collective pulse` entry card below the Weekly Quota card on `/pulse` with `Heatmap` and `Methodology` CTAs.
- **Implemented Screens & Components:** `PulseHeatmapScreen`, `PulseTopicDrilldownScreen`, `PulseMethodologyScreen`; widgets `SbHeatLevelBadge`, `SbHeatScaleLegend`, `SbPrivacyLegendCard`, `SbHeatmapCellCard`, `SbEmptySuppressionCard`, `SbOfflineErrorCard`, `SbTrendBars`, `SbTopRegionRow`, `SbPulseCollectiveEntryCard`, `SbWeightsVersionPill`, `SbConfidenceBandBar`, `SbDimensionScoreRow`, `SbSnapshotRegionCard`, `SbMethodologyCaveatsCard` and formatters (`pulse_heatmap_formatters.dart`); bundled human-readable region names in pure-Dart `lib/domain/pulse/pulse_regions.dart` with code fallback.
- **Presentation rules:** ranked regional grid/list (no map package); `L1`–`L5` ramp derived from existing Slate Kinetic tokens (neutral slate → ocean/shield blue → ember peak) paired with dot/crosshatch pattern, `L#`, level name, and rounded numeric counts (never color alone); quintile buckets of `writings_rounded` within the current response; `FontFeature.tabularFigures()` on counts/scores/bands/ranks; `SbTrendBars` switches to numeric list/grid at narrow width or `>= 1.75x` text scale; decorative band/pattern painters excluded from semantics.
- **Invariants:** Persistent **Approximate location & privacy** legend in every state (IP-derived approximate region, VPN/proxy skew, 20+ distinct contributors, nearest-5 rounding, no raw IP stored/logged); exact suppressed copy `Not enough contributors yet in this region` (never render `0`); country remainder labeled `Other areas in <country name>` when that country's regions are also shown; mixed suppression renders cells + neutral exact-copy banner; no persisted heatmap/index cache (offline shows truthful Retry placeholder, methodology renders bundled `v1` method + caveats offline); unknown future `weights_version` displayed verbatim; methodology always shows named dimensions, confidence bands, and non-diagnostic caveats; no individual/sub-threshold scores.
