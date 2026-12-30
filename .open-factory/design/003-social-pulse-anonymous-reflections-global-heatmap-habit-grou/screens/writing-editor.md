# Screen — writing-editor

> **Routes:** `/pulse/write` (create mode, optional `?questionId=<id>`) and `/pulse/writings/:id` (extend/edit mode)
> **Behaves offline:** Yes — saves AES-256-GCM encrypted rows and encrypted `pulse_drafts` locally in a single Drift transaction.

## Purpose
Provide a calm, distraction-free writing surface for answering a question or free writing, with explicit privacy assurance (`"Only you can ever read this"`), clear create-vs-extend quota transparency, encrypted draft autosave, live character counting (`max 10,000`), and a clear **Delete Confirmation Sheet**.

## Hierarchy and primary action
1. **Top App Bar:** Back/Close button (draft autosaved before exit), mode label (`"New writing"` or `"Edit writing"`), overflow/action button for **Delete** (in edit mode only, separated from **Save**).
2. **Privacy & Quota Strip (calm metadata header):**
   - **Privacy assurance badge:** lock icon + **`"Only you can ever read this"`** (`colors.statusActive` or subtle `colors.surfaceSubtle` chip — calm reassurance).
   - **Slot impact indicator:**
     - Create mode: **`"Uses 1 of 3 weekly slots"`**
     - Extend/Edit mode: **`"Extending — 0 slots used"`**
3. **Optional Question Header:** Shown when answering a selected question (`prompt` text + quiet family/topic label). Omitted cleanly in Free Write mode with no forced topic picker.
4. **Distraction-Free Text Editor:** Multi-line expanding plain text field with comfortable line height and generous padding. Soft keyboard opens cleanly without burying the toolbar.
5. **Bottom Utility Bar (sticky above keyboard inset):**
   - **Draft status cue:** `"Draft autosaved"` / `"Saving draft…"` (local encrypted `pulse_drafts`, never synced or counted).
   - **Live character counter:** Tabular numerals `0 / 10,000` (warns gently near limit, clearly indicates limit reached at `10,000`).
   - **Primary CTA:** **`Save`** (or **`Save changes`** in edit mode).
6. **Delete Confirmation Sheet (modal bottom sheet triggered from edit mode):**
   - Title: `"Delete this writing?"`
   - Clear bulleted consequences:
     - Permanently removed from this device and cloud after sync.
     - Current-week writings **refill your weekly slot immediately** (e.g., `3 / 3` → `2 / 3`).
     - Any prior anonymized aggregate contribution is excluded on the next server refresh.
   - Separated actions (`>= spacing.md`): safe **`Keep writing`** button vs destructive **`Delete writing`** button.

## Responsive and platform behavior
- **Compact (`< 600dp`):** Full-height scrollable editor respecting `MediaQuery.viewInsets.bottom` so the sticky utility bar (draft status, counter, `Save`) always sits cleanly above the soft keyboard.
- **Medium (`600..839dp`) & Wide (`>= 840dp`):** Centered reading/writing column (`maxWidth: 680dp`–`720dp`) for comfortable line lengths; Delete Confirmation Sheet renders as a centered modal dialog or bounded bottom sheet (`maxWidth: 480dp`).
- **Mobile & Native (phone/tablet):** Respects `SafeArea` (safe areas for notch/home indicator), **touch** targets `>= 48x48dp` (`spacing.touchMin`), **virtual keyboard** (`MediaQuery.viewInsets.bottom` keeps sticky utility bar above keyboard; dismissing keyboard never loses draft), **orientation** (portrait and landscape scrolling without clipping), **scroll** container expands smoothly for long reflections up to `10,000` chars, **platform navigation** (native back gesture/button autosaves draft before popping via GoRouter behind Device-Loss Disclosure guard), and `2.0x` text scaling (bottom bar wraps cleanly if needed).

## States
- **initial:**
  - Create mode: restores any existing encrypted draft for the chosen `questionId` (or free write) if present; otherwise empty field with calm placeholder (*"Write freely — take your time…"*).
  - Edit mode: decrypts the stored writing body using the local DEK and displays it ready to extend.
- **loading:** Brief calm loading indicator while decrypting an existing writing body (never flashes raw ciphertext).
- **success:** Save encrypts with a fresh 96-bit AES-256-GCM nonce and AAD (`writing_id || cipher_version`), commits writing + outbox event in one Drift transaction, clears `pulse_drafts`, updates quota indicator, and shows a brief non-blocking confirmation (`"Saved privately"`). Delete shows confirmation (`"Writing deleted — slot refilled"` when current week).
- **empty:** When editor text is empty/whitespace-only, **`Save`** is disabled cleanly (draft autosave clears if text is emptied).
- **error:**
  - Over `10,000` characters: inline validation under counter (*"Maximum 10,000 characters — shorten by X to save."*) while preserving all user text.
  - Local encryption/DB error: `SbErrorBanner` (`liveRegion: true`) reassuring text in the editor is preserved with **`Retry save`**.
  - Locked vault on `/pulse/writings/:id`: never renders ciphertext; shows calm locked prompt redirecting to `/pulse/recovery`.
- **disabled:** `Save` is disabled when text is empty, exceeds `10,000` chars, during active save commit, or in create mode if quota is already `3 / 3` (redirecting user to extend an existing writing).

## Component mapping
- **Reused project components:**
  - `SbSurfaceCard` for optional question header container.
  - `SbInfoBanner` for locked-writing notice.
  - `SbConfirmationSheet` (`radii.sheetTop: 24dp`, `SafeArea`, scrollable for `2.0x` scale, separated safe/destructive actions) for **Delete Confirmation**.
  - `SbErrorBanner` for save/decrypt errors.
  - Flutter M3 `TextField` (borderless/minimal surface, comfortable body line height), `FilledButton` (`Save`), `TextButton` (`Delete`).
- **Reused project design tokens:** `colors.surfaceCanvas`, `colors.surfaceCard`, `colors.surfaceSubtle`, `colors.borderHairline`, `colors.brandPrimary`, `colors.brandOnPrimary`, `colors.statusActive`, `colors.error`, `colors.textPrimary`, `colors.textSecondary`, `spacing.xs..xxxl`, `spacing.touchMin`, `radii.card`, `radii.control`, `radii.pill`, `radii.sheetTop`, `AppTheme.tabularFigures`.
- **Proposed new component (provisional — see `system-delta.md`):**
  - **`SbPrivacyBadge`** — **Deviation decision:** compact new pill component rather than reusing full-width `SbInfoBanner` or habit-typed `SbStatusChip`. **Rationale:** Keeps the editor header calm and airy with a single inline lock icon + `"Only you can ever read this"` assurance pill without wasting vertical space above the virtual keyboard.

## Interaction and accessibility
- **Focus:** Opens naturally to Back → Privacy/Quota strip → Question header → Text editor → Draft/Counter → `Save`. Delete Confirmation Sheet traps focus and restores focus to the Delete trigger on cancel.
- **Keyboard:** Full keyboard editing, `Cmd/Ctrl + S` or standard submit action convenience on wide layouts; Escape dismisses Delete Confirmation Sheet without deleting.
- **Pointer/touch:** Back, Delete, `Save`, `Keep writing`, and `Delete writing` are all `>= 48x48dp`. Destructive `Delete writing` is visually separated (`>= spacing.md`) from safe `Keep writing`.
- **Labels/semantics:** `Semantics(liveRegion: true)` on draft autosaved cue (throttled/calm, not every keystroke), character-limit warning, and save confirmation; privacy badge reads `"Only you can ever read this"`; counter reads `"X of 10,000 characters"`.
- **Contrast:** Body text, counter, privacy badge, and Delete Confirmation copy all `>= 4.5:1` in Light and Dark themes.
- **Reduced motion:** Sheet presentation and save/confirmation transitions respect `MediaQuery.disableAnimationsOf(context)`.

## Acceptance checks
- [ ] Displays `"Only you can ever read this"` assurance badge and truthful slot impact (`"Uses 1 of 3 weekly slots"` in create mode vs `"Extending — 0 slots used"` in edit mode).
- [ ] Draft autosaves encrypted locally (`pulse_drafts`) and restores cleanly across app kill/re-entry without counting toward weekly quota.
- [ ] Live character counter enforces `10,000` max with tabular numerals and preserves text when exceeded.
- [ ] **Delete Confirmation Sheet** explicitly states permanent removal after sync, immediate current-week slot refill, and next-refresh aggregate exclusion; canceling leaves writing intact.
- [ ] Soft keyboard never covers `Save` or character counter; unclipped at `2.0x` text scale in both Light and Dark themes.
- [ ] Locked vault never displays raw ciphertext on `/pulse/writings/:id`.
