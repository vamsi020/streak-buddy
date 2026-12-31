# Design Handoff — 005-habit-groups-opt-in-squads-shared-streak-team-shield

> **Status:** `pending user visual approval` — **Penpot boards and board-scoped PNG exports require explicit user approval before Flutter groups UI code (G7).** No production code has been modified by this design task.
> **Tier chosen:** `handoff` — required by Spec `005-habit-groups-opt-in-squads-shared-streak-team-shield` (GitHub Issue #17) and ADR 015 because this slice introduces new guarded routes (`/groups`, `/groups/:id`), multi-step create/join with personal habit choice and privacy disclosure, a shared streak + team shield model with period finality, owner invite controls, relink and leave flows, and new offline/cloud-off/waiting/empty/loading/error states across Light and Dark.

## Scope

This two-layer UX/UI design handoff covers **G5 — Penpot design handoff: groups**:

- **Universal UX (Layer 1 — authored first):** [flows.md](flows.md) — actors, journeys in exact user order (create → habit choice → invite → join → derived check-in → overview → relink / leave), recovery paths, exact calm error copy, privacy/tone invariants, and state transitions.
- **Layer 2 System Delta:** [system-delta.md](system-delta.md) — proposed reuse-or-deviation deltas grounded in Slate Kinetic v1.0.0 (no new color tokens or packages), proposed `Sb*` components, route/entry-point proposals, accessibility baseline, WCAG AA contrast table, and exact living-profile promotion notes.
- **Behavioral & Interaction Screen Contracts (Layer 2):**
  1. [screens/groups-list.md](screens/groups-list.md) — `/groups`: privacy framing, populated/empty lists, cloud sync off, offline cached with last-update time, loading/error, create/join entry.
  2. [screens/create-group.md](screens/create-group.md) — Group name, shared habit title, frequency/weekly target, `SbLinkableHabitPicker`, privacy disclosure, states and validation.
  3. [screens/join-group.md](screens/join-group.md) — 8-char Crockford Base32 invite code, group preview, habit choice, next-period requirement, exact RPC error copy.
  4. [screens/group-overview.md](screens/group-overview.md) — `/groups/:id`: shared streak hero, team shield pool, waiting/final period outcomes, alphabetical per-handle progress, own linked-habit card, all states.
  5. [screens/invite-controls.md](screens/invite-controls.md) — Owner-only active invite code, `Copy code`, 7-day expiry, `Revoke` confirmation, `Create new invite code`, max-member and no-active-invite states.
  6. [screens/leave-and-relink.md](screens/leave-and-relink.md) — `Relink needed` banner + picker; `Leave group` confirmation with ownership handoff / sole-member deletion and personal-streak reassurance.

**Out of scope / Non-goals (unchanged):** topic groups, public discovery feeds, anonymous matching, squad chat, global rankings or leaderboards, shame/loss-framed nudges, any link to `pulse_writings` / `pulse_classifications` / reflection content or reflection habits, a 4th `SbBottomNav` tab, and group effects on personal streaks or shields (ADR 015).

## Resolved interpretation notes

1. **One check-in, derived (ADR 015):** there is no group check-in control. Checking in (or undoing) the linked personal habit adds (or tombstones) a group check-in date via server trigger for active links on or after `joined_date`. Group outcomes never write to personal habits, check-ins, streaks, or shields.
2. **Privacy boundary:** members see only server-derived pseudonymous `display_handle` and group check-in dates. Personal habit titles, IDs, and notes are never visible to others; `habit_group_links` are owner-readable only. Every create/join/link surface states this plainly before the user picks a habit.
3. **Non-linkable habits:** the picker offers only the user's own, synced, active habits that are not private writing/reflection habits. UI copy says *"Only your active personal habits can be linked"* and `habit_not_linkable` reads *"That habit can't be linked to a group. Choose a different personal habit."* — zero Pulse/reflection references in group UI.
4. **Period finality:** daily and weekly (Monday–Sunday, `weekly_target` 1–6) periods use each member's local date and are judged only after 12:00 UTC on the day after their last date. Until then the UI says **`Waiting for the day to end everywhere`** (or `Waiting for the week to end everywhere`) with *"Results are final after 12:00 UTC the next day."* No premature `Shield used` or `Start fresh`, and a late sync can correct the derived state.
5. **Non-competitive ordering:** per-handle progress rows are in stable alphabetical handle order with state icon + text (`Checked in today`, `Not yet`, `Relink needed`) and weekly tabular `N of M days`. No ordinals, ranks, percentage scores, named " culprit", or blame for a missed period.
6. **Shared streak + team shield pool:** group-level only, with `FontFeature.tabularFigures()`. Shields start at 1, cap at 3, +1 after 7 consecutive completed daily or 2 completed weekly periods; a missed period uses one shield and keeps the streak without advancing it, or shows blame-free `Start fresh` when none remain. No personal metric appears in the hero.
7. **Cloud sync & offline:** creating, joining, generating/revoking invites, changing/relinking a habit, editing, and leaving require a connection and cloud sync (anonymous is enough). Cached groups are viewable offline with **`Offline · showing cached details · Last updated <time>`**; management actions are withheld (never rendered as interactive-looking dead buttons) with a stated reason and a real `Turn on cloud sync` action when cloud sync is off.
8. **Entry point & navigation:** proposed `Habit Groups` entry card on `/profile` (consistent with existing `/profile` entry cards) pushes `/groups`; `/groups` and `/groups/:id` sit behind the Device-Loss Disclosure guard. `SbBottomNav` stays the three real tabs (`Today`, `Badges`, `Profile`) — **no 4th tab**. Confirm entry placement during approval.
9. **Owner leave / sole member:** ownership passes to the longest-standing active member; an empty group is deleted. Leave copy always states that the leaver's personal habit, streak, and shields stay exactly as they are.
10. **Light-mode action/link accessibility delta:** reuse the already-approved `brandOnPrimaryContainer` (`#8C2D04`) for Light body-size link/outlined-label text (7.86–8.43:1) instead of `brandPrimary` (`#E85426`, 3.42–3.67:1 on white/canvas); `brandPrimary` remains for filled CTA and non-text accents. Dark links use `brandPrimary` (`#FF6B3D`, 5.63:1 on surface).

## Penpot source and exports

- **Penpot file:** `streak-app-designs` — file ID `6dc54a08-32ae-8112-8009-288afd111cfa`
- **Existing approved pages (referenced, not modified):** `Refined - Slate Kinetic` (`9297c3a8-3dfe-8025-8009-290b27f24c65`), Slice 1 (`9297c3a8-3dfe-8025-8009-29b4c138f04a`), Slice 2 (`e186197b-8246-8025-8009-2aa0de5728fd`), Slice 3 (`f4457407-fc3d-80df-8009-2c54fce012ae`), Slice 4 (`f4457407-fc3d-80df-8009-2cdee57ea5db`), Slice 5 (`f4457407-fc3d-80df-8009-2cfa44541eb8`).
- **New page:** **`Refined - Slate Kinetic (Slice 6 — Habit Groups)`** — page ID **`f4457407-fc3d-80df-8009-2d455c3018b7`**
- **Boards (all Light + Dark, 4 phone frames per board, each 390×900, exported board-scoped — never page-scoped):**
  1. **Board 1 — `Slate Kinetic Slice 6 — Groups Home & Empty (Dark & Light)`** — ID `0fbc4526-1b04-80a1-8009-2d8367b2598c`
     - Frames: `1A Groups — Populated (Dark)` (`0fbc4526-1b04-80a1-8009-2d8367da98ca`), `1B Groups — Populated (Light)` (`0fbc4526-1b04-80a1-8009-2d83695f40c3`), `1C Groups — Empty (Dark)` (`0fbc4526-1b04-80a1-8009-2d836abde690`), `1D Groups — Empty (Light)` (`0fbc4526-1b04-80a1-8009-2d836b51c47a`).
     - Export: [board-1-groups-home-and-empty.png](prototype/exports/board-1-groups-home-and-empty.png).
  2. **Board 2 — `Slate Kinetic Slice 6 — Cloud Sync Off & Offline Cached (Dark & Light)`** — ID `0fbc4526-1b04-80a1-8009-2d83897cc91e`
     - Frames: `2A Cloud Sync Off (Dark)` (`0fbc4526-1b04-80a1-8009-2d838996da33`), `2B Cloud Sync Off (Light)` (`0fbc4526-1b04-80a1-8009-2d838ac87706`), `2C Offline Cached · Last Updated (Dark)` (`0fbc4526-1b04-80a1-8009-2d838c00b60c`), `2D Offline Cached · Last Updated (Light)` (`0fbc4526-1b04-80a1-8009-2d838d3fe9df`).
     - Export: [board-2-cloud-off-and-offline-cached.png](prototype/exports/board-2-cloud-off-and-offline-cached.png).
  3. **Board 3 — `Slate Kinetic Slice 6 — Create & Join With Habit Choice (Dark & Light)`** — ID `0fbc4526-1b04-80a1-8009-2d83ae1524cf`
     - Frames: `3A Create a Group (Dark)` (`0fbc4526-1b04-80a1-8009-2d83ae3a2b90`), `3B Create a Group (Light)` (`0fbc4526-1b04-80a1-8009-2d83af7865e9`), `3C Join With a Code (Dark)` (`0fbc4526-1b04-80a1-8009-2d83b0b6c94d`), `3D Join With a Code (Light)` (`0fbc4526-1b04-80a1-8009-2d83b1c99c87`).
     - Export: [board-3-create-and-join.png](prototype/exports/board-3-create-and-join.png).
  4. **Board 4 — `Slate Kinetic Slice 6 — Overview Waiting & Relink Needed (Dark & Light)`** — ID `0fbc4526-1b04-80a1-8009-2d83d467d7c3`
     - Frames: `4A Overview — Waiting (Dark)` (`0fbc4526-1b04-80a1-8009-2d83d489de60`), `4B Overview — Waiting (Light)` (`0fbc4526-1b04-80a1-8009-2d83d5d725b1`), `4C Overview — Relink Needed (Dark)` (`0fbc4526-1b04-80a1-8009-2d83d70fa7f2`), `4D Overview — Relink Needed (Light)` (`0fbc4526-1b04-80a1-8009-2d83d8922dc0`).
     - Export: [board-4-overview-waiting-and-relink.png](prototype/exports/board-4-overview-waiting-and-relink.png).
  5. **Board 5 — `Slate Kinetic Slice 6 — Invite, Leave, Loading & Error (Dark & Light)`** — ID `0fbc4526-1b04-80a1-8009-2d84192f3d7d`
     - Frames: `5A Invite + Leave Sheet (Dark)` (`0fbc4526-1b04-80a1-8009-2d841952df6a`), `5B Invite + Leave Sheet (Light)` (`0fbc4526-1b04-80a1-8009-2d841a744a06`), `5C Loading & Error (Dark)` (`0fbc4526-1b04-80a1-8009-2d841b7756cb`), `5D Loading & Error (Light)` (`0fbc4526-1b04-80a1-8009-2d841c3a70b4`).
     - Export: [board-5-invite-leave-loading-error.png](prototype/exports/board-5-invite-leave-loading-error.png).

## Visual inspection performed

All five board-scoped PNGs were re-exported and opened with the repository image reader on 2026-12-30. No page-scoped export was used. Penpot hierarchy was re-read after save: exactly 5 boards, 4 phone-frame children each, all 390×900 and parented to the correct board. Supported Space Grotesk, DM Sans, and Space Mono variants were queried; text uses valid 400/600/700 weights. Every icon/checkmark is an inline SVG group resized after creation; no emoji or glyph-dependent checkmarks are used.

1. **Board 1:** Populated and empty states are complete in Dark and Light. All four frames render; no blank canvas, clipping, overlap, or tofu. Privacy copy precedes group content; cards expose shared streak + shields + icon/text status without ranks; both create/join actions remain legible; Light body links use `#8C2D04`.
2. **Board 2:** All cloud-off and offline-cached frames render. Cloud-off copy has a real `Turn on cloud sync` action; offline copy names the last update and withholds management. Cached cards remain readable; no dead create/join buttons, clipped banner text, or missing glyphs.
3. **Board 3:** Create fields, tabular counters, Daily/Weekly choice, privacy statement, and two own-habit options are visible. Join frames show the validated group preview plus the same habit picker. Selection uses border + radio/check treatment, and `Create group` / `Join group` remain 48dp visual targets.
4. **Board 4:** Waiting variants show `Waiting for the day to end everywhere` and the `12:00 UTC the next day` rule. Per-handle rows are alphabetical with icon+text states and no rankings. Relink variants keep the member present, state that personal progress is untouched, and expose `Choose a habit` without blame.
5. **Board 5:** Owner invite frames show the 8-character code, 7-day expiry, Copy/Revoke separation, and a Leave sheet with safe `Stay` plus destructive `Leave group`. Loading frames contain neutral skeletons with no fake values; error frames contain calm retry/reassurance copy. Both themes are unclipped and use approved Slate Kinetic error/status tokens.

**Degraded assurance:** static Penpot inspection is at 1.0x geometry. Actual Flutter `2.0x` intrinsic wrapping, keyboard insets, assistive traversal, focus trapping, dynamic type, and runtime contrast must be verified in G7.

## Accessibility and contrast notes

- **Targets:** all interactive elements are designed `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`), including group cards, create/join entry, habit option rows, `Copy code`, `Revoke`, `Change habit`, `Choose a habit`, `Leave group`, `Stay`, `Retry`, and `Turn on cloud sync`. Destructive actions keep `>= 12dp` separation from adjacent controls.
- **Text scaling:** boards show `1.0x` geometry; contracts require intrinsic heights/`Wrap` so content is unclipped at `TextScaler.linear(2.0)` in Light and Dark, with hero pills, per-handle rows, long 48/60-char titles, and sheet buttons wrapping/stacking rather than clipping.
- **Non-color encoding:** tabular shared streak + shield icon + `N / 3` text; status chips always icon + text (`On track`, `Shield used`, `Start fresh`, `Waiting for the day/week to end everywhere`); radio + check on habit options; `Relink needed` link icon + text; `Checked in today` check icon + text.
- **Contrast (computed from exact Slate Kinetic token hex values):**

| Pair | Light | Dark |
| --- | --- | --- |
| `textPrimary` on `surfaceCard` / `surfaceCanvas` | `#161920` on `#FFFFFF` **17.59:1** / on `#F6F7F9` **16.41:1** | `#F3F4F6` on `#1E222B` **14.47:1** / on `#161920` **15.98:1** |
| `textSecondary` on `surfaceCard` / `surfaceSubtle` | `#525A69` on `#FFFFFF` **6.94:1** / on `#EFF1F5` **6.14:1** | `#A1A8B5` on `#1E222B` **6.66:1** / on `#262B37` **5.92:1** |
| Primary filled action (`brandOnPrimary` on `brandPrimary`) | `#161920` on `#E85426` **4.80:1** | `#161920` on `#FF6B3D` **6.22:1** |
| Light link/action text delta (`brandOnPrimaryContainer`) | `#8C2D04` on `#FFFFFF` **8.43:1** / on `#F6F7F9` **7.86:1** | Dark links use `brandPrimary #FF6B3D` on `#1E222B` **5.63:1** |
| On primary container (`brandOnPrimaryContainer` on `brandPrimaryContainer`) | `#8C2D04` on `#FDEEE8` **7.45:1** | `#FFD6C4` on `#2E1E19` **11.91:1** |
| Shared streak family (`onWarningContainer` on streak container) | `#7A4B00` on `#FEF6E6` **6.89:1** | `#FDE68A` on `#2B2416` **12.34:1** |
| Team shield / `Shield used` (`statusProtected`) | `#085475` on `#EAF6FC` **7.53:1** | `#4CC3F7` on `#162936` **7.44:1** |
| `On track` (`statusActive`) | `#0D5C40` on `#EAF7F2` **7.28:1** | `#34D399` on `#132B24` **7.81:1** |
| `Start fresh` (`statusBroken`) | `#525A69` on `#EFF1F5` **5.98:1** | `#A1A8B5` on `#262B37` **5.92:1** |
| Error / destructive card (`onErrorContainer` on `errorContainer`) | `#7F1D1D` on `#FEF2F2` **9.16:1** | `#FECACA` on `#3F1515` **10.92:1** |
| Error / destructive button (`onError` on `error`) | `#FFFFFF` on `#C81E1E` **5.74:1** | `#1A0505` on `#F87171` **7.11:1** |
| `brandPrimary` on white (NOT used for body text) | `#E85426` on `#FFFFFF` **3.67:1** — replaced by delta above | n/a |
| UI borders (`borderStrong` on surface) | `#858E9E` on `#FFFFFF` **3.30:1** | `#6E7787` on `#1E222B` **3.53:1** |
| `textMuted` (not used for essential copy) | `#858E9E` on `#FFFFFF` **3.30:1** | `#6E7787` on `#1E222B` **3.53:1** |

- **Reduced motion:** respects `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`; skeleton blocks become static; state changes remain clear.
- **Semantics:** headers for screen titles, group name, `INVITE CODE`, and period; merged card/hero/row labels in stable reading order with no ranks or ordinals; `liveRegion` on loading/error/offline/confirmation; sheet focus trap with safe default (`Keep code`, `Stay`) and restore; decorative icons excluded.

## Platforms

- **Primary:** Native Mobile — Flutter (Dart), iOS & Android, Material 3 (`package:material_ui/material_ui.dart`), Light / Dark / System themes.
- **Breakpoints:**
  - Compact `< 600dp`: single-column `/groups`, create/join, overview, sticky-footer forms; `20dp` side padding.
  - Medium `600..839dp`: centered `maxWidth: 720dp` overview and `/groups`; centered `maxWidth: 600dp` create/join forms; sheets `maxWidth: 480dp`.
  - Wide `>= 840dp`: centered `maxWidth: 1040dp` with two columns on `/groups` and `/groups/:id` (overview: hero + period left, linked habit + invite right); no leaderboard table layout.
- **Guard:** `/groups`, `/groups/:id`, and create/join sub-routes behind the existing Device-Loss Disclosure GoRouter guard; `SbBottomNav` stays at 3 real tabs.

## Tool fallbacks

- **Penpot MCP:** Connected to `streak-app-designs` (`6dc54a08-32ae-8112-8009-288afd111cfa`). New Slice 6 page created without modifying any existing approved page. Board-scoped `export_shape` calls (never page-scoped) used for PNG previews; if a board export times out in the Penpot plugin, retry individually board-by-board and record the fallback.
- **Visual/browser verification:** No Flutter emulator or browser was run in this read-only design session. WCAG AA contrast ratios were computed mathematically from exact Slate Kinetic token hex values; `2.0x` text scaling, soft-keyboard insets, TalkBack/VoiceOver traversal, real dynamic type, and device rendering must be verified in G7 Flutter widget tests. This is a documented degraded-assurance note, not a blocker to the text-first handoff.
- **No raster/illustration dependencies:** all visuals are native Penpot shapes/vectors with Space Grotesk, DM Sans, and Space Mono plus inline SVG icon paths; no scripts, remote fetches, or new packages.

## Living profile updates

`.open-factory/domains/design-system.md` is intentionally **left untouched** in this design-only task. Once the user approves the boards and G7 ships, promote the exact entries in [system-delta.md](system-delta.md) → `## Living profile updates`:

1. Add Slice 6 Penpot page ID `f4457407-fc3d-80df-8009-2d455c3018b7` and the 5 board IDs (+ frame IDs) listed above.
2. Add `/groups`, `/groups/:id` to Navigation (behind Device-Loss Disclosure guard) and record the `/profile` `Habit Groups` entry card; keep `SbBottomNav` at three real tabs.
3. Add the implemented `Sb*` group components (`SbGroupEntryCard`, `SbGroupCard`, `SbSharedStreakHero`, `SbGroupPeriodCard`, `SbLinkedHabitCard`, `SbGroupRelinkBanner`, `SbLinkableHabitPicker`, `SbGroupPrivacyBanner`, `SbCloudSyncRequiredBanner`, `SbInviteCodeField`, `SbInviteCodeCard` — subset as built).
4. Record invariants: opt-in 3–8 habit-only squads with 7-day revocable 8-char invites; derived group check-ins from linked personal habit (ADR 015) with no group check-in button and no effect on personal streaks/shields; shared streak + team shield pool with tabular figures, status never color-only, 12:00 UTC period finality, alphabetical per-handle progress, no rankings/chat/blame; pseudonymous handles + check-in dates only, zero reflection/Pulse content; cloud sync required for management, offline cached with last-update time; relink needed keeps member required; owner leave passes to longest-standing member; Light body-size link labels use `brandOnPrimaryContainer` (`#8C2D04`).
5. Record Pitfalls learned: Penpot `createShapeFromSvg` returns `24x24` groups regardless of SVG width/height (resize before positioning); compute pill/chip widths for icon + label + padding; use DM Sans for Unicode pills and inline SVG paths for checkmarks; export board-scoped PNGs (never `shapeId: "page"`).

## Approval record — pending

- **Required before G7:** explicit user visual approval of all Slice 6 boards and their exported PNGs, confirmation of the `/profile` `Habit Groups` entry point (no 4th bottom-nav tab), and confirmation of the proposed `Sb*` component deltas.
