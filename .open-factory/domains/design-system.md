---
id: design-system
title: Design System & Flutter UI Conventions
status: active
paths: [lib/core/theme/, lib/features/]
updated: 2026-12-26T19:00:16.639Z
---

## Purpose
Governs Streak Buddy's cross-platform Flutter Material 3 visual language ("Focused Momentum"), Light/Dark themes, semantic color/spacing/radii tokens, responsive breakpoints, shared UI primitives, and accessibility invariants across iOS & Android.

## Contracts
- **Framework & Theme Architecture:** Flutter Material 3 (`ThemeData(useMaterial3: true)`) with `ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, and `StreakBuddyRadii` in `lib/core/theme/`.
- **Theme Mode Control:** Supports Light, Dark, and System modes, with an in-app `SegmentedButton` switcher (`System` / `Light` / `Dark`, defaulting to `System`) on `/profile`.
- **Visual Direction ("Focused Momentum"):** Warm off-white (`#FAF9F6`) / charcoal-slate (`#111315`) canvases, flat `16dp` cards with `1dp` hairline borders (`elevation: 0`), Ember Flame (`#D9480F` Light / `#FF7849` Dark) brand primary, platform sans-serif + monospace for cryptographic IDs, and `FontFeature.tabularFigures()` on all streaks, counters, and metrics.
- **Allowlisted Habit Accent Colors (`color_key`):**
  - `ember`: Light `#D9480F` / `#FFF0E6` / `#8C2D04` · Dark `#FF7849` / `#3D1C0E` / `#FFD6C4`
  - `ocean`: Light `#0B6E99` / `#E6F4FA` / `#064461` · Dark `#4DB8E8` / `#0E2C3B` / `#C7ECFC`
  - `forest`: Light `#1E7A4C` / `#E7F6EE` / `#0F4D2E` · Dark `#4CC988` / `#0F2E1E` / `#C8F2DC`
  - `sunset`: Light `#B45309` / `#FEF3C7` / `#78350F` · Dark `#F5A623` / `#382508` / `#FDE68A`
  - `violet`: Light `#6D28D9` / `#F3E8FF` / `#4C1D95` · Dark `#A78BFA` / `#261842` / `#E9D5FF`
  - `slate`: Light `#475569` / `#F1F5F9` / `#1E293B` · Dark `#94A3B8` / `#1E293B` / `#E2E8F0`
- **Streak Status Tokens (`StreakStatus` — always icon + text):**
  - `active`: Forest (`#166534` / `#86EFAC`) + `check_circle_rounded` + `"Active"`
  - `atRisk`: Amber (`#92400E` / `#FDE68A`) + `schedule_rounded` + `"At risk"`
  - `protected`: Shield Blue (`#075985` / `#BAE6FD`) + `shield_rounded` + `"Protected"`
  - `broken`: Slate (`#475569` / `#CBD5E1`) + `restart_alt_rounded` + `"Start fresh"`
- **Iconography (`icon_key`):** Rounded Material icons mapped 1:1 to `flame`, `run`, `book`, `water`, `meditate`, `gym`, `code`, `sleep`, `bike`, `walk`, `music`, `journal`.
- **Responsive Breakpoints:** Compact `< 600dp` (single column), Medium `600..839dp` (constrained column / 2-col grid), Wide `>= 840dp` (max-width `960–1040dp` 2-col / master-detail).
- **Navigation:** GoRouter declarative stack with disclosure redirect guard (`/` root, push routes `/habits/new`, `/habits/:id`, `/habits/:id/edit`, `/badges`, `/profile`).

## Invariants
- Every interactive target is `>= 48x48dp` (`MaterialTapTargetSize.padded`).
- WCAG AA contrast (`>= 4.5:1` normal text, `>= 3:1` UI borders) across both Light and Dark themes; status is never conveyed by color alone.
- Layouts remain unclipped at `2.0x` text scaling and respect `SafeArea`, virtual keyboard insets, and `MediaQuery.disableAnimations`.
- Never hardcode raw hex colors or spacing literals inside `lib/features/*/presentation/`; always read from `Theme.of(context)` / `ThemeExtension`s.

## Pitfalls
- Avoid fixed-height habit cards that clip 60-char titles or break at `2.0x` font scale.
- Avoid overlapping the habit card tap target with the trailing one-tap check-in button without `>= 12dp` separation.
- Never render interactive-looking dead buttons for Slice 2 upcoming features.
- In Flutter 3.50+, prefer `package:material_ui/material_ui.dart` over deprecated `package:flutter/material.dart` to keep `flutter analyze` warning-free.
