# Design Handoff — 001-offline-core-and-anonymous-identity

## Scope
This two-layer UX/UI handoff covers **Slice 1: Foundation & Offline-First Core** (`001-offline-core-and-anonymous-identity`), spanning all five Slice 1 screen areas and proposing the greenfield starter Flutter Material 3 design system:

- **Tier chosen:** `Design tier: handoff` — explicitly required by Spec `001` because Streak Buddy is a greenfield cross-platform mobile application introducing a multi-screen offline-first flow, a mandatory cryptographic disclosure gate, and the initial Light/Dark design token & component system.
- **Universal UX (Layer 1):** [flows.md](flows.md) — actors, 6 primary journeys in user order, recovery paths, and state transitions.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/onboarding.md](screens/onboarding.md) — `/onboarding` (Anonymous Handle Preview & Mandatory Device-Loss Disclosure Gate)
  2. [screens/today-dashboard.md](screens/today-dashboard.md) — `/` (Today Dashboard, one-tap check-in, note/undo, empty/loading/error)
  3. [screens/habit-form.md](screens/habit-form.md) — `/habits/new` & `/habits/:id/edit` (Create/Edit Habit, live counters, 12 icons, 6 colors, Daily vs Weekly + rest-day helper, archive & destructive delete)
  4. [screens/habit-detail.md](screens/habit-detail.md) — `/habits/:id` (Streak/shield summary, today's note editor, chronological check-in vs shield-protected history)
  5. [screens/profile-and-badges.md](screens/profile-and-badges.md) — `/profile` & `/badges` (Copyable fingerprint + toast, device-loss reminder, 7-badge catalog, archived habits restore, non-broken Slice 2 placeholder)
- **Starter Design System Proposal:** [system-delta.md](system-delta.md) — proposed Light/Dark semantic tokens, 6 habit accents, 4 streak status tokens, typography/spacing/radii/motion scales, and Flutter Material 3 `ThemeExtension` mapping.
- **Non-goals:** No Supabase auth/sync UI, photo proof uploads, challenges/leaderboards, push notification prompts, or retroactive past-date check-in pickers (all deferred to Slices 2–4).

## Platforms
- **Primary:** Native Mobile — Flutter (Dart) targeting **iOS & Android** phones (Compact `< 600dp`) and tablets (Medium `600..839dp`, Wide `>= 840dp`), portrait and landscape orientations, Light and Dark system themes.
- **Interaction & Assistive Tech:** Touch-first (`>= 48x48dp` targets) with full hardware keyboard traversal, iOS VoiceOver / Android TalkBack semantics, Dynamic Type up to `2.0x`, and `MediaQuery.disableAnimations` reduced-motion support.

## Tool fallbacks
- **Browser / mobile emulator / screenshot capture:** Unavailable in this greenfield read-only design session (Flutter project is not yet scaffolded until `S1-1`, and no runtime emulator/screenshot MCP is connected).
- **Degraded-assurance note:** Visual contrast ratios, responsive reflow, dynamic text scaling (`2.0x`), and VoiceOver/TalkBack semantics are specified deterministically as text-first behavioral contracts and QA acceptance checklists; visual rendering and widget-level accessibility checks must be executed during `S1-5` / `S1-6` widget tests and black-box QA verification.

## Living profile updates
- `.open-factory/domains/design-system.md` does not yet exist. The UX/UI Designer role operates read-only on living domains (`factory_domain_save` is reserved for `orchestrator`), so the complete starter design system proposal is staged in [system-delta.md](system-delta.md) under `## Living profile updates`.
- Once the user signs off on the **"Focused Momentum"** aesthetic and Light/Dark Flutter Material 3 token set, `orchestrator` should save `.open-factory/domains/design-system.md` (`status: active`, `paths: ["lib/core/theme/", "lib/features/"]`) prior to starting `S1-5`.
