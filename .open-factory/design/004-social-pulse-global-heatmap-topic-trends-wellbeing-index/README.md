# Design Handoff — 004-social-pulse-global-heatmap-topic-trends-wellbeing-index

> **Status:** `approved` — **Approved by user** (all 6 Light/Dark Slice 4 boards created on `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)`, exported as board-scoped PNGs, visually inspected by designer and Orchestrator, and approved by the user for H5/H7b Flutter UI implementation). Product defaults confirmed by user: calm cloud-unavailable state for local-only/no-JWT users with bundled `v1` methodology offline; bundled human-readable region/subdivision display-name map (fallback to ISO code); ranked grid (no map package); quintile `L1`–`L5` presentation buckets; drill-down top-regions follow the selected window; `Collective pulse` entry card below the quota card on `/pulse`; mixed suppression renders cells + neutral exact-copy banner; unknown future `weights_version` shown verbatim without relabeling.
> **Tier chosen:** `handoff` — required by Spec `004-social-pulse-global-heatmap-topic-trends-wellbeing-index` (GitHub Issue #15) because Slice 4 adds three new aggregate read-side surfaces (`/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology`), a new persistent privacy legend, a colorblind-safe heat ramp, new loading/empty/suppressed/offline/error states, and a new methodology/index reading model.

## Scope

This two-layer UX/UI design handoff covers **H3 — Penpot design handoff: heatmap, drill-down and methodology** (plus the `/pulse` entry point and the confirmed `v1` Collective Wellbeing Index method):

- **Universal UX (Layer 1 — authored first):** [flows.md](flows.md) — actors (`anonymous_cloud`/`claimed` cloud-connected viewer, `local_only`/offline user, cautious reader), journeys in user order (Pulse entry → heatmap → window change → topic drill-down → methodology/index → recovery), suppression/offline/auth recovery paths, exact-copy rules, and state transitions.
- **Layer 2 System Delta:** [system-delta.md](system-delta.md) — proposed reuse-or-deviation deltas grounded in Slate Kinetic v1.0.0, proposed 5-level heat ramp derived from existing tokens (no raw hex), proposed `Sb*` components, 3 new guarded routes + `/pulse` entry card, accessibility baseline, and exact living-profile promotion notes.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/heatmap.md](screens/heatmap.md) — `/pulse/heatmap`: `7d` / `30d` / `All` selector, **ranked regional grid/list** (no map package), colorblind-safe `L1`–`L5` ramp paired with pattern + `L#` + level name + rounded counts, persistent **Approximate Location & Privacy Legend**, exact suppressed copy **“Not enough contributors yet in this region”** (never `0`), loading skeleton, offline/error placeholder with **Retry** and no cached-data claim, `Collective pulse` entry card.
  2. [screens/topic-drilldown.md](screens/topic-drilldown.md) — `/pulse/heatmap/:topicId`: canonical topic label from cached catalog, trend over up to the last 12 complete ISO weeks with numeric labels on every bar (and `2.0x` numeric list fallback), top regions (`k >= 20`, rounded counts), **“Other areas in `<country>`”** remainder labeling, suppressed/empty/offline/error states, persistent privacy legend.
  3. [screens/methodology.md](screens/methodology.md) — `/pulse/methodology`: `GLOBAL` and qualifying-country snapshot rows with score + `95% band low–high` + band bar, named dimensions (`Consistency`, `Connection`, `Expressed strain`, `Agency & hopefulness`), published `weights_version` (`Weights v1`), confidence-band explanation, plain-language non-diagnostic caveats, and offline/unavailable state that keeps the bundled `v1` method mirror + caveats readable while never claiming cached snapshots.

**Resolved interpretation notes:**
- **No client heatmap cache in this spec** (spec open question: `Client heatmap cache: None in this spec`). Although the spec UX bullet mentions “last cached snapshot timestamp or truthful offline placeholder with retry,” the agreed contract resolves this to the **truthful offline placeholder with Retry only**; no cached timestamp or counts are claimed.
- **Out of scope / Non-goals:** writing/classification/quota enforcement (spec 003), opt-in habit groups (spec 005), reflection habit/ritual UI (spec 006), a map package or map visualization, client-side suppression/rounding, individual or sub-threshold region scores, diagnostic/clinical claims, raw aggregate table exposure.

## Penpot source and exports

- **Penpot file:** `streak-app-designs` — file ID `6dc54a08-32ae-8112-8009-288afd111cfa`
- **New page:** `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)` — page ID **`f4457407-fc3d-80df-8009-2cdee57ea5db`**
- **Existing approved Slate Kinetic pages (referenced, not modified):**
  - `Refined - Slate Kinetic` (`9297c3a8-3dfe-8025-8009-290b27f24c65`)
  - `Refined - Slate Kinetic (Slice 1)` (`9297c3a8-3dfe-8025-8009-29b4c138f04a`)
  - `Refined - Slate Kinetic (Slice 2)` (`e186197b-8246-8025-8009-2aa0de5728fd`)
  - `Refined - Slate Kinetic (Slice 3 — Social Pulse Core)` (`f4457407-fc3d-80df-8009-2c54fce012ae`)
- **Boards (all 6 are Light + Dark, 4 phone frames each, 390×900 frames, exported board-scoped — never page-scoped):**
  1. **Board 1 — `Slate Kinetic Slice 4 — Global Heatmap (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2ce08125fc8c`
     - Frames: `1A Heatmap — Populated · 30d (Dark)`, `1B Heatmap — Populated · 30d (Light)`, `1C Heatmap — Suppressed / Empty (Dark)`, `1D Heatmap — Suppressed / Empty (Light)`
     - Export: [prototype/exports/board-1-global-heatmap.png](prototype/exports/board-1-global-heatmap.png)
  2. **Board 2 — `Slate Kinetic Slice 4 — Heatmap States: Offline, Error & Loading (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2ce091a829e3`
     - Frames: `2A Heatmap — Offline / Error (Dark)`, `2B Heatmap — Offline / Error (Light)`, `2C Heatmap — Loading Skeleton (Dark)`, `2D Heatmap — Loading Skeleton (Light)`
     - Export: [prototype/exports/board-2-heatmap-states.png](prototype/exports/board-2-heatmap-states.png)
  3. **Board 3 — `Slate Kinetic Slice 4 — Topic Drill-Down (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cdfd6df4c51`
     - Frames: `3A Topic Drill-Down — Populated · 30d (Dark)`, `3B Topic Drill-Down — Populated · 30d (Light)`, `3C Topic Drill-Down — Suppressed / Empty (Dark)`, `3D Topic Drill-Down — Suppressed / Empty (Light)`
     - Export: [prototype/exports/board-3-topic-drilldown.png](prototype/exports/board-3-topic-drilldown.png)
  4. **Board 4 — `Slate Kinetic Slice 4 — Drill-Down Offline & Pulse Entry (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2cdffecf7ef5`
     - Frames: `4A Topic Drill-Down — Offline / Error (Dark)`, `4B Topic Drill-Down — Offline / Error (Light)`, `4C Pulse Entry Card — /pulse (Dark)`, `4D Pulse Entry Card — /pulse (Light)`
     - Export: [prototype/exports/board-4-drilldown-offline-and-pulse-entry.png](prototype/exports/board-4-drilldown-offline-and-pulse-entry.png)
  5. **Board 5 — `Slate Kinetic Slice 4 — Wellbeing Index & Methodology (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2ce02dab2d6e`
     - Frames: `5A Wellbeing Index — Snapshot & Bands (Dark)`, `5B Wellbeing Index — Snapshot & Bands (Light)`, `5C Methodology — Dimensions & Caveats (Dark)`, `5D Methodology — Dimensions & Caveats (Light)`
     - Export: [prototype/exports/board-5-wellbeing-index-and-methodology.png](prototype/exports/board-5-wellbeing-index-and-methodology.png)
  6. **Board 6 — `Slate Kinetic Slice 4 — Methodology Offline & Drill-Down Loading (Dark & Light)`** — ID `f4457407-fc3d-80df-8009-2ce0e750bb4b`
     - Frames: `6A Methodology — Offline / Unavailable (Dark)`, `6B Methodology — Offline / Unavailable (Light)`, `6C Topic Drill-Down — Loading Skeleton (Dark)`, `6D Topic Drill-Down — Loading Skeleton (Light)`
     - Export: [prototype/exports/board-6-methodology-offline-and-drilldown-loading.png](prototype/exports/board-6-methodology-offline-and-drilldown-loading.png)

**Visual inspection performed (board-scoped PNGs, never page):** all 6 boards were exported individually and visually inspected for clipping, overlap, missing glyphs, token fidelity, and exact copy. Polish fixes applied during inspection: (1) stronger `borderStrong` outline on the Light `L1` pattern swatch so the ramp key stays visible on the light canvas; (2) replaced the offline glyph with a clean circle-slash icon; (3) fixed Board 5 footnote spacing so `Scores 0–100 · rounded to 5 · 95% band, min 5 points` and `Weights version v1 · not a diagnosis or clinical advice` no longer overlap; (4) aligned the methodology offline copy with the spec’s bundled pure-Dart `v1` method mirror (`v1` dimensions + caveats render offline; snapshots require connection; `No cached snapshots on this device`).

**Approved design system & token source:**
- **Living design system profile:** `.open-factory/domains/design-system.md` (status `active`, `status: active`, **not modified** in this handoff).
- **Canonical token handoff:** `.open-factory/design/slate-kinetic-tokens.json` (**Slate Kinetic v1.0.0**, Light & Dark) + `lib/core/theme/streak_buddy_tokens.dart` (`ThemeExtension<StreakBuddyColors>`, `StreakBuddySpacing`, `StreakBuddyRadii`).

## Platforms

- **Primary:** Native Mobile — Flutter (Dart) targeting **iOS & Android**, Material 3 (`ThemeData(useMaterial3: true)`, `package:material_ui/material_ui.dart`), Light / Dark / System themes.
- **Routes (all behind the existing Device-Loss Disclosure guard):** `/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology`; entry card on `/pulse` (`PulseQuestionsScreen`). No new packages, no Drift schema change.
- **Responsive breakpoints:**
  - **Compact (`< 600dp`):** single-column ranked list; pinned persistent privacy legend above `SafeArea.bottom`; `SafeArea` respected; skeleton cards; no virtual keyboard on these screens.
  - **Medium (`600..839dp`):** centered `maxWidth: 720–760dp`; 2-column ranked grid / snapshot cards when room; legend pinned footer.
  - **Wide (`>= 840dp`):** centered `maxWidth: 1040dp`; main content column + sticky right rail carrying the privacy legend (or two-column methodology).
- **Accessibility baseline:** `>= 48x48dp` targets (`spacing.touchMin` / `MaterialTapTargetSize.padded`), WCAG AA `>= 4.5:1` normal text and `>= 3:1` borders/focus in Light & Dark, icon/text/numeric/pattern redundancy (never color alone), `FontFeature.tabularFigures()` on all counts/scores/ranks, unclipped at `TextScaler.linear(2.0)` (including `SbTrendBars` numeric-list fallback), `MediaQuery.disableAnimationsOf` respected, `Semantics(header: true)` and `liveRegion: true` on transitions, orientation and SafeArea aware, long localized labels wrap.
- **Exact-copy invariants:** **“Not enough contributors yet in this region”** (never `0`); **“Other areas in `<country>`”** for country remainder; persistent legend facts (IP-derived approximate location, VPN/proxy skew, `20+` distinct contributors, nearest-5 rounding, no raw IP stored/logged); methodology caveats (self-selected sample, not prevalence, not diagnosis/clinical advice, no individual or small-region scores).

## Tool fallbacks

- **Penpot MCP:** Connected to `streak-app-designs` (`6dc54a08-32ae-8112-8009-288afd111cfa`). The new page `Refined - Slate Kinetic (Slice 4 — Global Heatmap & Methodology)` was built via the Penpot plugin API; all 6 boards were exported with board-scoped `export_shape` calls and inspected from the exported PNGs. No page-scoped export was used (page export returns a clipped/blank corner in this file).
- **Browser / mobile emulator verification:** Not run in this read-only design session. WCAG AA contrast ratios were verified mathematically from the Light/Dark token values used in the boards; `2.0x` text scaling, keyboard insets, TalkBack/VoiceOver traversal, and real device rendering must be verified in Flutter widget tests during H5/H7. This is a known degraded-assurance note, not a blocker for the text-first handoff.
- **No raster/illustration dependencies:** All board visuals are native Penpot shapes/vectors and system fonts (`Space Grotesk`, `DM Sans`, `Space Mono`), which were confirmed available in the connected Penpot file. No prototype HTML/JS was added.

## Living profile updates

`.open-factory/domains/design-system.md` is intentionally **left untouched** in this design-only task. When the user approves the boards and H5/H7 implement them, promote the exact entries listed in [system-delta.md](system-delta.md) → `## Living profile updates`:

1. Add Slice 4 page (`f4457407-fc3d-80df-8009-2cdee57ea5db`) and the 6 board IDs above.
2. Add routes `/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology` to `## Contracts` → Navigation.
3. Add the implemented `Sb*` components (`SbHeatLevelBadge`, `SbHeatScaleLegend`, `SbPrivacyLegendCard`, `SbHeatmapCellCard`, `SbEmptySuppressionCard`, `SbOfflineErrorCard`, `SbTrendBars`, `SbTopRegionRow`, `SbConfidenceBandBar`, `SbDimensionScoreRow`, `SbSnapshotRegionCard`, `SbMethodologyCaveatsCard`, `SbWeightsVersionPill`, `SbPulseCollectiveEntryCard` — subset as built).
4. Add the derived `heatRamp` (`L1`–`L5`) token aliases, pattern families, and contrast table (no raw hex; derived from existing tokens).
5. Record invariants: persistent privacy legend + exact suppressed copy + remainder labeling; no persisted heatmap/index cache; methodology bundled `v1` mirror offline; non-diagnostic index caveats; no individual/sub-threshold scores.

## Product and technical decisions confirmed before implementation

1. **Auth for `local_only` / no-JWT users:** Confirmed — keep the calm cloud-unavailable/offline card with `Retry` on `/pulse/heatmap` and `/pulse/heatmap/:topicId`; `/pulse/methodology` renders the bundled `v1` method mirror + non-diagnostic caveats offline and shows snapshots only when connection/auth is available.
2. **Region display labels:** Confirmed — add a bundled human-readable country/subdivision display-name map (with ISO code fallback), used for region labels and the **"Other areas in `<country>`"** remainder label.
3. **Heat-level bucketing rule:** Confirmed — presentation-only quintile buckets of `writings_rounded` within the current response (`L1`–`L5`), collapsed when fewer than 5 distinct values, always paired with `L#`, level name, pattern, and numeric counts.
4. **Drill-down window semantics:** Confirmed — `/pulse/heatmap/:topicId` follows the selected heatmap window (passed via query parameter, default `30d`); trend remains the last up to 12 complete ISO weeks and top regions use the selected window.
5. **Pulse entry card placement:** Confirmed — `Collective pulse` card directly below the Weekly Quota card on `/pulse` (`PulseQuestionsScreen`) with `Heatmap` and `Methodology` CTAs; no hub restructure in this spec.
6. **Companion suppression notice:** Confirmed — when `suppressed_notice` is true while other-region cells exist, render the cells plus a neutral `SbInfoBanner` with exact copy **"Not enough contributors yet in this region"** (never a `0` row).
7. **Unknown/future `weights_version`:** Confirmed — display the snapshot's exact `weights_version` verbatim; do not relabel it as `v1`; render known dimension rows with the snapshot values/bands.
