# System Delta — 003-social-pulse-anonymous-reflections-global-heatmap-habit-grou

> **Posture:** Curated Layer 2 proposal grounded in the active **Slate Kinetic** design system (`.open-factory/domains/design-system.md`, `.open-factory/design/slate-kinetic-tokens.json`, and `lib/core/theme/`). Every new component and convention below is a **proposed reuse-or-deviation delta with rationale** — not a locked visual decision — to be promoted into `.open-factory/domains/design-system.md` only after Penpot visual approval and `S11` / `S12` implementation.

## Profile alignment
- **Living profile:** `.open-factory/domains/design-system.md` (`status: active`, paths: `lib/core/theme/`, `lib/features/`).
- **Framework:** Flutter (Dart), Material 3 (`ThemeData(useMaterial3: true)`), `package:material_ui/material_ui.dart`, Riverpod (`flutter_riverpod`), GoRouter (`go_router`).
- **Visual Direction:** Retain **Slate Kinetic** (Light & Dark) without redesign. Flat cards (`elevation: 0`), `1dp` hairline borders (`borderHairline`), `18dp` card radius (`radii.card`), `14dp` control/input radius (`radii.control`), `24dp` bottom sheet top radius (`radii.sheetTop`), `4dp` spacing grid, tabular numerals (`AppTheme.tabularFigures`) on quota and character counters, monospace (`AppTheme.codeMono`) on formatted recovery codes and helpline phone numbers.
- **Zero raw literals:** No hardcoded hex color literals or arbitrary spacing literals inside `lib/features/pulse/presentation/`. Read exclusively from `context.sbColors`, `context.sbSpacing`, `context.sbRadii`, `context.sbDuration(...)`, and `Theme.of(context)`.
- **Navigation & Guard:** All new `/pulse*` routes are added to `lib/core/router/app_router.dart` behind the existing Device-Loss Disclosure guard (`identity_profile.disclosure_acknowledged_at != NULL`).
  - `/pulse` (entry / My Writings hub)
  - `/pulse/questions` (`screens/question-browser.md`)
  - `/pulse/write` (`screens/writing-editor.md`, create mode, optional `?questionId=<id>`)
  - `/pulse/writings` (`screens/my-writings.md`)
  - `/pulse/writings/:id` (`screens/writing-editor.md`, extend/edit mode)
  - `/pulse/recovery` (`screens/recovery-and-crisis.md`, setup / unlock / key-conflict re-encrypt)

## Tokens

All existing tokens from `.open-factory/design/slate-kinetic-tokens.json` and `lib/core/theme/streak_buddy_tokens.dart` are **reused verbatim**. **No new brand or accent hex colors are required.**

| Semantic Role | Existing Source Token | Usage in Social Pulse Core | Contrast / Rationale |
| --- | --- | --- | --- |
| Canvas & Cards | `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.borderHairline` | Question cards, writing cards, editor surface, recovery box, helpline rows | Preserves airy, lifted-slate (Dark) and crisp off-white (Light) character. |
| Subtle well | `colors.surfaceSubtle` | Recovery code display box, locked placeholder rows, disabled creation card, privacy note | Quiet non-alarming container. |
| Primary action | `colors.brandPrimary` / `colors.brandOnPrimary` | `Free write`, `Save`, `Unlock writings`, `Save recovery setup` | Existing Ember accent (`>= 4.5:1` contrast). |
| Privacy assurance & `Synced` | `colors.statusActive.foreground` / `colors.statusActive.container` | `"Only you can ever read this"` badge, `Synced` chip, recovery active banner | Verified WCAG AA `>= 4.5:1` in Light (`#0D5C40` on `#EAF7F2`) and Dark (`#34D399` on `#132B24`). |
| Quota progress & `Pending` | `colors.statusProtected.foreground` / `colors.statusProtected.container` | Weekly quota segment fill, `Pending` sync chip, key-conflict info banner | Calm sky/ocean tone — never mistaken for an error. |
| Quota `3 / 3` & `Local` | `colors.textSecondary` on `colors.surfaceSubtle` | `Local` sync chip, `3 / 3` disabled explainer (`SbInfoBanner` neutral variant) | Reaching 3/3 or being offline is a normal boundary, not a failure. |
| `Needs attention` | `colors.warning` / `colors.onWarningContainer` / `colors.warningContainer` | Per-row sync `error` retry badge, permanent-loss disclosure before setup | Draws thoughtful attention without alarmist red. |
| Delete confirmation | `colors.error` / `colors.errorContainer` / `colors.onErrorContainer` | Destructive `Delete writing` action inside **Delete Confirmation Sheet** only | Strictly reserved for irreversible deletion; **never** used on Crisis Support Sheet. |
| **Private Crisis Support Sheet** | `colors.surfaceCard`, `colors.statusProtected.container` / `colors.statusProtected.foreground` | Calm non-judgmental header and helpline action cards | Explicitly **no** `colors.error` / red banners per spec invariant. |
| Typography | `AppTheme.tabularFigures`, `AppTheme.codeMono` | Quota counter (`2 / 3`), character counter (`1,240 / 10,000`), formatted recovery code, helpline numbers | Eliminates layout jitter on live updates and makes recovery codes unambiguous. |
| Spacing & Radii | `spacing.xs..xxxl`, `spacing.touchMin` (`48`), `spacing.fabClearance` (`88`), `radii.card` (`18`), `radii.control` (`14`), `radii.pill` (`999`), `radii.sheetTop` (`24`) | Consistent card/control geometry and `>= 48dp` targets across all screens | Zero magic spacing literals. |

## Components

| Component | Location | Reuse vs. Proposed Delta | Rationale |
| --- | --- | --- | --- |
| `SbSurfaceCard` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Flat `18dp` hairline cards for questions, writings, editor header, recovery code box, and helpline rows. |
| `SbInfoBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Calm informational banners for `3 / 3` quota explainer, locked state, key-conflict hold, recovery active confirmation, and crisis sheet privacy note. |
| `SbErrorBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Local DB read errors, editor save errors, and wrong recovery secret feedback (`liveRegion: true`). |
| `SbConfirmationSheet` | `lib/core/theme/widgets/sb_cloud_widgets.dart` | **Reuse** | **Delete Confirmation Sheet** (`radii.sheetTop: 24dp`, `SafeArea`, scrollable for `2.0x` scale, `>= spacing.md` gap between `Keep writing` and `Delete writing`). |
| `SbSyncStatusRow` | `lib/core/theme/widgets/sb_cloud_widgets.dart` | **Reuse (recipe / compact pill)** | Reuses icon + text + semantic palette rules for `Local`, `Pending`, `Synced`, and `Needs attention` writing chips. |
| `SegmentedButton` | Flutter M3 | **Reuse** | Matches `/profile` Appearance switcher for `Recovery code` vs `Passphrase`. |
| **`SbPulseQuotaCard`** | `lib/features/pulse/presentation/widgets/` | **Proposed new widget** | Displays `0 / 3` .. `3 / 3 used this week` (tabular numerals), 3-segment indicator, helper copy (*"Unlimited edits · Deleting a writing this week refills a slot"*), and optional `"Extend an existing writing"` CTA when full. Supports full & compact variants. |
| **`SbPrivacyBadge`** | `lib/features/pulse/presentation/widgets/` | **Proposed new widget** | Compact lock-icon + `"Only you can ever read this"` pill (`radii.pill`) using `statusActive` palette for the editor header. |
| **`SbPulseWritingCard`** | `lib/features/pulse/presentation/widgets/` | **Proposed new widget** | Renders an author-only writing row in both **unlocked** (question/free label, 2-line preview, date, sync chip) and **locked** (lock icon + `"Encrypted writing"`, date, sync chip — **zero ciphertext**) modes. |
| **`SbCrisisSupportSheet`** | `lib/features/pulse/presentation/widgets/` | **Proposed new widget** | Calm, non-judgmental modal sheet (`radii.sheetTop: 24dp`, `SafeArea`, scrollable) rendering `PulseHelplineResource` entries (`IN`/`US`/`GB`/`CA`/`AU`/`GLOBAL`) with `>= 48dp` **Call**, **Copy**, and **Visit** actions and explicit privacy reassurance. |

## Accessibility
- **Text scaling (`2.0x`):** Verified design rule — zero fixed-height cards or rigid horizontal `Row`s around long labels; use `Wrap`, `Flexible`, and vertical stacking fallbacks so quota card, filter chips, editor bottom utility bar, writing cards, recovery code box, and helpline buttons stay unclipped at `TextScaler.linear(2.0)`.
- **Touch targets:** Every interactive control (chips, cards, back/delete/save, recovery copy, checkbox, show/hide toggle, Call/Copy/Visit, Close) enforces `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`).
- **Light / Dark contrast:** WCAG AA `>= 4.5:1` for normal text, `>= 3:1` for UI borders and focus rings across both themes. Status is never conveyed by color alone (sync chips, locked state, quota full, and privacy badge all pair icon + text).
- **Disclosure guard:** All `/pulse/*` routes remain behind GoRouter's Device-Loss Disclosure redirect; unacknowledged users cannot reach Pulse screens.
- **Responsive breakpoints:**
  - Compact (`< 600dp`): single-column, `SafeArea` + keyboard inset aware sticky editor utility bar.
  - Medium (`600..839dp`): centered column (`maxWidth: 680dp`) or 2-column question grid.
  - Wide (`>= 840dp`): centered `maxWidth: 1040dp` (2-col grid / master-detail on My Writings) and `maxWidth: 560–720dp` constrained reading/writing/recovery forms.
- **Reduced motion:** Respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`.
- **Online-only crisis honesty:** UI calmly notes in privacy/help copy that automated crisis detection runs strictly server-side when online classification is active (never claims offline scanning).

## Living profile updates
Once Penpot visual boards are created/inspected, user approves this handoff, and `S11` / `S12` ship, promote into `.open-factory/domains/design-system.md`:
1. Add the **Slice 3 — Social Pulse Core** Penpot page & board IDs (file `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 3 — Social Pulse Core)`).
2. Add routes `/pulse`, `/pulse/questions`, `/pulse/write`, `/pulse/writings`, `/pulse/writings/:id`, `/pulse/recovery` to `## Contracts` → Navigation.
3. Add `SbPulseQuotaCard`, `SbPrivacyBadge`, `SbPulseWritingCard`, and `SbCrisisSupportSheet` to the documented component list.
4. Record the online-only crisis support calm UI invariant (no alarmist red banners; never implies anyone else read the writing).
