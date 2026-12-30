# Screen — question-browser

> **Route:** `/pulse/questions` (also reachable from `/pulse` entry)
> **Behaves offline:** Yes — uses bundled `assets/pulse/catalog.json` merged with cached `pulse_questions` and `pulse_topics`.

## Purpose
Allow any user (`local_only`, `anonymous_cloud`, or `claimed`) to discover personal (`self_reflection`) and societal (`societal`) reflection prompts, filter by active taxonomy topic, check their calm weekly quota (`0 / 3` .. `3 / 3 used this week`), and launch either a prompt-guided writing or a **Free write** — or jump to extending an existing writing when the weekly cap is full.

## Hierarchy and primary action
1. **Top App Bar:** Screen title (`"Questions"`), back navigation to `/pulse` or **My Writings**, optional quiet link/icon to **My Writings** (`/pulse/writings`).
2. **Weekly Quota Indicator (persistent top card):** Tabular numeral display (`0 / 3` .. `3 / 3 used this week`), subtle 3-segment progress bar, concise helper copy: *"Unlimited edits · Deleting a writing this week refills a slot."*
   - When quota is `3 / 3`, adds a calm inline explainer pointing to the explicit action **"Extend an existing writing"** (`/pulse/writings`).
3. **Family Filter Pills:** Single-select horizontal row/wrap: `All`, `Self-reflection`, `Societal`.
4. **Active Topic Chip Filter:** Horizontally scrollable or wrapped chips sourced from active `pulse_topics` (retired topics resolved through `alias_of`). Includes `"All topics"` default reset.
5. **Question Prompt List:** Airy flat cards (`18dp` radius, `1dp` hairline border) showing prompt text and optional single quiet metadata line (`family` label or resolved topic label — never stacked micro-badges). Tapping opens `/pulse/write?questionId=<id>`.
6. **Persistent Primary Action:** **`Free write`** button (FAB or bottom-pinned `SafeArea` bar with `spacing.fabClearance: 88dp` scroll padding). Disabled cleanly when quota is `3 / 3`, paired with an accessible link to **"Extend an existing writing"**.

## Responsive and platform behavior
- **Compact (`< 600dp`):** Single-column scrollable list, `spacing.lg` (`16dp`) or `spacing.screenHorizontal` (`24dp`) horizontal padding, horizontally scrollable topic chip strip with `SafeArea` padding and bottom clearance for the persistent `Free write` button.
- **Medium (`600..839dp`):** Centered container (`maxWidth: 680dp`) or 2-column question card grid; quota card spans full container width.
- **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp` layout: sticky quota + filter rail or full-width filter header above a 2-column question grid.
- **Mobile & Native (phone/tablet):** Respects `SafeArea` (safe areas for notch/home indicator), **touch** targets `>= 48x48dp` (`spacing.touchMin`), **virtual keyboard** (no input on this screen; dismisses cleanly on pop/route change without shifting layout), **orientation** (portrait and landscape reflow without clipping), **scroll** physics matching iOS/Android platform defaults, **platform navigation** (native back gesture/button to `/pulse`, GoRouter push stack behind Device-Loss Disclosure guard), and `TextScaler` up to `2.0x` (chips and quota card wrap vertically rather than clipping).

## States
- **initial:** Loads bundled/cached `pulse_questions` and `pulse_topics` synchronously/near-instantly while displaying current local `week_key` quota (`0..3 / 3`).
- **loading:** Subtle skeleton card rows while initial local DB read or optional background `pulse_catalog` refresh completes; cached questions stay visible during background refresh (no blank flash).
- **success:** Displays matching active questions filtered by selected family and topic chip, live quota indicator, and enabled `Free write` CTA (when `count < 3`).
- **empty:** When a family + topic combination has zero active questions, renders a calm empty card (*"No questions match this filter right now."*), a **"Clear filters"** button, and a **"Free write instead"** secondary action (when `count < 3`).
- **error:** If background `pulse_catalog` refresh fails (offline/network error), silently keeps cached/bundled catalog visible with zero alarming error banner. If local DB read fails, renders `SbErrorBanner` (`liveRegion: true`) with **`Retry`** button (`>= 48dp`).
- **disabled:** When weekly quota reaches `3 / 3`, **`Free write`** and question-card creation actions appear visibly disabled (muted contrast still `>= 3:1` on borders, clear text explaining why). Tapping a disabled prompt or the explainer offers **"Extend an existing writing"** → `/pulse/writings`. No dead uninformative taps.

## Component mapping
- **Reused project components:**
  - `SbSurfaceCard` (`18dp` radius, `elevation: 0`, `1dp` hairline border) for question prompt cards.
  - `SbInfoBanner` for the `3 / 3` quota-exhausted explainer (calm informational tone, never red/error).
  - `SbErrorBanner` for local DB read failure.
  - Flutter M3 `FilterChip` / `ChoiceChip` styled with Slate Kinetic tokens (`>= 48dp` tap target via `MaterialTapTargetSize.padded`).
  - Flutter M3 `FilledButton.icon` / `FloatingActionButton.extended` for persistent **`Free write`**.
- **Reused project design tokens:** `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.surfaceSubtle`, `colors.borderHairline`, `colors.brandPrimary`, `colors.brandOnPrimary`, `colors.statusProtected`, `colors.textPrimary`, `colors.textSecondary`, `spacing.xs..fabClearance`, `spacing.touchMin`, `radii.card`, `radii.pill`, `AppTheme.tabularFigures`.
- **Proposed new component (provisional — see `system-delta.md`):**
  - **`SbPulseQuotaCard`** — **Deviation decision:** new component rather than overloading `SbInfoBanner` or `SbHeroCard`. **Rationale:** Weekly quota (`0 / 3` .. `3 / 3` used this week) needs a tabular numeral counter, 3-segment visual progress bar, helper copy, and conditional `"Extend an existing writing"` CTA reused identically across `/pulse/questions` and `/pulse/writings`.

## Interaction and accessibility
- **Focus:** Top-down logical order: Back → My Writings link → Quota card (`"Extend an existing writing"` when `3 / 3`) → Family filter pills → Topic chips → Question cards → `Free write`. Focus ring `>= 3:1` contrast.
- **Keyboard:** Full Tab/Shift-Tab traversal, Enter/Space activates chips/cards/CTAs.
- **Pointer/touch:** Every chip, question card, back button, and `Free write` button has `>= 48x48dp` effective tap target (`spacing.touchMin`). Generous vertical spacing (`>= spacing.md`) between cards.
- **Labels/semantics:** `Semantics(header: true)` on `"Questions"`; quota card announces `"Weekly quota: X of 3 new writings used this week. Unlimited edits; deleting a writing this week refills a slot."`; filter chips expose `selected` state; disabled creation controls announce why they are disabled.
- **Contrast:** Normal text `>= 4.5:1`, borders and focus rings `>= 3:1` in both Light and Dark themes. Quota `3 / 3` state uses icon + text (`schedule_rounded` / `info_outline_rounded`) — never color alone.
- **Reduced motion:** Chip selection and list filter transitions respect `MediaQuery.disableAnimationsOf(context)` (`context.sbDuration(...)`).

## Acceptance checks
- [ ] Displays bundled/cached questions offline with `All`, `Self-reflection`, and `Societal` filters plus active topic chips.
- [ ] Quota reads exact `0 / 3` .. `3 / 3 used this week` with tabular numerals and updates immediately after creating or deleting a current-week writing.
- [ ] At `3 / 3`, `Free write` and new-question creation disable cleanly with an explainer pointing directly to **"Extend an existing writing"** (`/pulse/writings`).
- [ ] Empty filter combination shows **"Clear filters"** and **"Free write instead"** (when `< 3 / 3`).
- [ ] Zero clipped text or horizontal overflow at `2.0x` text scaling in both Light and Dark themes; all targets `>= 48x48dp`.
- [ ] Protected by existing Device-Loss Disclosure GoRouter guard.
