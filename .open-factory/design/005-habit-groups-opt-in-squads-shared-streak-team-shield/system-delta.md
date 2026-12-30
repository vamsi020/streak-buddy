# System Delta — 005-habit-groups-opt-in-squads-shared-streak-team-shield

> **Layer 2 — Slate Kinetic Platform Proposals.** All new tokens, components, and route/entry recommendations below are **proposed reuse-or-deviation deltas with rationale**, provisional until confirmed by the user (visual approval) and promoted into `.open-factory/domains/design-system.md` by `orchestrator` when delivered.

## Profile alignment

Grounded in `.open-factory/domains/design-system.md` (Slate Kinetic v1.0.0, `.open-factory/design/slate-kinetic-tokens.json`) and ADR 015:

- **Framework & themes:** Flutter Material 3 (`package:material_ui/material_ui.dart`), `ThemeExtension<StreakBuddyColors>`, Light / Dark / System, same canvas/surface/elevated/hairline system. No framework or package deviation proposed.
- **Navigation:** GoRouter declarative stack behind the existing Device-Loss Disclosure guard. `/groups` and `/groups/:id` are pushed routes; **`SbBottomNav` remains the 3 real tabs (`Today`, `Badges`, `Profile`) — no 4th tab**. Proposed entry: a `Habit Groups` card on `/profile`, consistent with existing `/profile` entry cards (`CloudSyncCard`, Pulse entry cards).
- **Component grammar:** `SbSurfaceCard` (18dp), `SbHeroCard` (22dp), `SbInfoBanner`, `SbErrorBanner`, `SbStatusChip`, `SbShieldPill`, `SbConfirmationSheet` / `showSbConfirmDialog`, `AppTheme.tabularFigures`, `AppTheme.codeMono`, `context.sbLinkColor`, `spacing.touchMin` (48dp), 4dp spacing grid, flat `elevation: 0` with 1dp hairline borders.
- **Accessibility baseline:** >= 48x48dp targets, WCAG AA >= 4.5:1 text and >= 3:1 UI borders/focus, status always icon + text, unclipped at `TextScaler.linear(2.0)`, `MediaQuery.disableAnimationsOf(context)`.
- **Domain boundaries:** zero coupling to Pulse/reflection content or reflection habits; pseudonymous handles only; group check-ins derived from linked personal habit check-ins via server trigger (ADR 015); no group outbox types.

## Tokens

**Reused — no new brand/accent hex values are required.** All token values come from `slate-kinetic-tokens.json` / `lib/core/theme/streak_buddy_tokens.dart`.

| Semantic role | Existing source token | Usage in Habit Groups | Contrast / rationale |
| --- | --- | --- | --- |
| Canvas & cards | `colors.surfaceCanvas`, `surfaceCard`, `surfaceSubtle`, `borderHairline`, `borderStrong` | Screen canvas, group/hero/period/invite cards, skeletons | Preserves lifted-slate Dark / crisp off-white Light; flat hairline cards. |
| Hero surface | `SbHeroCard` (`radii.heroCard = 22`, ambient theme-aware glow/shadow) | `SbSharedStreakHero` on `/groups/:id` | Makes the group-level shared streak the clear focus without a new surface primitive. |
| Primary action & fills | `colors.brandPrimary`, `brandOnPrimary`, `brandPrimaryContainer`, `brandOnPrimaryContainer` | `Create a group`, `Create group`, `Join group`, `Continue`, `Create new invite code`, `Copy code`, icon boxes | Filled pairs: Light `#161920` on `#E85426` **4.80:1**; Dark `#161920` on `#FF6B3D` **6.22:1**. On-container: Light `#8C2D04` on `#FDEEE8` **7.45:1**; Dark `#FFD6C4` on `#2E1E19` **11.91:1**. |
| **Light action/link text (existing approved accessibility delta)** | `colors.brandOnPrimaryContainer` (`#8C2D04` Light) via `context.sbLinkColor` instead of `brandPrimary` for body-size link/outlined labels | `Join with a code`, `Turn on cloud sync`, `Create a habit`, `Change habit`, `Choose a habit`, `Create new invite code` on Light surfaces | `brandPrimary` `#E85426` on white is **3.67:1** (canvas **3.42:1**) — below AA 4.5:1. `#8C2D04` gives **8.43:1** on white, **7.86:1** on canvas, **7.45:1** on `surfaceSubtle`. Dark keeps `brandPrimary` `#FF6B3D` on `#1E222B` **5.63:1**. `brandPrimary` remains for fills and non-text accents. |
| Shared streak family | `colors.warning` / `warningContainer` / `onWarningContainer` (same values as Slate `streak`/`streakSoft`) Light `#C9820B`/`#FEF6E6`, Dark `#F5B73B`/`#2B2416` | `SbSharedStreakHero` flame icon box and `On track` status accent; numeric values in `textPrimary` | Light `#7A4B00` on `#FEF6E6` **6.89:1**; Dark `#FDE68A` on `#2B2416` **12.34:1**. Numerals use `textPrimary` for maximum legibility. |
| Team shield family | `colors.statusProtected` via `SbShieldPill` + shield soft/border tokens | `2 / 3 shields` pill, `Shield used` chip, `A team shield covered the missed period` | Light `#085475` on `#EAF6FC` **7.53:1**; Dark `#4CC3F7` on `#162936` **7.44:1**. Always shield icon + `N / 3` text. |
| Status chips | `colors.statusPalette(...)` via `SbStatusChip` | `On track` (active), `Shield used` (protected), `Start fresh` (broken/restart, non-blaming), `Waiting for the day/week to end everywhere` (clock + neutral/protected) | Active Light **7.28:1** / Dark **7.81:1**; Protected **7.53 / 7.44**; `Start fresh` Light `#525A69` on `#EFF1F5` **5.98:1** / Dark `#A1A8B5` on `#262B37` **5.92:1**. Always icon + text. |
| Text | `colors.textPrimary`, `textSecondary` | Titles, group names, handles, body, helper lines, error copy | Light `textPrimary` on surface **17.59:1**, `textSecondary` **6.94:1**; Dark **14.47:1** / **6.66:1**. `textMuted` is never used for essential copy. |
| Error / destructive | `colors.error`, `errorContainer`, `onErrorContainer` | `Couldn't load your groups` / `Couldn't load this group`, `Retry`, `Revoke code`, `Leave group` confirmation | Light `#7F1D1D` on `#FEF2F2` **9.16:1**, white on `#C81E1E` **5.74:1**; Dark `#FECACA` on `#3F1515` **10.92:1**, `#1A0505` on `#F87171` **7.11:1**. |
| Tabular numerals / mono | `AppTheme.tabularFigures`, `AppTheme.codeMono` | Shared streak, `2 / 3 shields`, `12 days`, `2 of 4 days`, `3 of 8 members`, `7 days`, `0 / 48`, `0 / 60`, 8-char Crockford Base32 invite code, `Last updated …`, eyebrow labels | Eliminates numeral jitter on live sync updates; `codeMono` matches cryptographic ID conventions for invite codes. |
| Spacing, radii, touch | `spacing.xs..xxxl`, `spacing.touchMin` (48), `radii.card` (18), `radii.heroCard` (22), `radii.control` (14), `radii.iconBox` (12), `radii.pill` (999) | Cards, pills, option rows, buttons, sheets | Zero arbitrary spacing literals; all interactive targets `>= 48x48dp`. |

**Proposed new token aliases:** None. Groups reuses the approved Slate Kinetic token set without new colors, radii, or spacing values.

## Components

| Component | Location (proposed) | Reuse vs. Proposed Delta | Rationale |
| --- | --- | --- | --- |
| `SbSurfaceCard`, `SbHeroCard`, `SbInfoBanner`, `SbErrorBanner`, `SbStatusChip`, `SbShieldPill`, `SbBottomNav`, `showSbConfirmDialog` | `lib/core/theme/widgets/sb_primitives.dart`, `sb_cloud_widgets.dart` | **Reuse unchanged** | Covers card surfaces, banners, status chips, shield pills, confirmations, and the 3-tab nav. |
| `SbLinkableHabitPicker` | `lib/features/groups/presentation/widgets/` | **Proposed new widget** | Shared single-select habit list (own, synced, active, non-reflection) used by create, join, and relink; includes radio+check non-color selection, empty `No habits you can link yet` card, `Create a habit` action, and the plain privacy helper. Avoids triplicating habit-picker rules. |
| `SbGroupPrivacyBanner` | same | **Proposed new widget** | Plain, persistent habit-only privacy statement (*"Others see only your handle and the days you complete your linked habit."*) on `/groups`, create, join, and linked-habit card. Makes the privacy boundary explicit without inventing a new banner primitive (built on `SbInfoBanner`). |
| `SbCloudSyncRequiredBanner` | same | **Proposed new widget** | Cloud-sync-off (`Turn on cloud sync`) and offline-cached (`Last updated <time>`) variants built on `SbInfoBanner`, so management is withheld with a stated reason instead of dead buttons. |
| `SbGroupEntryCard` | `lib/features/account/presentation/widgets/` (or shared) | **Proposed new widget** | `/profile` entry card to `/groups`, mirroring existing `/profile` entry cards. Provides discovery without a 4th `SbBottomNav` tab. |
| `SbGroupCard` | `lib/features/groups/presentation/widgets/` | **Proposed new widget** | `/groups` list row: group name, role/member count/cadence, tabular shared streak, `SbShieldPill`, `SbStatusChip`, chevron. No ranks, ordinals, or chat previews. |
| `SbSharedStreakHero` | same | **Proposed new widget** | `SbHeroCard`-based group-level shared streak + team shield pool + icon/text status; never mixes personal metrics. |
| `SbGroupPeriodCard` | same | **Proposed new widget** | Open/final period finality line (`Waiting for the day/week to end everywhere` + 12:00 UTC rule or final outcome), alphabetical per-handle progress rows, member-count guidance, and personal-streak reassurance. |
| `SbLinkedHabitCard` | same | **Proposed new widget** | Viewer's own linked habit only + `Change habit` + explicit privacy note; replaced by `SbGroupRelinkBanner` when unlinked. |
| `SbGroupRelinkBanner` | same | **Proposed new widget** | `SbInfoBanner` variant for `Relink your habit` with `Choose a habit` and personal-streak reassurance. |
| `SbInviteCodeField` | same | **Proposed new widget** | Uppercase 8-char Crockford Base32 paste-friendly monospace/tabular field with inline error description. |
| `SbInviteCodeCard` | same | **Proposed new widget** | Owner-only active code (`Copy code`, `Expires in 7 days`, `Revoke`) / no-active-invite / max-member variants. |

**Routes (proposed, behind Device-Loss Disclosure guard):** `/groups`, `/groups/:id`, plus pushed create/join/invite/relink sub-routes or sheets (exact sub-route shape deferred to G7 router). `SbBottomNav` stays at `Today`, `Badges`, `Profile`.

## Accessibility

- **Text scaling (`2.0x`):** All 1.0x Penpot frames are `390x900`. Flutter implementation must use intrinsic heights, `Wrap`, and `Flexible`: 48-char group names and 60-char shared habit titles wrap; hero streak + shields + status chip wrap; per-handle rows move state below the handle at narrow widths; button rows stack/grow; no fixed-height cards or fixed-width Rows around long labels. Entire page/sheet scrolls; nothing clips in Light or Dark.
- **Touch targets & separation:** Every interactive control (`Habit Groups` entry, group cards, `Create a group`, `Join with a code`, `Turn on cloud sync`, `Create group`, `Join group`, frequency segments, habit options, `Continue`, `Copy code`, `Create new invite code`, `Revoke`, `Revoke code`, `Keep code`, `Change habit`, `Choose a habit`, `Save habit`, `Leave group`, `Stay`, `Retry`) is `>= 48x48dp` (`spacing.touchMin` / `MaterialTapTargetSize.padded`). `Copy code` and `Revoke`, and `Stay` and `Leave group`, keep `>= 12dp` separation. Text links receive padded `minHeight: 48` hit areas.
- **Light/Dark contrast:** Verified WCAG AA `>= 4.5:1` normal text, `>= 3:1` UI borders/focus in both themes (ratio table above). **Key delta reused from Slice 5:** Light body-size link/outlined-label text uses `brandOnPrimaryContainer` (`#8C2D04`) rather than `brandPrimary` (`#E85426`, 3.67:1 on white). `textMuted` is never used for essential copy.
- **Non-color encodings:** Shared streak and team shield always icon + tabular numerals + `/ 3`; status chips always icon + text; habit option selection uses radio + check + border + container; `Relink needed` uses link icon + text; waiting period uses clock icon + text; `Start fresh` uses restart-alt icon + text; `Checked in today` uses check icon + text; no status relies on color alone.
- **Semantics:** `Groups`, group name, `INVITE CODE`, and period date range are headers/eyebrows. Group cards, hero, period row, and habit options use merged labels in stable reading order (no ranks/ordinals). `liveRegion: true` on loading captions, errors, banners, and confirmation snackbars; decorative icons excluded; sheets trap focus, default to the safe action (`Keep code`, `Stay`), and restore focus to their trigger.
- **Focus & keyboard:** `Tab`/`Shift+Tab`, `Enter`/`Space`, `Escape`/native back cancels sheets without side effects; native back pops pushed routes; visible focus ring `>= 3:1`; no keyboard traps outside open sheets.
- **Pointer/touch & reduced motion:** Pressed/ink states, no hover-only reveal, no swipe/gesture-only destructive actions. Skeleton shimmer, sheet/route transitions, and progress respect `MediaQuery.disableAnimationsOf(context)` via `context.sbDuration(...)`.

## Living profile updates

`.open-factory/domains/design-system.md` is intentionally **left untouched** in this design-only task. Once the user visually approves the boards/exports and G7 ships, promote:

1. **Slice 6 Penpot page and board IDs** (file `6dc54a08-32ae-8112-8009-288afd111cfa`, page `Refined - Slate Kinetic (Slice 6 — Habit Groups)`), plus board-scoped exports under `.open-factory/design/005-habit-groups-opt-in-squads-shared-streak-team-shield/prototype/exports/` (exact IDs in [README.md](README.md) and `## UX and interaction nuances` of the spec).
2. **Routes:** `/groups`, `/groups/:id` (and create/join sub-routes as implemented), behind the Device-Loss Disclosure guard; `/profile` `Habit Groups` entry card; `SbBottomNav` unchanged at three real tabs.
3. **Components:** `SbGroupEntryCard`, `SbGroupCard`, `SbSharedStreakHero`, `SbGroupPeriodCard`, `SbLinkedHabitCard`, `SbGroupRelinkBanner`, `SbLinkableHabitPicker`, `SbGroupPrivacyBanner`, `SbCloudSyncRequiredBanner`, `SbInviteCodeField`, `SbInviteCodeCard`.
4. **Invariants to record:**
   - Habit groups are opt-in, habit-only squads (3–8 suggested, max 8) with 7-day revocable 8-char Crockford Base32 owner-only invite codes; no rankings, chat, public feeds, or blame.
   - Group check-ins derive from a linked personal habit via server trigger (ADR 015); no separate group check-in button; undo removes the group check-in; group outcomes never write to personal habits, streaks, or shields.
   - Shared streak + team shield pool (start 1, cap 3) computed from history with tabular numerals; status always icon + text; period judged only after 12:00 UTC on the day after its last date; open periods show `Waiting for the day/week to end everywhere`.
   - Pseudonymous handles and check-in dates only; no habit title, ID, notes, or reflection/Pulse content in any group surface; `habit_group_links` owner-readable only.
   - Cloud sync required for create/join/manage (anonymous is enough); cached groups viewable offline with last-update time; management withheld with stated reason when offline or cloud sync off (no dead buttons).
   - Relink needed keeps the member required and offers `Choose a habit`; leaving passes ownership to longest-standing active member or deletes an empty group; both preserve personal streaks and shields.
   - Light body-size link/outlined-label text uses `brandOnPrimaryContainer` (`#8C2D04`) for AA contrast.
5. **Pitfalls to record (if not already covered):** Penpot `createShapeFromSvg` returns `24x24` groups regardless of SVG width/height (call `resize(size, size)` before positioning); compute pill/chip widths for icon + label + padding; use DM Sans for Unicode pills and inline SVG paths for checkmarks; export board-scoped PNGs (never `shapeId: "page"`).
