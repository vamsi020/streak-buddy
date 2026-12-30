# Screen — topic-drilldown

> **Route:** `/pulse/heatmap/:topicId` (behind the existing Device-Loss Disclosure GoRouter guard)
> **Entry points:** tapping any ranked cell on `/pulse/heatmap`; deep link to a canonical or retired (alias-resolved) `topicId`.
> **Behaves offline:** No persisted drill-down cache in this spec — renders a truthful offline placeholder with **Retry**; the topic **label** may come from the bundled/cached catalog, but counts are never shown from cache.

## Purpose

Let a cloud-connected viewer inspect one canonical topic’s collective signal: a **trend over up to the last 12 complete ISO weeks** with explicit numeric labels (never color-only), and a **top regions** list that obeys the same server-enforced `k >= 20` distinct-contributor and nearest-5 rounding rules — while keeping the approximate-location/privacy legend visible. Success means the viewer can read the 12-week shape without relying on color, recognize **“Other areas in `<country>`”** as the country remainder rather than a separate region, open the methodology screen, and return to the heatmap.

## Hierarchy and primary action

1. **Top App Bar:** Back button → `/pulse/heatmap`; title **`Topic trends`** (`Semantics(header: true)`); trailing **`Methodology`** action → `/pulse/methodology`.
2. **Topic Header Card:** canonical topic label from the cached catalog (e.g. **`Mindfulness`**) in a display style; subline *“Canonical topic · last 12 complete ISO weeks”*; `k ≥ 20` pill. If the catalog lacks a label, falls back to the canonical `topicId` in monospace (`AppTheme.codeMono`); if the server resolved a retired alias, show the canonical label, not the retired alias.
3. **12-week Trend Card (primary content):**
   - Title **`Writings trend`**, header meta *“2026 · rounded to 5”* (year derived from the returned `period_key`s, or `Latest 12 weeks · rounded to 5` when spanning a year boundary).
   - Bars for up to the last 12 **complete** UTC ISO weeks in chronological order (e.g. `W41`…`W52`); fewer than 12 bars when the returned `trend[]` is shorter. If `trend[]` contains one week, show one bar with its labels; if empty, use the suppressed/empty state.
   - **Every bar has a numeric value label above it** in tabular figures and a week label below it. Bars use the `shield` accent; the chart is readable without color because values and week labels are textual.
   - Footnote: *“Complete UTC ISO weeks · k ≥ 20 every week”*.
   - **Text-scaling fallback:** at `2.0x` (or when the chart width cannot fit all labels without collision), render the same 12 data points as a 2-column numeric list/grid of `Week · rounded writings` rows (or an accessible data table) instead of squeezing/clipping the bar labels. The numeric labels are always present.
4. **Top Regions Section:** heading **`Top regions`** with meta *“30d · k ≥ 20 · rounded to 5”* (window matches the request; the drill-down request uses the selected window; default `30d`).
   - Each row displays a compact `L#` heat tile, region name, and **rounded counts**: e.g. `Country · ~160 contributors · ~420 writings`.
   - Only `k >= 20` entries returned by the server appear; sub-threshold regions are absent (never `0`).
   - The country remainder row is labeled **“Other areas in `<country>`”** with descriptor `Remainder` when regions of that country are also shown.
   - Rows are informational (no dead button/chevron); they are grouped as a list for semantics.
5. **Persistent Approximate Location & Privacy Legend (pinned):** Same component/copy as `/pulse/heatmap` — IP-derived approximate location, VPN/proxy skew, `20+` distinct contributors, nearest-5 rounding, no raw IP stored/logged. Stays visible in loading, success, empty/suppressed, offline, and error states.
6. **Primary actions:** scroll/read; **`Methodology`** to `/pulse/methodology`; back to `/pulse/heatmap`. Inside suppressed/empty: **`Try All time`**.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scrollable layout; trend card and top-regions list full content width; **privacy legend pinned above `SafeArea.bottom`** and allowed to grow with wrapped text; chart bars fit the content width at normal text scale and switch to the numeric list/grid fallback when labels cannot fit (including `2.0x`).
- **Medium (`600..839dp`):** Centered content (`maxWidth: 720dp`); trend card full width with up to 12 bars; top regions as single-column rows or a 2-column grid when each row keeps `>= 320dp`; legend pinned footer spanning the centered column.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two-column layout — left main column (`~660dp`) with topic header, trend card, and top regions; right sticky rail (`~320dp`) with the persistent privacy legend (and optional scale key). No stranded corners or stretched chart labels.
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** single-pane push stack on phone; tablet uses medium/wide layout; back preserves scroll position on the heatmap list.
  - **Touch targets and gestures:** back, `Methodology`, `Try All time`, `Retry` are `>= 48x48dp`; cells/rows are not presented as tappable unless an action exists; no swipe/drag-only interaction.
  - **Safe areas:** `SafeArea` top/bottom; pinned legend respects the home indicator inset.
  - **Virtual keyboard:** N/A — no text input on this screen.
  - **Orientation:** portrait and landscape reflow; chart keeps bar order and numeric labels; scroll position retained across rotation.
  - **Scroll behavior:** one vertical scroll owner; no nested vertical scroll; the pinned legend never scrolls out of reach; chart internal horizontal scroll is not used for the default chart (fallback to numeric list instead).
  - **Platform navigation:** native back returns `/pulse/heatmap`; `Methodology` pushes `/pulse/methodology`; route is behind the Device-Loss Disclosure redirect guard.
  - **Offline and permissions:** no location permission requested; offline placeholder with **Retry**; no cached counts or cached “last updated” timestamp.
  - **Dynamic type:** unclipped at `TextScaler.linear(2.0)`; numeric labels/tiles wrap or switch to the wide-scale numeric list; long topic labels wrap to at most 2 lines with full label announced.

## States

- **initial:** Route mounts; shows the cached canonical topic label when available, topic header card, skeleton trend bars + skeleton top-region rows, and the persistent privacy legend; starts `get-pulse-heatmap?window=<selected>&topic_id=<canonicalId>`.
- **loading:** Skeleton trend card (bars/line placeholders, no numeric values) and 4 skeleton region rows; caption *“Loading trend…”*; topic header still shows label from cached catalog; legend visible.
- **success:** Trend bars with numeric labels + week labels and the top-regions list render with rounded counts; footnote confirms complete UTC ISO weeks and `k ≥ 20`; remainder row labeled **“Other areas in `<country>`”** when applicable; `Updated HH:MM UTC` (from `generated_at`) announced as status. Tapping `Methodology` opens `/pulse/methodology`.
- **empty:** When the server returns no trend/top-region data or the region is suppressed, render:
  - title **“Not enough contributors yet in this region”** (exact string),
  - explanation *“Topic trends appear only once at least 20 distinct contributors have shared in a region for the selected window.”*,
  - **`Try All time`** button,
  - footnote *“No count is shown for smaller groups.”*,
  - **never** render `0`; legend remains visible.
- **error:** Network/5xx/parse failure renders calm `SbErrorBanner`-style card with title **“Couldn't load trends”**, message *“Topic trends need a connection. Nothing is saved on this device, so no scores or counts are shown offline.”* (or accurate error text), and **`Retry`**. Unknown/not-found topic ID renders a not-found variant with **`Back to heatmap`**. `401`/no cloud session maps to the calm unavailable state explaining a cloud connection is required.
- **disabled:** **`Retry`** is disabled while a retry is in flight (progress visible, border contrast `>= 3:1`); **`Try All time`** is disabled only during its in-flight request; back and `Methodology` remain enabled; no dead controls.
- **offline (surface-specific):** Same layout as error with title **“You're offline”** and a `No cached snapshot on this device` pill; topic label may remain (from cached catalog), but no bars/region counts are fabricated.

## Component mapping

- **Reused project components and patterns:**
  - `SbSurfaceCard` for topic header, trend card, and top-region rows.
  - `SbInfoBanner` (neutral) for companion notices (e.g., alias resolved notice if surfaced; suppressed notice when other regions exist).
  - `SbErrorBanner` pattern for errors with `Retry`.
  - `SbPrivacyLegendCard` and `SbHeatLevelBadge` (proposed in `system-delta.md`, shared with `screens/heatmap.md`).
  - `AppTheme.tabularFigures` on every chart value, count, and week code; `AppTheme.codeMono` on fallback canonical topic IDs and optional week codes.
  - Tokens: `colors.surfaceCanvas`, `surfaceCard`, `elevated`, `borderHairline`, `shield`, `shieldSoft`, `shieldBorder`, `shieldOnContainer`, `brandPrimary`, `primarySoft`, `primaryOnContainer`, `textPrimary`, `textSecondary`, `spacing.*`, `spacing.touchMin`, `radii.card`, `radii.control`, `radii.pill`.
- **Proposed new components (provisional — see `system-delta.md`):**
  - **`SbTrendBars`** — **Deviation:** dedicated compact bar chart + wide-scale numeric list fallback rather than a chart package. **Rationale:** up to 12 complete ISO weeks must show numeric labels on every bar, stay accessible without color, and remain unclipped at `2.0x` without adding a charting dependency.
  - **`SbTopRegionRow`** — **Deviation:** new compact row combining `SbHeatLevelBadge`, region/remainder label, and rounded counts; **reason:** reused across heatmap/drill-down with consistent remainder wording.
  - Shared **`SbPrivacyLegendCard`** and **`SbHeatLevelBadge`** from `screens/heatmap.md`.

## Interaction and accessibility

- **Focus:** Back → `Methodology` → topic header → trend chart/list (announced as one group, then per-point if navigable) → top-region rows (as list items) → `Try All time`/`Retry` → persistent legend reading order. Visible focus ring `>= 3:1` on all controls.
- **Keyboard:** Tab/Shift-Tab through interactive controls; `Enter`/`Space` activates `Methodology`, `Try All time`, `Retry`, and back; no keyboard traps; chart/list points are readable by screen reader without requiring pointer hover.
- **Pointer/touch:** Interactive controls `>= 48x48dp`; informational region rows are not styled as buttons and do not have dead chevrons; spacing between adjacent controls `>= spacing.sm`; no gesture-only chart interactions.
- **Labels/semantics:**
  - Topic label header uses `Semantics(header: true)`; `k ≥ 20` pill is descriptive.
  - Trend container announces a summary such as **“Writings trend, weeks 2026-W41 to 2026-W52. Rounded to the nearest 5. Values are labeled on every bar.”**
  - Each bar/list cell announces **“Week 2026-W43: about 65 writings”** (rounded, approximate wording).
  - Top-regions rows announce rank/region/descriptor/rounded counts; remainder announces **“Other areas in India, country remainder, about 75 contributors, about 150 writings”**.
  - Suppressed card announces the exact copy **“Not enough contributors yet in this region”** once (`liveRegion: true` on state transition).
  - Loading caption and errors use `liveRegion: true`; `Updated HH:MM UTC` is announced once on success.
- **Contrast:** Chart bars use `shield` (`#0E7AA8` Light / `#4CC3F7` Dark); numeric labels use `textPrimary` (`#161920` / `#F3F4F6`), which are `>= 15:1` on surface. Week labels use `textSecondary` (6.94:1 Light, 6.66:1 Dark). Card borders use `borderHairline` with `>= 3:1` against adjacent surfaces when paired with focus/selected outlines; do not use `textMuted` for week/numeric/legend body copy. The chart never conveys data by color alone.
- **Reduced motion:** Bar growth/transition animation and state changes respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; reduced-motion rendering shows final bar heights immediately with numeric labels.

## Acceptance checks

- [ ] `/pulse/heatmap/:topicId` is reachable from a heatmap cell; back returns to `/pulse/heatmap`; route is behind the Device-Loss Disclosure guard.
- [ ] Topic label resolves from the cached catalog; retired aliases show the canonical label; unknown catalog label falls back to monospace canonical ID without crashing.
- [ ] Trend shows up to the last 12 complete UTC ISO weeks in chronological order with **numeric labels on every bar** and week labels; empty/short data is handled without fabricating points.
- [ ] At `2.0x` text scaling the trend switches to the numeric list/grid fallback when labels cannot fit; no labels or bars are clipped; all interactive targets remain `>= 48x48dp`.
- [ ] Top regions include only `k >= 20` entries with rounded counts; remainder row is labeled **“Other areas in `<country>`”** when that country’s regions are also shown.
- [ ] Suppressed/empty state renders the exact string **“Not enough contributors yet in this region”**, never `0`, offers **`Try All time`**, and keeps the persistent privacy legend visible.
- [ ] Loading state shows skeletons (cached topic label allowed, no fabricated counts); offline/error states show **Retry** and explicitly make no cached-data claim.
- [ ] Persistent privacy legend remains visible in every state and announces all five privacy facts; screen reader can read the trend values and top-region counts without seeing color.
- [ ] Unclipped in Light and Dark themes; no dead buttons or color-only status.
