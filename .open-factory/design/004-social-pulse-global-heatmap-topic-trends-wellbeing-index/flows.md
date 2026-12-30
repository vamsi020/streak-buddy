# Flows — 004-social-pulse-global-heatmap-topic-trends-wellbeing-index

> **Layer 1 — Universal UX & User Flows** (platform- and visual-token-neutral). Authored before `screens/*.md` and `system-delta.md`. Covers Phase 3 (Global Heatmap + Topic Drill-Down) and Phase 5 (Collective Wellbeing Index + Methodology screen) of Social Pulse.

## Actors

- **Cloud-Connected Viewer (`anonymous_cloud` or `claimed`):** Has a Supabase session JWT (after enabling anonymous cloud sync or claiming an account). Can load `GET /functions/v1/get-pulse-heatmap` and read `pulse_index_methods` / `pulse_index_snapshots` via PostgREST SELECT.
  - **Job-to-be-done:** Understand collective topic/region signals without exposing individuals, verify how privacy is protected, drill into one topic, and read a transparent, non-diagnostic Wellbeing Index.
  - **Success (observable):** Sees only `k >= 20` aggregates with nearest-5 rounded counts, truthful suppressed/empty states, a persistent approximate-location/privacy legend, a working topic drill-down, and a methodology page with dimension names, `weights_version`, confidence bands, and caveats.
  - **Constraints:** Mobile phone/tablet-first, unreliable connectivity, no persisted heatmap/index cache, route protected by the Device-Loss Disclosure guard, region inferred coarsely from IP at the edge (VPN/proxy skew possible).
- **Local-Only or Offline User (`local_only`, or `CloudMode.unavailable`, or offline):** Has no network and/or no Supabase JWT.
  - **Job-to-be-done:** Understand quickly why collective trends/snapshots are unavailable and whether anything is stored locally.
  - **Success (observable):** Sees a truthful offline/unavailable placeholder with **Retry** and **no claim of cached counts or scores**. On `/pulse/methodology`, the bundled pure-Dart `v1` method mirror (dimensions + non-diagnostic caveats) still renders while snapshots require connectivity.
  - **Constraint:** `get-pulse-heatmap` requires `verify_jwt = true`; no raw IP is ever stored or logged; heatmap and index snapshots are never cached on-device in this spec.
- **Curious / Cautious Reader:** Reaches the heatmap or methodology to judge whether the data is trustworthy before engaging.
  - **Job-to-be-done:** Read the privacy thresholds, approximate-location caveats, confidence bands, weights version, and non-diagnostic framing without hunting.
  - **Success (observable):** Privacy legend is persistently visible on `/pulse/heatmap` and `/pulse/heatmap/:topicId`; `/pulse/methodology` states that the index is a self-selected sample, not prevalence, not diagnosis/clinical advice, and never applies to individuals or sub-threshold regions.

**Shared invariants:**
- `k >= 20` counts **distinct contributors**, never raw writings; nearest-5 rounding is enforced server-side and never recomputed as exact counts on the client.
- Rollup hierarchy: `region -> country -> omit`. A country remainder is labeled **“Other areas in `<country>`”** when regions of that country are also shown.
- Never render `0` for a suppressed or empty region; the exact copy is **“Not enough contributors yet in this region”**.
- Approximate location is IP-derived at the edge; VPNs/proxies may skew placement; raw IP is discarded and never logged.
- No client-side heatmap cache exists in this spec (drift/Drift schema unchanged): offline states are truthful placeholders, not “last updated” snapshots.
- Topic labels come from the bundled/cached `pulse_topics` catalog; retired IDs are resolved server-side to canonical IDs by the API.
- `weights_version` (e.g. `v1`), confidence bands (`95% contributor-level CI, minimum 5 points wide`), and caveats are always explicit on the methodology/index surface.

## Journeys

> Primary journeys first, in exact user order, followed by recovery paths and state transitions.

### 1. Enter Collective Pulse from the Pulse Screen
1. User is on the Pulse question browser (`/pulse`, `PulseQuestionsScreen`), behind the Device-Loss Disclosure guard.
2. User sees a new **Collective pulse** entry card below the Weekly Quota card. It states the privacy posture up front: aggregate trends, `20+ distinct contributors`, rounded to `5`.
3. User taps **Heatmap** → `/pulse/heatmap`, or **Methodology** → `/pulse/methodology`.
4. Destination opens with a calm skeleton (or bundled methodology content) and the persistent privacy/methodology framing.

### 2. Explore the Global Heatmap (`/pulse/heatmap`)
1. Screen opens with title **Global heatmap**, back to `/pulse`, and a **Methodology** action.
2. Defaults to the **`30d`** window (server-framed ordering for the caller’s approximate region). The segmented **`7d` / `30d` / `All`** selector shows the active window.
3. Loading state shows skeleton cards (no fake numbers) and keeps the privacy legend visible.
4. On success, the ranked regional grid shows the highest-signal cells first. Each cell displays:
   - a heat-level tile with color + pattern family + `L1`–`L5` numeric code + level name,
   - topic and region labels (with `Country` / `Region` / `Country remainder` descriptors),
   - rounded counts, e.g. `~160 contributors · ~420 writings`,
   - rank (`#1`…) and a chevron affordance to open the topic drill-down.
5. Above the grid, a compact **Heat scale** strip shows the sequential ramp (`L1`→`L5`) with pattern swatches and the rule *“Higher = more rounded writings”*.
6. The **Approximate location & privacy** legend is persistently visible at the bottom of the screen (IP-derived location, VPN/proxy skew, `20+` distinct contributors, nearest-5 rounding, no raw IP stored/logged).
7. If the response indicates `suppressed_notice` or returns no cells, the grid is replaced by the suppressed/empty state using the exact copy **“Not enough contributors yet in this region”** (never `0`), with a calm **Try All time** recovery action.

### 3. Drill into a Topic (`/pulse/heatmap/:topicId`)
1. User taps a cell on `/pulse/heatmap`; navigation goes to `/pulse/heatmap/:topicId`.
2. App bar shows **Topic trends**, back to `/pulse/heatmap`, and **Methodology**.
3. Topic header resolves the canonical label from the cached catalog (e.g. **Mindfulness**), shows the canonical-topic subline and a `k ≥ 20` pill.
4. **12-week trend** card shows up to the last 12 complete ISO weeks (e.g. `W41`..`W52`). Every bar has a numeric value label above it and a week label below it (no color-only encoding); the card states *“rounded to 5”* and *“Complete UTC ISO weeks · k ≥ 20 every week”*.
5. **Top regions** list shows only qualifying regions (`k >= 20`) with rounded contributors and writings. When a country’s regions are also shown, the remainder row is labeled **“Other areas in India”** (with a `Remainder` descriptor).
6. The persistent approximate-location & privacy legend remains visible at the bottom.
7. User can go back to the heatmap or open **Methodology** from the app bar.

### 4. Read the Collective Wellbeing Index & Methodology (`/pulse/methodology`)
1. User arrives from `/pulse` entry, `/pulse/heatmap`, `/pulse/heatmap/:topicId`, or direct link.
2. **Wellbeing Index** section shows the latest complete UTC ISO week (e.g. `Week 2026-W52 · Dec 21–27, 2026`) and the published **Weights v1** pill.
3. Snapshot rows/cards for `GLOBAL` and qualifying countries (e.g. `India`) show:
   - region name and rounded contributor count,
   - all four named dimensions: **Consistency**, **Connection**, **Expressed strain**, **Agency & hopefulness**,
   - score (`0–100`, nearest 5) and explicit `95% band low–high` with a band bar + score marker.
4. Methodology section shows:
   - **Weights v1** and the contributor-equal / weekly complete UTC ISO week method summary,
   - named dimensions with plain-language descriptions,
   - confidence-band explanation (`95% contributor-level interval, minimum 5 points wide`),
   - **What this is — and is not**: self-selected sample, not a prevalence estimate; not a diagnosis or clinical advice; no individual scores; countries/regions need `20+` distinct contributors; scores rounded to nearest 5 with 95% bands; weights published as version `v1`.
5. User scrolls within the same route (no new navigation required) between the index snapshot and methodology.

### 5. Recover from Offline, Auth, and Empty Conditions
1. **Offline / network error:** Screen replaces data with a calm offline/error card and a **Retry** action (`>= 48dp`). Copy states that collective trends need a connection and **nothing is saved on this device** — never claims a cached snapshot timestamp.
2. **No/expired JWT (`401`) or cloud unavailable:** Shows an unavailable state explaining collective trends require a cloud connection; Retry remains available after connectivity/account state changes. On `/pulse/methodology`, the bundled `v1` method + caveats still render, while snapshot rows remain unavailable.
3. **Retry:** Re-runs the request for the currently selected window/topic, shows the loading skeleton, and keeps the privacy legend visible. Retry is idempotent and safe.
4. **Suppressed topic drill-down:** Topic label and headers remain; the trend/top-regions body shows **“Not enough contributors yet in this region”**, explanation that topic trends appear only once 20 distinct contributors have shared, and **Try All time**.
5. **Unknown/retired topic ID:** Server resolves retired aliases to canonical IDs. If the label is absent from the catalog, the UI falls back to the canonical `topicId` in monospace; if the API returns a not-found error, show the error card with **Back to heatmap**.

## Recovery paths

- **Cancellation / back:** Native back gesture/button or top-left back returns `/pulse/heatmap` → `/pulse`; `/pulse/methodology` returns to its origin or `/pulse`. Window/topic selection is preserved for the current screen session only (no persisted cache).
- **Out-of-order window switches:** Selecting `7d` then quickly `30d` shows the skeleton for the latest selection and ignores the stale response; only the latest window result may render.
- **Retry / transient failure:** Retry keeps the current window/topic and replaces the error card with the loading skeleton. Repeated retries never stack stale cells or duplicate rows.
- **Auth denied / no cloud session:** Explain that collective trends load from the cloud and require a connection/account state; never show a login wall that leaks credentials, never show cached counts. Offer Retry/return to Pulse. (Product decision on whether to show a "cloud connection required" CTA vs. auto-anonymous session is tracked as an unresolved handoff note.)
- **Offline / degraded connectivity:** No heatmap/index cache exists in this spec. Heatmap and drill-down show the offline placeholder with Retry; methodology shows the unavailable snapshot card + bundled `v1` method mirror and caveats. Never fabricate a “last updated” timestamp.
- **Empty / first-run:** Zero cells or `suppressed_notice` renders the exact copy **“Not enough contributors yet in this region”**. Never render `0` as a cell count; never show a suppressed region as a row.
- **Overflow / long content:** Region names, topic labels, and caveats wrap; long labels may occupy two lines inside a cell or are announced in full to assistive tech. Counts use tabular figures and never truncate. Layout stays unclipped at `2.0x` text scaling and localized labels (+30–40% expansion).
- **Unknown topic / stale deep link:** Show canonical fallback label or error state with back action; never show a blank screen.
- **Methodology `weights_version` mismatch:** If a snapshot references a newer/unknown weights version than the locally mirrored `v1`, display the snapshot’s `weights_version` exactly and state that the bundled method description covers `v1`; do not silently relabel the snapshot.

## State transitions

| Surface | From State | Action / Event | To State | Visible Feedback |
| --- | --- | --- | --- | --- |
| Pulse entry (`/pulse`) | Questions loaded | Tap **Heatmap** / **Methodology** on `Collective pulse` card | Route push to `/pulse/heatmap` or `/pulse/methodology` | Native push transition; destination skeleton/bundled method. |
| Global Heatmap | `initial` | Mount / route entry | `loading` | Window selector visible; skeleton cards; persistent privacy legend visible; no fake numbers. |
| Global Heatmap | `loading` | `200 OK` with `cells[]` | `success` | Ranked regional grid; heat scale; `Updated HH:MM UTC` from `generated_at`; legend visible. |
| Global Heatmap | `loading` | `200 OK` with empty `cells[]` or `suppressed_notice: true` | `empty` / `suppressed` | Exact copy **“Not enough contributors yet in this region”**; no `0`; `Try All time`; legend visible. |
| Global Heatmap | `loading` | Network failure / non-2xx | `error` / `offline` | Calm placeholder + **Retry**; explicit no-cached-data statement; legend visible. |
| Global Heatmap | Any loaded state | Select `7d` / `30d` / `All` | `loading` (new window) | Active segment updates; skeleton replaces list; stale response ignored; latest window renders. |
| Global Heatmap | `success` | Tap a cell | Route push `/pulse/heatmap/:topicId` | Topic header + trend/top-regions loading (cached topic label if available). |
| Topic Drill-Down | `loading` | `200 OK` with `topic_id` + `trend[]` + `top_regions[]` | `success` | Canonical topic label; 12-week bars with numeric labels; top regions with rounded counts; remainder labeled **“Other areas in `<country>`”**; legend visible. |
| Topic Drill-Down | `loading` | Empty payload / `suppressed_notice` | `empty` / `suppressed` | Exact copy **“Not enough contributors yet in this region”**; `Try All time`; legend visible. |
| Topic Drill-Down | `loading` | Network failure / non-2xx | `error` / `offline` | Calm placeholder + **Retry**; no cached-data claim; legend visible. |
| Methodology | `initial` | Mount route | `loading` | Skeleton snapshot rows; header shows route/method framing; caveats card calm. |
| Methodology | `loading` | Methods + snapshots loaded | `success` | `Weights v1` pill; GLOBAL/country snapshot rows with scores + 95% bands; named dimensions; caveats. |
| Methodology | `loading` | Offline / network failure | `offline` / `unavailable` | Snapshot unavailable card + **Retry**; bundled `v1` dimensions + non-diagnostic caveats remain visible; no cached snapshot claim. |
| Methodology | Any | Pull-to-refresh / **Retry** | `loading` → `success` / `error` | Refreshes snapshots; method/caveats remain readable. |
| All routes | Unacknowledged device-loss disclosure | Any entry attempt | Redirect `/onboarding` | Existing GoRouter guard; no Pulse route reachable before acknowledgment. |
