# Design Handoff — 003-social-pulse-anonymous-reflections-global-heatmap-habit-grou

> **Status:** `approved` — **Approved by user** (all 4 Penpot boards created on `Refined - Slate Kinetic (Slice 3 — Social Pulse Core)`, exported as board-scoped PNGs, visually inspected, polished, and approved by the user for `S11` / `S12` Flutter UI implementation).
> **Tier chosen:** `Design tier: handoff` — required by Spec `003-social-pulse-anonymous-reflections-global-heatmap-habit-grou` (GitHub Issue #14) because Social Pulse Core introduces a new multi-screen encrypted reflection workflow, weekly quota rules, recovery setup/unlock & key-conflict states, and a calm private crisis support sheet.

## Scope
This two-layer UX/UI design handoff covers **Subtask S2 — Core Social Pulse Screens** (Phases 1–2):

- **Universal UX (Layer 1 — authored first):** [flows.md](flows.md) — actors, 9 journeys (browse & answer, free write, quota `3 / 3` → extend, delete refill, offline/sync states, recovery setup, new-device unlock, account key conflict re-encrypt, online-only crisis support trigger), recovery paths, and state transitions.
- **Layer 2 System Delta:** [system-delta.md](system-delta.md) — proposed reuse-or-deviation deltas grounded in Slate Kinetic v1.0.0 (`.open-factory/design/slate-kinetic-tokens.json` and `lib/core/theme/`), routes behind the Device-Loss Disclosure guard, proposed `Sb*` widgets (`SbPulseQuotaCard`, `SbPrivacyBadge`, `SbPulseWritingCard`, `SbCrisisSupportSheet`), and accessibility checklist.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/question-browser.md](screens/question-browser.md) — `/pulse/questions` (family filter pills, active topic chips, calm Weekly Quota Indicator `0 / 3` .. `3 / 3`, persistent `Free write` CTA, `3 / 3` disabled state pointing to **"Extend an existing writing"**).
  2. [screens/writing-editor.md](screens/writing-editor.md) — `/pulse/write`, `/pulse/writings/:id` (distraction-free editor, optional question header, live `10,000` char counter, encrypted draft autosave cue, `"Only you can ever read this"` badge, create vs extend slot indicator, **Delete Confirmation Sheet**).
  3. [screens/my-writings.md](screens/my-writings.md) — `/pulse/writings` (author-only week-grouped list, client-side search when unlocked, `Local` / `Pending` / `Synced` / `Needs attention` indicators, truthful **Locked State** & key-conflict banner with zero ciphertext exposure).
  4. [screens/recovery-and-crisis.md](screens/recovery-and-crisis.md) — `/pulse/recovery` (formatted recovery code + `"I saved this"` check, passphrase option, permanent-loss disclosure, unlock & key-conflict re-encrypt) + **Private Crisis Support Sheet** (calm, non-judgmental, region-tailored `IN`/`US`/`GB`/`CA`/`AU`/`GLOBAL` Call/Copy/Visit links, never implies anyone else read the text).
- **Resolved decision note:** Crisis support for offline/local-only users is **online-only for now** (automated detection runs strictly server-side in `classify-pulse-writing`). UI reflects this calmly in privacy/help copy without claiming offline scanning.
- **Out of scope / Non-goals:** Global heatmap, topic drill-down, Collective Wellbeing Index (**spec 004**), Habit Groups (**spec 005**), Reflection Habit & Unified Ritual UI (**spec 006**), feeds, comments, topic channels, human moderation queues.

## Approved Design System & Token Source
- **Living design system profile:** `.open-factory/domains/design-system.md` (status: `active`, **not modified** in this handoff).
- **Canonical token handoff:** `.open-factory/design/slate-kinetic-tokens.json` (**Slate Kinetic v1.0.0**, Light & Dark).
- **Approved Penpot file (existing pages):** `6dc54a08-32ae-8112-8009-288afd111cfa`
  - `Refined - Slate Kinetic` (`9297c3a8-3dfe-8025-8009-290b27f24c65`)
  - `Refined - Slate Kinetic (Slice 1)` (`9297c3a8-3dfe-8025-8009-29b4c138f04a`)
  - `Refined - Slate Kinetic (Slice 2)` (`e186197b-8246-8025-8009-2aa0de5728fd`)
- **Slice 3 Penpot Extension (`Refined - Slate Kinetic (Slice 3 — Social Pulse Core)`):**
  - **Page ID:** `f4457407-fc3d-80df-8009-2c54fce012ae`
  - **Visual Export Status:** Exported & visually inspected — **`draft — awaiting user visual approval`** (no tofu boxes, clipping, or overlap; all inline SVG checkmarks & icons verified; 3 polish fixes applied after first inspection: hid intersecting editor carets on `2A`/`2B`, updated `4B` Light-mode checkbox checkmark to `#FFFFFF` on `#0D5C40`, increased `4C`/`4D` `Privacy Note Box` height from `62` → `70`).
  - **Boards & Exported PNGs:**
    1. **Board 1 (`Slate Kinetic Slice 3 — Question Browser & Free Write (Dark & Light)`):** `f4457407-fc3d-80df-8009-2c550c75187a` → [prototype/exports/board-1-question-browser.png](prototype/exports/board-1-question-browser.png)
    2. **Board 2 (`Slate Kinetic Slice 3 — Writing Editor & Delete Confirmation (Dark & Light)`):** `f4457407-fc3d-80df-8009-2c553ff1018d` → [prototype/exports/board-2-writing-editor.png](prototype/exports/board-2-writing-editor.png)
    3. **Board 3 (`Slate Kinetic Slice 3 — My Writings, Locked State & Key Conflict (Dark & Light)`):** `f4457407-fc3d-80df-8009-2c55713b0975` → [prototype/exports/board-3-my-writings.png](prototype/exports/board-3-my-writings.png)
    4. **Board 4 (`Slate Kinetic Slice 3 — Recovery Setup & Private Crisis Support (Dark & Light)`):** `f4457407-fc3d-80df-8009-2c55983cac8e` → [prototype/exports/board-4-recovery-and-crisis.png](prototype/exports/board-4-recovery-and-crisis.png)

## Platforms
- **Primary:** Native Mobile — Flutter (Dart) targeting **iOS & Android** (`ThemeData(useMaterial3: true)`, `package:material_ui/material_ui.dart`), Light / Dark / System themes.
- **Responsive Breakpoints:**
  - **Compact (`< 600dp`):** Single-column scrollable layout, `SafeArea`, soft keyboard inset aware sticky utility bar.
  - **Medium (`600..839dp`):** Centered single-column container (`maxWidth: 680dp`) or 2-column question grid.
  - **Wide (`>= 840dp`):** Centered `maxWidth: 1040dp` (2-col grid / master-detail on `/pulse/writings`) and constrained form column (`maxWidth: 560–720dp`) on `/pulse/write` and `/pulse/recovery`.
- **Accessibility Baseline:** `>= 48x48dp` targets (`spacing.touchMin`), WCAG AA `>= 4.5:1` normal text / `>= 3:1` borders in Light & Dark, icon + text (never color alone), unclipped at `2.0x` text scaling, `MediaQuery.disableAnimations`, `Semantics(header: true)` and `liveRegion: true` on status/error announcements, Device-Loss Disclosure guard on all routes.

## Tool fallbacks
- **Penpot MCP session:** Connected to `streak-app-designs` (`6dc54a08-32ae-8112-8009-288afd111cfa`). All 4 Slice 3 boards were built on page `Refined - Slate Kinetic (Slice 3 — Social Pulse Core)` (`f4457407-fc3d-80df-8009-2c54fce012ae`), exported as board-scoped PNGs under `prototype/exports/`, visually inspected, and polished.
- **Browser / mobile emulator verification:** Not run in this read-only design session; verify WCAG AA contrast, `2.0x` text scaling, keyboard insets, and VoiceOver/TalkBack semantics in Flutter widget tests during `S11` / `S12`.

## Living profile updates
- `.open-factory/domains/design-system.md` is intentionally **left untouched** in this task. After Penpot visual approval and `S11` / `S12` implementation, promote the exact entries listed in [system-delta.md](system-delta.md) (Slice 3 Penpot page/board IDs, 6 `/pulse*` routes, `SbPulseQuotaCard`, `SbPrivacyBadge`, `SbPulseWritingCard`, `SbCrisisSupportSheet`, and calm online-only crisis UI invariant).
