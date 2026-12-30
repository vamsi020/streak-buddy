# Screen — methodology

> **Route:** `/pulse/methodology` (behind the existing Device-Loss Disclosure GoRouter guard)
> **Entry points:** `Collective pulse` card on `/pulse` (`Methodology` action); `Methodology` action on `/pulse/heatmap` and `/pulse/heatmap/:topicId`; back returns to the origin route.
> **Offline behavior:** Weekly snapshots require connectivity (PostgREST SELECT, no cached snapshot data). The bundled pure-Dart `lib/domain/pulse/pulse_index.dart` `v1` method mirror still renders the named dimensions, weights version framing, confidence-band explanation, and non-diagnostic caveats offline. Never claim cached scores or bands.

## Purpose

Show the **Collective Wellbeing Index** and its **Methodology** transparently: published `weights_version`, the four named dimensions, GLOBAL and qualifying-country snapshot rows with scores and 95% confidence bands, and plain-language non-diagnostic caveats. Success means a reader can see *what* is measured, *how* bands qualify each score, that the sample is self-selected, that scores never apply to individuals or sub-threshold regions, and can still read the method/caveats when offline or when snapshot reads fail.

## Hierarchy and primary action

1. **Top App Bar:** Back to the previous Pulse route; section-aware title **`Wellbeing Index`** for the snapshot section and **`Methodology`** for the methods/caveats section (in-page section headers carry the same semantics if the title is fixed). No credential or account controls on this route.
2. **Latest Snapshot Header Card:**
   - Eyebrow **`COLLECTIVE WELLBEING INDEX`**.
   - Title **`Week 2026-W52`** — `period_key` from the latest complete UTC ISO week (not device-local week).
   - Subline **`Complete UTC ISO week · Dec 21–27, 2026`** (derived from the period bounds).
   - Pill **`Weights v1`** — displays the snapshot/method `weights_version` exactly as published (e.g. `v1`); never hard-codes a different value.
3. **Snapshot Rows / Region Cards (primary content):**
   - One card per returned snapshot row: **`GLOBAL`** first, followed by qualifying countries (e.g. `India`), only rows with `k >= 20` distinct contributors (sub-threshold regions emit no row and are never shown as `0`).
   - Card header: region name + rounded contributor count (`~1,240 contributors (rounded)` using nearest-5 `contributor_count_rounded`) + `2026-W52` week context.
   - Four dimension rows in fixed order:
     1. **Consistency**
     2. **Connection**
     3. **Expressed strain**
     4. **Agency & hopefulness**
   - Each dimension row displays:
     - dimension name,
     - score **`0–100`** rounded to nearest 5 (large tabular numeral),
     - explicit **`95% band <low>–<high>`** text,
     - a **confidence-band bar** (track `0–100`, shaded band segment, score marker) as a visual aid only — the numeric text carries the same meaning.
   - No row or score is rendered for an individual or a region below `k >= 20`.
4. **Methodology Header Card:** eyebrow **`PUBLISHED METHOD`**, title **`Collective Wellbeing Index`**, `Weights v1` pill, and meta *“Contributor-equal · weekly UTC ISO week”*.
5. **Named Dimensions Section:** four cards/rows with names and plain-language descriptions:
   - **Consistency** — *“Share of contributors active in at least one of the prior 3 complete weeks.”*
   - **Connection** — *“Weighted signals for relationships, community, habits and identity.”*
   - **Expressed strain** — *“Weighted signals for mental health, work, health, rest and climate.”*
   - **Agency & hopefulness** — *“Weighted signals for purpose, growth, community and agency.”*
6. **Confidence Bands Card:** explains `95% contributor-level interval, minimum 5 points wide`; scores and endpoints rounded to nearest 5; includes a small labeled band example (`example: 65 [45–85]`).
7. **“What this is — and is not” Caveats Card (non-diagnostic):**
   - *“Self-selected sample of Streak Buddy users — not a prevalence estimate.”*
   - *“Not a diagnosis or clinical advice.”*
   - *“No individual scores. Regions need 20+ distinct contributors.”*
   - *“Scores 0–100, rounded to nearest 5, with 95% bands.”*
   - *“Weights published as version `v1`.”* (renders the published `weights_version`)
8. **Primary actions:** scroll/read; back. On unavailable/error: **`Retry`**. No destructive actions on this screen.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column scroll. Snapshot cards stack vertically with all four dimension rows; the score sits at the trailing edge of the dimension name, band text beneath, band bar below; everything wraps at `2.0x` without clipping. Methodology sections stack below the snapshot cards. No pinned footer is required on this route.
- **Medium (`600..839dp`):** Centered content (`maxWidth: 720dp`); snapshot cards may render in a 2-column grid (GLOBAL + country) when each card remains `>= 320dp`, otherwise single column; methodology cards span full content width.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two-column layout — left column (`~580dp`) carries the latest snapshot header + GLOBAL/country snapshot cards; right column (`~420dp`) carries the methodology header, named dimensions, confidence bands, and caveats. Reading order remains logical for screen readers (index first, then methodology).
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** single-pane scroll on phone; tablet adapts via medium/wide breakpoints; back preserves origin scroll.
  - **Touch targets and gestures:** back and `Retry` are `>= 48x48dp`; weight-version pills and dimension rows are informational, not fake buttons; no swipe-only interactions.
  - **Safe areas:** `SafeArea` top and bottom; content scrolls under the status bar without overlap.
  - **Virtual keyboard:** N/A — no text input on this route.
  - **Orientation:** portrait/landscape reflow; score/band rows wrap rather than clip; scroll position preserved.
  - **Scroll behavior:** one vertical scroll owner; no nested vertical scroll; section order preserved.
  - **Platform navigation:** native back returns to the originating Pulse screen; route is behind the Device-Loss Disclosure guard.
  - **Offline and permissions:** no permissions requested; offline states never show cached scores.
  - **Dynamic type:** verified unclipped at `TextScaler.linear(2.0)` in Light and Dark; long names (`Agency & hopefulness`, `Expressed strain`) wrap and band rows remain fully readable; numbers use tabular figures.

## States

- **initial:** Route mounts (index + method sections); starts reading `pulse_index_methods` and latest `pulse_index_snapshots` for `authenticated` clients; shows the bundled method/caveat content immediately and a snapshot skeleton.
- **loading:** Snapshot header + region-card skeletons (four row skeletons per card, no fake scores); method/caveat cards may render from the bundled `v1` mirror while network reads finish; `Retry` not shown during first load.
- **success:** Week header, `Weights v1` pill, GLOBAL and country snapshot rows with score + `95% band` text + band bar, named dimensions, confidence band explanation, and all caveats render. `weights_version` matches the returned snapshot/method value.
- **empty:** If no snapshot rows exist for the latest complete week (or no qualifying `k >= 20` region/GLOBAL), show a calm card: **“No Wellbeing Index snapshots published yet”** with *“Snapshots appear once a complete UTC ISO week reaches at least 20 distinct contributors.”* and **`Retry`**; the bundled methodology/dimensions/caveats remain readable below. Never render a row with `0` or an empty score.
- **error:** Snapshot/method read failure renders `SbErrorBanner` with title **“Couldn't load the Wellbeing Index”**, a calm message (no stack traces/raw codes), and **`Retry`**. If the bundled `v1` method mirror is available, the dimensions and non-diagnostic caveats remain visible below the banner so the screen is still useful and transparent.
- **disabled:** **`Retry`** is disabled only while a retry is in flight (progress indicator visible; muted styling maintains `>= 3:1` border contrast); no other interactive controls are disabled.
- **offline / unavailable (surface-specific):** Show the calm unavailable card: title **`Wellbeing Index unavailable`**, message *“Connect to load the latest weekly snapshots. The v1 method and caveats are bundled on this device.”*, **`Retry`**, and pill **`No cached snapshots on this device`**. Below it render **`Bundled v1 method · What this is — and is not`** with the four dimension names (`Consistency · Connection · Expressed strain · Agency & hopefulness`), the non-diagnostic caveats, and footnote *“Scores and bands load only when online.”* No score/band placeholders or `0` values are shown.

## Component mapping

- **Reused project components and patterns:**
  - `SbSurfaceCard` (`18dp` radius, `elevation: 0`, `1dp` hairline border) for snapshot region cards, dimension cards, confidence-band card, and caveats card.
  - `SbErrorBanner` pattern (`liveRegion: true`, `Retry`) for load failures.
  - `SbInfoBanner` (neutral) for the offline/unavailable notice.
  - Material 3 `FilledButton` for `Retry` (`>= 48dp`).
  - `AppTheme.tabularFigures` on all scores, band endpoints, contributor counts, and week keys; `AppTheme.codeMono` on `weights_version` and `period_key` if surfaced as metadata.
  - Tokens: `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`/`elevated`, `borderHairline`, `brandPrimary`, `brandOnPrimary`, `primarySoft`, `primaryOnContainer`, `shield`, `shieldBorder`, `shieldSoft`, `textPrimary`, `textSecondary`, `spacing.*`, `spacing.touchMin`, `radii.card`, `radii.control`, `radii.pill`.
- **Proposed new components (provisional — see `system-delta.md`):**
  - **`SbConfidenceBandBar`** — **Deviation:** new horizontal 0–100 track + band segment + score marker rather than a generic progress bar. **Rationale:** confidence bands are intervals, not completion; the component pairs the visual interval with the explicit `95% band low–high` text and score marker so meaning is never color-only.
  - **`SbDimensionScoreRow`** — **Deviation:** new metric row combining dimension label, nearest-5 score, band text, and `SbConfidenceBandBar`. **Rationale:** used four times per region card; ensures consistent tabular alignment and `2.0x` wrapping.
  - **`SbSnapshotRegionCard`** — **Deviation:** new region snapshot card rather than a generic list section. **Rationale:** groups the region header + contributor rounding + all four dimension rows with one semantic summary.
  - **`SbMethodologyCaveatsCard`** — **Deviation:** dedicated caveat container so non-diagnostic language is always present on both online and bundled-offline renders.
  - **`SbWeightsVersionPill`** — small semantic pill showing the published `weights_version` (e.g. `Weights v1`); reusable for future method versions.

## Interaction and accessibility

- **Focus:** Back → snapshot section (week header, then each region card and its dimension rows) → methodology header → dimensions → confidence bands → caveats → `Retry` when present. Visible focus ring `>= 3:1`; no focus traps.
- **Keyboard:** Tab/Shift-Tab through back and `Retry`; `Enter`/`Space` activates `Retry`; scrolling via standard keyboard/assistive gestures; informational rows are not focusable buttons.
- **Pointer/touch:** Back and `Retry` targets `>= 48x48dp`; no hover-only information; band bar and score marker are decorative reinforcement only (all data also in text); spacing between controls `>= spacing.sm`.
- **Labels/semantics:**
  - App bar title uses `Semantics(header: true)`; section headings (`Named dimensions`, `Confidence bands`, `What this is — and is not`) use header semantics.
  - Dimension row announced as one merged label, e.g. **“Connection score 65 out of 100. 95% confidence band 55 to 75.”**; band bar and score marker are `ExcludeSemantics` to avoid duplicate readings.
  - `Weights v1` pill announces **“Published weights version v1.”**
  - Region card announces region name, rounded contributor count, and week: **“GLOBAL, about 1,240 contributors, week 2026-W52.”**
  - Offline/unavailable card is a `liveRegion` on transition; bundled caveats card is read in normal flow.
  - Caveat copy is never truncated; full text is exposed to screen readers even when wrapped visually.
- **Contrast:** Scores and band text use `textPrimary`/`textSecondary` on `surfaceCard` (`>= 6.6:1` both themes). Band segment uses `shield` with opacity over `surfaceSubtle`/`elevated` track; score marker uses `brandPrimary` (`#E85426` Light / `#FF6B3D` Dark) with `>= 3:1` against the track/card and is reinforced by numeric text. Never use `textMuted` for band text or caveats. Status is never conveyed by color alone: every score has a number, every band has low–high numbers, and every state has text + icon.
- **Reduced motion:** Snapshot skeleton animation and state transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; static skeletons and immediate band rendering are shown when animations are disabled.

## Acceptance checks

- [ ] `/pulse/methodology` renders **`Consistency`**, **`Connection`**, **`Expressed strain`**, and **`Agency & hopefulness`** with descriptions.
- [ ] Published `weights_version` (e.g. `Weights v1`) is visibly rendered from the returned method/snapshot and never hard-coded to a different version.
- [ ] Every GLOBAL/country snapshot row shows a score (`0–100`, nearest 5) **and** an explicit `95% band low–high` (minimum 5-point width) plus a band bar; sub-threshold regions emit no row and never render `0`.
- [ ] All non-diagnostic caveats are present and readable: self-selected sample, not prevalence, not diagnosis/clinical advice, no individual or small-region scores, `20+` distinct contributors, rounded to nearest 5, 95% bands.
- [ ] Offline/unavailable state shows **Retry**, states that no snapshots are cached, and renders the bundled `v1` dimensions + caveats; no fabricated scores.
- [ ] Loading shows skeletons without fake numbers; error shows a calm retryable banner; empty shows **“No Wellbeing Index snapshots published yet”** with explanation and `Retry`.
- [ ] Screen reader announces each dimension score with its band as one label; band bars are excluded from semantics duplicates.
- [ ] Unclipped at `TextScaler.linear(2.0)` in Light and Dark; all interactive targets `>= 48x48dp`; route protected by the Device-Loss Disclosure guard.
