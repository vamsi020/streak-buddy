# System Delta — 004-social-pulse-global-heatmap-topic-trends-wellbeing-index

> **Posture:** Curated Layer 2 proposal grounded in the active **Slate Kinetic** design system (`.open-factory/domains/design-system.md`, `.open-factory/design/slate-kinetic-tokens.json`, and `lib/core/theme/`). Every new component, token alias, and convention below is a **proposed reuse-or-deviation delta with rationale** — not a locked visual decision — to be promoted into `.open-factory/domains/design-system.md` only after user visual approval and H5/H7 implementation.

## Profile alignment

- **Living profile:** `.open-factory/domains/design-system.md` (`status: active`), canonical tokens `.open-factory/design/slate-kinetic-tokens.json` (**Slate Kinetic v1.0.0**, Light & Dark).
- **Framework:** Flutter (Dart), Material 3 (`ThemeData(useMaterial3: true)`), `package:material_ui/material_ui.dart`, Riverpod (`flutter_riverpod`), GoRouter (`go_router`), Drift SQLite (read-only for this spec).
- **Visual direction:** Retain **Slate Kinetic** (Light & Dark) without redesign: flat cards (`elevation: 0`), `1dp` hairline borders (`borderHairline`), `18dp` card radius (`radii.card`), `14dp` control radius (`radii.control`), `999dp` pills (`radii.pill`), `4dp` spacing grid, tabular numerals (`AppTheme.tabularFigures`) on counts/scores/ranks, monospace (`AppTheme.codeMono`) on timestamps/versions/canonical IDs.
- **Zero raw literals:** No hardcoded hex colors or arbitrary spacing literals inside `lib/features/pulse/presentation/`. Use `context.sbColors`, `context.sbSpacing`, `context.sbRadii`, `context.sbDuration(...)`, `Theme.of(context)` text styles, and existing `habitAccents`/`status*` palettes. The proposed heat ramp below is derived from existing tokens only.
- **Navigation & guard:** Add to `lib/core/router/app_router.dart` behind the existing Device-Loss Disclosure redirect guard (`identity_profile.disclosure_acknowledged_at != NULL`):
  - `/pulse/heatmap` (`AppRoutes.pulseHeatmap`) — Global Heatmap
  - `/pulse/heatmap/:topicId` (`AppRoutes.pulseHeatmapTopic`) — Topic Drill-Down
  - `/pulse/methodology` (`AppRoutes.pulseMethodology`) — Wellbeing Index & Methodology
  - **Entry point:** a `Collective pulse` card on `/pulse` (`PulseQuestionsScreen`, below the weekly quota card) with `Heatmap` and `Methodology` buttons; no dead placeholders.
- **No new packages / schema:** No map package, no chart package, and no Drift schema change. Heatmap/index data are fetched on demand and never persisted; topic labels come from the existing bundled/cached `pulse_topics` catalog. `lib/domain/pulse/pulse_index.dart` mirrors the `v1` method for offline methodology rendering and validates/normalizes weights and confidence bands.
- **Auth/offline nuance (unresolved product note):** `get-pulse-heatmap` is `verify_jwt = true` and index snapshots are PostgREST SELECT for `authenticated`. `local_only` users without a Supabase session cannot load heatmap/index data; the proposed UI maps this to the same calm unavailable/offline card with `Retry` (and bundled method content on `/pulse/methodology`). Whether `/pulse/heatmap` should instead require/initiate cloud connection is tracked in `README.md` as an unresolved product decision.

## Tokens

All existing tokens from `.open-factory/design/slate-kinetic-tokens.json` and `lib/core/theme/streak_buddy_tokens.dart` are **reused verbatim**. **No new brand/accent hex colors are required.**

| Semantic Role | Existing Source Token | Usage in Slice 4 | Notes |
| --- | --- | --- | --- |
| Canvas & Cards | `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.surfaceSubtle`/`elevated`, `colors.borderHairline` | Cards, ranked cells, legend, methodology cards, skeleton blocks | Preserves airy elevated-slate (Dark) / crisp off-white (Light). |
| Primary action & ember peak | `colors.brandPrimary` / `colors.brandOnPrimary` | `Retry`, `Heatmap` CTA, score marker, `L5` tile fill | Light `#161920` on `#E85426` 4.80:1; Dark `#161920` on `#FF6B3D` 6.22:1. |
| Ocean / shield mid & high | `colors.shield` (`habitAccents['ocean'].accent`), `colors.shieldSoft`, `colors.shieldBorder`, `habitAccents['ocean'].onContainer`, `habitAccents['ocean'].onAccent` | Heat ramp L2–L4, trend bars, confidence bands, badge accent, `k ≥ 20` pill | Light `shield` `#0E7AA8`, dark `shield` `#4CC3F7`; all ramp pairs >= 4.5:1. |
| Privacy assurance | `colors.statusProtected` / `colors.statusActive` palettes | Privacy legend lock icon, no-cache pills, k pill, offline/retry states | Calm, never alarmist red for informational privacy. |
| Warning / offline | `colors.warning`, `colors.warningContainer`, `colors.onWarningContainer` | Offline/error icon circle, bundled-method offline card | Offline is a calm state, not a destructive error. |
| Error (true failures) | `colors.error`, `colors.errorContainer`, `colors.onErrorContainer` | `SbErrorBanner` recovery when a request fails | Live-region announcement + Retry. |
| Text | `colors.textPrimary`, `colors.textSecondary` | All body, meta, labels, caveats, legend rows | **Never** use `textMuted` for essential text: `#858E9E` on white is 3.30:1 and `#6E7787` on `#1E222B` is 3.53:1. |
| Tabular figures / mono | `AppTheme.tabularFigures`, `AppTheme.codeMono` | Counts, scores, bands, ranks, `L#` codes, timestamps, `weights_version`, canonical topic ID fallback | Eliminates jitter; makes numbers unambiguous. |
| Spacing / radii / touch | `spacing.xs..xxxl`, `spacing.touchMin` (`48`), `radii.card` (`18`), `radii.control` (`14`), `radii.pill` (`999`), `radii.iconBox` (`12`) | Cards, buttons, pills, level tiles, 48dp targets | Zero arbitrary spacing literals. |

### Proposed heat ramp tokens (proposed derived `StreakBuddyHeatRamp` / `heatRamp` palette — provisional)

Derived 1:1 from existing Slate Kinetic tokens (no new raw hex values). Each level pairs fill + foreground + border with a **pattern family** and **numeric `L#` + level name** so intensity is never conveyed by color alone. Proposed as a `ThemeExtension` or a palette attached to `StreakBuddyColors`; promote only when approved/delivered.

| Level | Label | Light fill | Light foreground | Light border | Dark fill | Dark foreground | Dark border | Pattern family (for `SbHeatLevelBadge` / scale) | Min contrast (Light / Dark) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `L1` | Low | `surfaceSubtle` `#EFF1F5` | `textPrimary` `#161920` | `borderHairline` `#E2E6EC` (swatch outline `borderStrong` `#858E9E`) | `surfaceSubtle` `#262B37` | `textPrimary` `#F3F4F6` | `borderHairline` `#313746` | Sparse dots (2-dot density) | 15.55 / 12.87 |
| `L2` | Light | `shieldSoft` `#EAF6FC` | `habitAccents['ocean'].onContainer` `#085475` | `shieldBorder` `#BDE0F0` | `shieldSoft` `#162936` | `textPrimary` `#F3F4F6` | `shieldBorder` `#274B63` | Low dots (4-dot density) | 7.53 / 13.59 |
| `L3` | Moderate | `shieldBorder` `#BDE0F0` | `textPrimary` `#161920` | `shield` `#0E7AA8` | `shieldBorder` `#274B63` | `textPrimary` `#F3F4F6` | `shield` `#4CC3F7` | Diagonal/medium dots (6-dot density) | 12.63 / 8.40 |
| `L4` | High | `shield` `#0E7AA8` | `habitAccents['ocean'].onAccent` `#FFFFFF` | `shield` `#0E7AA8` | `shield` `#4CC3F7` | `habitAccents['ocean'].onAccent` `#161920` | `shield` `#4CC3F7` | Dense crosshatch (8-dot density) | 4.81 / 8.76 |
| `L5` | Peak | `brandPrimary` `#E85426` | `brandOnPrimary` `#161920` | `brandPrimary` `#E85426` | `brandPrimary` `#FF6B3D` | `brandOnPrimary` `#161920` | `brandPrimary` `#FF6B3D` | Densest crosshatch (10-dot density) | 4.80 / 6.22 |

- **Intent mapping:** neutral slate (`L1`) → ocean/shield blue (`L2`–`L4`) → ember intensity (`L5`), per spec 004 Layer 2.
- **Level bucketing (proposed):** UI assigns `L1`–`L5` from the rounded `writings_rounded` value relative to the current response (quintile buckets; collapse when fewer than 5 distinct values). Exact numeric counts are always rendered on the cell; the legend caption says *“Higher = more rounded writings”*. This bucketing is a presentation proposal only and does not alter server contracts.
- **Pattern implementation:** a lightweight `CustomPainter`/overlay drawing 2/4/6/8/10-dot density inside the tile/scale swatch; no new assets or dependencies. Pattern is redundant with `L#` text + counts; tests must verify legibility in grayscale.
- **No new raw hex:** all heat colors are aliases of existing theme tokens; a future `StreakBuddyHeatRamp` should resolve from the same `StreakBuddyColors` instance in Light and Dark.

## Components

| Component | Location | Reuse vs. Proposed Delta | Rationale |
| --- | --- | --- | --- |
| `SbSurfaceCard` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Ranked cells, topic header, trend card, top-region rows, methodology cards. |
| `SbInfoBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Neutral companion suppression notice when other-region cells exist; offline/unavailable notice on methodology. |
| `SbErrorBanner` | `lib/core/theme/widgets/sb_primitives.dart` | **Reuse** | Request failures with `Retry` and `liveRegion: true`; error palette reserved for true failures. |
| M3 `SegmentedButton` | Flutter Material 3 | **Reuse** | `7d` / `30d` / `All` selector; `segmentedButtonTheme` already enforces `>= 48dp`. |
| M3 `FilledButton` / `OutlinedButton` | Flutter Material 3 | **Reuse** | `Retry`, `Try All time`, entry-card `Heatmap` / `Methodology`. |
| **`SbHeatLevelBadge`** | `lib/features/pulse/presentation/widgets/` | **Proposed new widget** | Compact level tile rendering ramp fill/border + `L#` + level name + pattern; uses `minWidth/minHeight: 48` (not fixed height) so it grows unclipped at `2.0x`. |
| **`SbHeatScaleLegend`** | same | **Proposed new widget** | 5-swatch sequential scale + pattern + caption *“Higher = more rounded writings”*; exposes semantic labels per swatch and is non-interactive. |
| **`SbPrivacyLegendCard`** | same | **Proposed new widget** | Persistent **Approximate location & privacy** card (IP-derived, VPN/proxy skew, `20+` contributors, nearest-5 rounding, no raw IP stored/logged). Pinned footer on compact/medium, sticky rail on wide; reused on heatmap + drill-down in every state. |
| **`SbHeatmapCellCard`** | same | **Proposed new widget** | Ranked regional cell: rank, `SbHeatLevelBadge`, region label, topic/remainder descriptor, rounded counts, chevron; merged semantics; remainder label **“Other areas in `<country>`”**. |
| **`SbEmptySuppressionCard`** | same | **Proposed new widget** | Suppressed/empty state using the exact string **“Not enough contributors yet in this region”**, `20+` badge (never `0`), explanation, `Try All time`, footnote. Used on heatmap + drill-down. |
| **`SbOfflineErrorCard`** | same | **Proposed new widget** | Calm offline/unavailable/error placeholder with `Retry`, explicit no-cached-data copy, optional `No cached snapshot on this device` pill; covers offline, error, and auth-unavailable variants. |
| **`SbTrendBars`** | same | **Proposed new widget** | Up to 12 complete ISO-week bars with numeric value labels + week labels; at `2.0x`/narrow width switches to a 2-column numeric list/grid fallback; no chart dependency. |
| **`SbTopRegionRow`** | same | **Proposed new widget** | Informational top-region row with `SbHeatLevelBadge`, region/remainder name, rounded contributor/writing counts; no dead chevron. |
| **`SbConfidenceBandBar`** | same | **Proposed new widget** | 0–100 track, band segment, score marker; decorative (`ExcludeSemantics`) because the numeric score + `95% band low–high` text carries meaning. |
| **`SbDimensionScoreRow`** | same | **Proposed new widget** | Dimension name + nearest-5 score + `95% band` text + `SbConfidenceBandBar`; one merged semantic label per row; stretches/wraps at `2.0x`. |
| **`SbSnapshotRegionCard`** | same | **Proposed new widget** | Region header (`GLOBAL`/country + rounded contributors) + four `SbDimensionScoreRow`s; only `k >= 20` rows exist. |
| **`SbMethodologyCaveatsCard`** | same | **Proposed new widget** | Non-diagnostic caveat container reused online and in bundled-offline methodology rendering. |
| **`SbWeightsVersionPill`** | same | **Proposed new widget** | Displays published `weights_version` (e.g. `Weights v1`) without hard-coding; semantic label *“Published weights version v1.”* |
| **`SbPulseCollectiveEntryCard`** | same | **Proposed new widget** | `Collective pulse` card on `/pulse` (below quota) with `Heatmap` and `Methodology` CTAs and `20+ distinct contributors · rounded to 5` privacy subline. |

## Accessibility

- **Text scaling (`2.0x`):** Mockups show 1.0x geometry (phone frames `390x900`, heat tile `48x48`, cell `78dp`). Flutter implementation must use `ConstrainedBox(minWidth/minHeight)` and intrinsic/wrapped rows instead of fixed heights; cards, tiles, legend rows, trend labels, and band rows reflow/expand without clipping. `SbTrendBars` switches to its numeric list/grid fallback when labels cannot fit. Pinned legend may grow and remains scroll-reachable.
- **Touch targets:** Every interactive control (`7d`/`30d`/`All`, back, `Methodology`, cells, `Heatmap`/`Methodology` entry buttons, `Retry`, `Try All time`) enforces `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`). Adjacent controls separated by `>= spacing.sm`.
- **Light / Dark contrast:** Verified WCAG AA `>= 4.5:1` normal text and `>= 3:1` UI borders/focus rules across both themes (see token table above). Essential text uses `textPrimary`/`textSecondary`; `textMuted` is avoided for labels/legends/caveats. Intensity, suppression, offline, and status never rely on color alone.
- **Non-color encodings:** Heat levels use fill + border + pattern dots + `L#` code + level name + numeric counts; trend uses numeric labels; confidence bands use numeric `95% band low–high` plus bar/marker; suppressed state uses exact text + `20+` badge (never `0`); offline/error uses icon + text.
- **Semantics:** Headers (`Semantics(header: true)`), merged cell/row labels, `liveRegion` on state/loading/error transitions, selected state on window segments, descriptive legend swatches; decorative patterns/bars excluded where text duplicates the meaning.
- **Responsive breakpoints:** Compact `<600dp` single column + pinned legend; Medium `600..839dp` centered `maxWidth: 720–760dp` (2-column grid when room); Wide `>=840dp` centered `maxWidth: 1040dp` (main + sticky privacy rail / two-column methodology). Orientation and SafeArea respected.
- **Reduced motion:** Skeleton shimmer and state transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; static skeletons and immediate final bars/bands render when reduced motion is on.
- **No cached-data fabrication:** Heatmap/drill-down offline states and methodology snapshot-offline states never display cached counts/scores or a fake “last updated” timestamp; methodology offline renders the bundled `v1` method mirror + caveats only.
- **Privacy copy invariants:** Exact copy **“Not enough contributors yet in this region”**; country remainder **“Other areas in `<country>`”**; privacy legend facts always visible on heatmap/drill-down; non-diagnostic caveats always present on methodology; no raw IP or unrounded counts anywhere in UI or semantics unless supplied rounded by the server.

## Living profile updates

Once the Penpot boards are approved by the user and H5/H7 ship, promote into `.open-factory/domains/design-system.md`:

1. **Slice 4 Penpot page/boards:**
   - File `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)` (`f4457407-fc3d-80df-8009-2cdee57ea5db`).
   - Boards:
     - `Slate Kinetic Slice 4 — Global Heatmap (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce08125fc8c`)
     - `Slate Kinetic Slice 4 — Heatmap States: Offline, Error & Loading (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce091a829e3`)
     - `Slate Kinetic Slice 4 — Topic Drill-Down (Dark & Light)` (`f4457407-fc3d-80df-8009-2cdfd6df4c51`)
     - `Slate Kinetic Slice 4 — Drill-Down Offline & Pulse Entry (Dark & Light)` (`f4457407-fc3d-80df-8009-2cdffecf7ef5`)
     - `Slate Kinetic Slice 4 — Wellbeing Index & Methodology (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce02dab2d6e`)
     - `Slate Kinetic Slice 4 — Methodology Offline & Drill-Down Loading (Dark & Light)` (`f4457407-fc3d-80df-8009-2ce0e750bb4b`)
   - Exports under `.open-factory/design/004-social-pulse-global-heatmap-topic-trends-wellbeing-index/prototype/exports/`.
2. **Routes:** Add `/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology` to `## Contracts` → Navigation (all behind Device-Loss Disclosure guard).
3. **Components:** Add `SbHeatLevelBadge`, `SbHeatScaleLegend`, `SbPrivacyLegendCard`, `SbHeatmapCellCard`, `SbEmptySuppressionCard`, `SbOfflineErrorCard`, `SbTrendBars`, `SbTopRegionRow`, `SbConfidenceBandBar`, `SbDimensionScoreRow`, `SbSnapshotRegionCard`, `SbMethodologyCaveatsCard`, `SbWeightsVersionPill`, `SbPulseCollectiveEntryCard` (or the subset actually implemented) to the documented component list.
4. **Heat ramp tokens:** Add the proposed `heatRamp` alias tokens (`L1`–`L5` fill/foreground/border/pattern) and their contrast table; keep them derived from existing tokens (no raw hex).
5. **Invariants to record:**
   - Persistent **Approximate location & privacy** legend on heatmap and drill-down (IP-derived, VPN/proxy skew, `20+` distinct contributors, nearest-5 rounding, no raw IP stored/logged).
   - Exact suppressed copy **“Not enough contributors yet in this region”**, never `0`; country remainder **“Other areas in `<country>`”**.
   - Heatmap/drill-down/wellbeing index have no persisted client cache; offline states are truthful retry placeholders; methodology renders bundled `v1` mirror + caveats offline.
   - Collective Wellbeing Index always shows named dimensions, published `weights_version`, 95% confidence bands, and non-diagnostic caveats; no individual/sub-threshold scores.
6. **Resolve before implementation:** auth/entry behavior for `local_only`/no-JWT users on `/pulse/heatmap` and `/pulse/methodology` snapshots (tracked in `README.md`).
