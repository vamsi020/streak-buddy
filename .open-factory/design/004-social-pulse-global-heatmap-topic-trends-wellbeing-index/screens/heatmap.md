# Screen — heatmap

> **Route:** `/pulse/heatmap` (behind the existing Device-Loss Disclosure GoRouter guard)
> **Entry points:** `Collective pulse` card on `/pulse` (`PulseQuestionsScreen`), and `Back to heatmap` from `/pulse/heatmap/:topicId`.
> **Behaves offline:** No persisted heatmap cache in this spec — renders a truthful offline placeholder with **Retry** and never claims cached counts or a cached timestamp.

## Purpose

Let a cloud-connected viewer explore privacy-safe collective signals by time window in an **accessible ranked regional grid/list** (no map package dependency), understand the colorblind-safe sequential scale without relying on color, and always see the **Approximate Location & Privacy Legend** while exploring. Success means the user can read the ranked cells, recognize that location is approximate and counts are rounded/suppressed below `k >= 20`, open a topic drill-down, or reach the methodology screen — while suppressed regions always show **“Not enough contributors yet in this region”** instead of `0`.

## Hierarchy and primary action

1. **Top App Bar:** Back button → `/pulse`; title **`Global heatmap`** (`Semantics(header: true)`); trailing **`Methodology`** action → `/pulse/methodology`.
2. **Time-window selector:** M3 segment-style control **`7d` · `30d` · `All`**, default **`30d`**. Each segment is `>= 48x48dp`; selection is exposed to semantics (`selected: true`) and does not rely on color alone (check + fill + label weight). Selecting a window triggers a new request; latest selection wins.
3. **Heat scale strip:** Five-level sequential scale `L1`→`L5` (see mapping in **Component mapping**) with a pattern swatch + level code + caption *“Higher = more rounded writings”*. This is the key to interpreting the ranked cells and is never the only indicator (each cell also carries its `L#` code and numeric counts).
4. **Ranked regional grid/list (primary content):**
   - Ordered high-signal first (proposed deterministic order: `contributors_rounded` descending, then `writings_rounded` descending, then `region_code` ascending; ranks visible as `#1`…).
   - Every cell row/card includes:
     - **Heat-level tile:** fill + border from the sequential ramp, pattern family, numeric code `L4`, and level name (`High`). Never color alone.
     - **Region label:** human-readable region name (e.g. `India`, `Maharashtra`, or **`Other areas in India`** for a country remainder).
     - **Context meta line:** `Region` / `Country` / `Country remainder` + `·` + resolved **topic label** from the cached catalog.
     - **Rounded counts:** e.g. `~160 contributors · ~420 writings` with tabular numerals.
     - **Disclosure affordance:** chevron; tapping opens `/pulse/heatmap/:topicId` for that cell’s topic.
   - A country remainder cell is labeled **“Other areas in `<country>`”** when regions of that country are also shown; its descriptor is `Country remainder`.
   - Empty/suppressed is never shown as a row: omitted cells never render `0`.
5. **Freshness cue:** subtle `Updated HH:MM UTC` derived from `generated_at` (monospace/tabular); no device-clock guess.
6. **Persistent Approximate Location & Privacy Legend (pinned):** Always visible (pinned footer on compact/medium; sticky rail on wide) and never scrolled out of reach:
   - *“Approximate location from your IP region”*
   - *“VPN or proxy may shift your region”*
   - *“Only regions with 20+ distinct contributors”*
   - *“Counts rounded to the nearest 5”*
   - *“No raw IP is stored or logged”*
   - Legend remains visible in loading, empty/suppressed, offline, and error states.
7. **Primary action:** tapping a cell opens the topic drill-down. Secondary: `Methodology` in the app bar; `Try All time` inside suppressed/empty states.

## Responsive and platform behavior

- **Compact (`< 600dp`):** Single-column ranked card list; window selector and heat scale span the content width; **privacy legend pinned above `SafeArea.bottom`** and wraps naturally at `2.0x`; the main list scrolls independently above it. Never horizontally scroll the card list.
- **Medium (`600..839dp`):** Centered content (`maxWidth: 760dp`); window selector + heat scale full width; ranked cards in a responsive 2-column grid when each column can stay `>= 320dp`, otherwise single column; legend pinned footer spanning the centered column.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp`; two-column layout — left main column (`~660dp`) with selector, heat scale, and 2-column ranked grid; right sticky rail (`~320dp`) holds the **Approximate Location & Privacy Legend** (and optional scale reminder) so it stays persistent alongside the grid.
- **Mobile & Native (phone/tablet):**
  - **Phone vs tablet:** single-pane push navigation on phones; tablet uses the same responsive tiers (medium/wide) with back preserving scroll.
  - **Touch targets and gestures:** every segment, cell card, back button, `Methodology` action, `Try All time`, and `Retry` is `>= 48x48dp` effective (`MaterialTapTargetSize.padded` / `spacing.touchMin`). No drag or swipe-only actions; all actions are tappable.
  - **Safe areas:** `SafeArea` top for status bar and bottom for home indicator; pinned legend respects bottom inset.
  - **Virtual keyboard:** N/A — no text input on this screen; route does not open a keyboard.
  - **Orientation:** portrait and landscape reflow without clipping; landscape narrows the list to available width and keeps the legend pinned; scroll position is preserved across rotation.
  - **Scroll behavior:** one vertical scroll owner for content; no nested vertical scroll; sticky app bar does not hide the legend; legend is reachable on every state.
  - **Platform navigation:** native back gesture/button returns to `/pulse`; `Methodology` pushes `/pulse/methodology`; route is behind the Device-Loss Disclosure redirect guard.
  - **Offline and permissions:** no location permission is requested (region is IP-derived at the server edge); offline shows the placeholder with Retry; no persisted cache is implied or displayed.
  - **Dynamic type:** verified unclipped at `TextScaler.linear(2.0)`; text wraps inside cards and legend; counts never ellipsize. Long localized labels expand to at most 2 lines with the full label announced in semantics.

## States

- **initial:** Route mounts with `30d` selected, shows the window selector + heat scale + skeleton cards + persistent legend; starts `get-pulse-heatmap?window=30d`.
- **loading:** Five skeleton cell cards (heat tile block + three text-line blocks + chevron block) and a small *“Loading collective trends…”* live-region caption; selector remains interactive (latest selection wins); **persistent privacy legend stays visible**; no fake numbers or `0` placeholders.
- **success:** Ranked regional cards render with `L#` tiles, region/topic labels, rounded counts, and `Updated HH:MM UTC`. Tapping a cell opens `/pulse/heatmap/:topicId`. If `suppressed_notice == true` but some cells exist for other regions, the cells render normally **plus** a calm neutral `SbInfoBanner` carrying the exact copy **“Not enough contributors yet in this region”** (never a row with `0`).
- **empty:** When `cells[]` is empty or `suppressed_notice == true` with no cells, render `SbEmptySuppressionCard` with:
  - a `20+` threshold badge (never `0`),
  - title **“Not enough contributors yet in this region”** (exact string),
  - explanation *“Regions and topics appear only once at least 20 distinct contributors have shared in the selected window.”*,
  - **`Try All time`** button (selects `All` and reloads) and footnote *“No count is shown for smaller groups.”*
  - persistent privacy legend remains visible.
- **error:** Network/5xx/failed parse renders `SbErrorBanner`-style card with title **“Couldn't load trends”**, message *“Collective trends need a connection. Nothing is saved on this device, so no scores or counts are shown offline.”* (or an accurate error description), and **`Retry`** (`>= 48dp`). `Retry` re-requests the current window. Auth `401` / no cloud session maps to the same calm unavailable layout with copy that collective trends need a cloud connection; never a credential prompt or raw error code.
- **disabled:** While a retry is in flight, **`Retry`** is disabled (`onPressed: null`, visibly muted but border contrast `>= 3:1`) and shows progress; the selected window segment reports `selected` while other segments remain selectable; `Try All time` is disabled only during its in-flight request; no dead interactive-looking controls.
- **offline (surface-specific):** Same layout as error with title **“You're offline”** and a `No cached snapshot on this device` pill; no stale counts and no “last updated” timestamp are shown.

## Component mapping

- **Reused project components and patterns:**
  - `SbSurfaceCard` (`18dp` radius, `elevation: 0`, `1dp` hairline border) for ranked cell cards.
  - `SbInfoBanner` (neutral variant) for the companion suppressed-region notice when other-region cells are still shown.
  - `SbErrorBanner` pattern (live-region announcement + `Retry` button) for load failures; offline variant uses the calm warning palette rather than alarmist red.
  - Material 3 `SegmentedButton` styled with Slate Kinetic tokens for `7d`/`30d`/`All` (`segmentedButtonTheme` already enforces `48dp` min size).
  - `AppTheme.tabularFigures` on every count, rank, and timestamp; `AppTheme.codeMono` for timestamps/level codes if desired.
  - Tokens: `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.elevated`/`surfaceSubtle`, `borderHairline`, `brandPrimary`, `brandOnPrimary`, `shield`, `shieldSoft`, `shieldBorder`, `shieldOnContainer`, `statusProtected`, `textPrimary`, `textSecondary`, `spacing.*`, `spacing.touchMin`, `radii.card`, `radii.control`, `radii.pill`.
- **Proposed new components (provisional — see `system-delta.md`):**
  - **`SbHeatLevelBadge`** — **Deviation:** new compact level tile rather than overloading `SbStatusChip`. **Rationale:** needs 5-level sequential fill + pattern + numeric `L#` + level name in a fixed compact tile that stays readable at `2.0x` and never conveys intensity by color alone.
  - **`SbHeatScaleLegend`** — **Deviation:** dedicated strip rather than text-only legend. **Rationale:** the colorblind-safe ramp (`L1`→`L5`) needs a visible pattern + code key beside the ranked cells.
  - **`SbPrivacyLegendCard`** — **Deviation:** new persistent footer/rail component rather than inline `SbInfoBanner`. **Rationale:** the approximate-location/privacy disclosure must persist across heatmap and drill-down states (loading, empty, offline) and stay accessible at `2.0x`.
  - **`SbHeatmapCellCard`** — **Deviation:** new ranked cell component rather than a generic list tile. **Rationale:** combines rank, heat tile, region/topic label, remainder descriptor, rounded counts, and drill-down affordance with one coherent semantic label.
  - **`SbHeatRampPalette` (or `heatRamp` in `StreakBuddyColors`)** — **Deviation:** proposed derived semantic palette (no new raw hex literals) mapping existing Slate Kinetic tokens to 5 accessible pairs; provisional until promoted (see `system-delta.md`).
- **No new map package:** the ranked regional grid/list is the chosen representation; adding a map package dependency is out of scope and requires separate approval.

## Interaction and accessibility

- **Focus:** Logical order on push: Back → `Methodology` → window selector (`7d`, `30d`, `All`) → heat scale (non-interactive, announced as a group) → ranked cell cards in order → `Try All time`/`Retry` when present. Legend is in reading order at the end of the group; if implemented as sticky footer, it is read after the list in traversal. Visible focus ring `>= 3:1` contrast in both themes.
- **Keyboard:** Full Tab/Shift-Tab traversal; `Enter`/`Space` activates segments, cell cards, `Methodology`, `Retry`, and `Try All time`; arrow keys move between segments if using the M3 `SegmentedButton` roving focus; no keyboard traps; `Escape` is not hijacked.
- **Pointer/touch:** Hover/pressed states on cells and buttons without relying on hover to reveal actions; every target `>= 48x48dp`; cards separated by `>= spacing.sm` so adjacent targets never overlap; no drag/swipe-only gesture.
- **Labels/semantics:**
  - Screen title has `Semantics(header: true)`.
  - Window selector segments announce `"Time window: 30 days"` / `"7 days"` / `"All time"` with `selected` state.
  - Each cell has one merged semantics label, e.g. **“Rank 1. India, Country, Mindfulness. Intensity level 4 of 5, High. About 160 contributors, about 420 writings. Double tap to open Mindfulness trends.”** (The word “about” reflects nearest-5 rounding.)
  - Remainder row announces **“Other areas in India, country remainder, Rest…”**.
  - Suppressed empty card announces the exact copy **“Not enough contributors yet in this region”** once (`liveRegion: true` on state change, not on every rebuild); `20+` badge is descriptive, not a count of zero.
  - Loading caption and errors use `Semantics(liveRegion: true)` without spamming; `Updated HH:MM UTC` is announced as a status when a fetch succeeds.
  - Heat scale exposes each swatch as `"Level 4 of 5, High"` and the caption *“Higher = more rounded writings”*.
- **Contrast:** Verified token pairs (WCAG AA `>= 4.5:1` for normal text) in Light and Dark:
  - Light: `L1` `#161920` on `#EFF1F5` 15.55:1 · `L2` `#085475` on `#EAF6FC` 7.53:1 · `L3` `#161920` on `#BDE0F0` 12.63:1 · `L4` `#FFFFFF` on `#0E7AA8` 4.81:1 · `L5` `#161920` on `#E85426` 4.80:1.
  - Dark: `L1` `#F3F4F6` on `#262B37` 12.87:1 · `L2` `#F3F4F6` on `#162936` 13.59:1 · `L3` `#F3F4F6` on `#274B63` 8.40:1 · `L4` `#161920` on `#4CC3F7` 8.76:1 · `L5` `#161920` on `#FF6B3D` 6.22:1.
  - Body: `textPrimary`/`textSecondary` on `surfaceCard` all `>= 6.6:1`; do **not** use `textMuted` for essential legend/body copy (`#858E9E` on white is 3.30:1; `#6E7787` on `#1E222B` is 3.53:1). Borders/focus `>= 3:1`. Status and intensity are always paired with numeric code/pattern/text, never color alone.
- **Reduced motion:** Window selection, skeleton shimmer (if any), and state transitions respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; skeleton becomes static blocks when animations are disabled; no essential information depends on motion.

## Acceptance checks

- [ ] `/pulse/heatmap` is reachable from the **Collective pulse** card on `/pulse` (Heatmap action) and is protected by the Device-Loss Disclosure guard.
- [ ] Time-window selector exposes `7d`, `30d`, `All` with `30d` default, `>= 48dp` targets, and latest-selection-wins behavior on rapid switches.
- [ ] Ranked regional list renders cells (topic × region) with `L1`–`L5` color + pattern + numeric code + level name, region label, and rounded counts; **no map package** is introduced.
- [ ] Country remainder is labeled **“Other areas in `<country>`”** when that country’s regions are also shown.
- [ ] Suppressed/empty state renders the exact string **“Not enough contributors yet in this region”**, never renders `0`, offers **`Try All time`**, and keeps the privacy legend visible.
- [ ] `suppressed_notice` with other-region cells shows the cells plus the companion exact-copy notice (never a `0` row).
- [ ] Privacy legend is persistently visible in success, loading, empty/suppressed, offline, and error states and includes IP-derived approximate location, VPN/proxy skew, `20+` distinct contributors, nearest-5 rounding, and no raw IP stored/logged.
- [ ] Loading state shows skeleton cards only (no numbers); offline/error states show a **Retry** button and explicitly do **not** claim cached data or a cached timestamp.
- [ ] All target texts and the legend are unclipped at `TextScaler.linear(2.0)` in Light and Dark; counts use tabular figures; no essential text uses failing `textMuted` contrast.
- [ ] Screen reader announces title, selected window, each cell’s rank/region/topic/level/rounded counts/drill-down intent, and the exact suppressed copy.
