---
id: cloud-sync
title: Optional Cloud Sync, Auth Binding, Claim Account & Visibility
status: active
paths: [lib/core/config/, lib/domain/sync/, lib/features/sync/, lib/features/account/, lib/features/pulse/data/, supabase/]
updated: 2026-12-30T09:11:33.933Z
---
# Optional Cloud Sync, Auth Binding, Claim Account & Visibility
id: cloud-sync
status: active
paths: [lib/core/config/, lib/domain/sync/, lib/features/sync/, lib/features/account/, lib/features/pulse/data/, supabase/]
updated: 2026-12-30T01:05:44.752Z

## Purpose
Owns Streak Buddy's optional Supabase cloud layer (ADR 004, 005, 007): pure-Dart sync wire codecs and deterministic merge rules, Drift v5 cloud state and outbox retry/dead-letter queue, lazy Supabase client/session adapters, single-flight opportunistic `SyncEngine`, cryptographic Ed25519 device binding, atomic idempotent email-OTP Claim Account merge, pseudonymous visibility tiers, and confirmed cloud deletion controls. Photo proof uploads / Supabase Storage are explicitly deferred out of Slice 2.

## Contracts
- **Configuration (`lib/core/config/`):**
  - `SupabaseConfig.fromEnvironment()` reads `SUPABASE_URL`/`SUPABASE_ANON_KEY`. Absent/empty/invalid URL or key selects `CloudMode.unavailable`: zero Supabase initialization, zero network, truthful non-interactive `CloudUnavailableCard`.
  - No service-role key, JWT secret, or DB password ships in client code or repo.
- **Pure-Dart Sync & Merge (`lib/domain/sync/`):**
  - Zero Flutter/Drift/Supabase/IO imports.
  - `SyncEntityType`: `habit`, `habit_pause_period`, `check_in`, `shield_usage`, `badge_unlock`, `profile`.
  - `SyncMergeRules`: `mergeHabit`, `mergePausePeriod`, `normalizeOpenPausesForHabit`, `mergeCheckIn`, `mergeShieldUsage`, `mergeBadgeUnlock`, `applyProfileTier`.
  - Shared parity fixtures: `test/fixtures/crypto_parity_vectors.json` (Dart + Deno byte-for-byte parity) and `test/fixtures/sync_merge_vectors.json` (Dart + SQL parity).
- **Local Storage (Drift v5):**
  - `cloud_account` singleton (`id = 'local'`, defaults `local_only` / `anonymous` / `last_pulled_rev = 0`, `claim_idempotency_key`, `primary_handle` persisted since v5, sanitized `last_sync_error`).
  - `sync_outbox` adds `next_attempt_at`, `dead_at`, and `idx_sync_outbox_drain ON sync_outbox(dead_at, next_attempt_at, created_at, id)`.
  - Supabase sessions persist ONLY in OS secure storage under `streak_buddy.cloud.session_v1` (`first_unlock_this_device` on iOS, `resetOnError: false` on Android). Never in SQLite, `shared_preferences`, or logs.
- **App lifecycle & auto-sync (`lib/app.dart`):** startup restores persisted Supabase session via `CloudAccountController.restoreSessionOnStartup()` before triggering `SyncEngine.onAppStarted()`; `WidgetsBindingObserver` calls `onAppResumed()`; a root `ref.listen` on `pendingOutboxCountProvider` schedules debounced sync on local outbox mutations only when `CloudMode.available`.
- **Client Sync & Account (`lib/features/sync/`, `lib/features/account/`):**
  - `OutboxStore`: FIFO drain (`<= 100` events / `<= 1 MB`), dead-letter isolation, `retryDeadLetters()`.
  - `PullStore`: transactional apply in dependency order (`profile`/`habit` -> `habit_pause_period` -> `check_in` -> `shield_usage`/`badge_unlock`), protects pending and dead-letter entities, canonical `id` replacement for check-in/shield, authoritative server `visibility_tier` when unprotected by pending local `profile` outbox event.
  - `SyncEngine`: single-flight coalesced `syncNow()`, push-before-pull, backoff `min(5m * 2^(attempts-1), 60m) + jitter(0..30s)`, omitted `event_id` backoff guard, 20 MB pull staging guard (`sync_paused`), non-advancing pull cursor guard, in-transaction `reconcileAllHabits()` with max 1 follow-up cycle, `account_merged` & `device_key_not_bound` recoverable signals, `syncingChanges` broadcast so background cycles surface `Syncing…` UI state, and manual `syncNow(ignoreBackoff: true)` for immediate retry after reconnect.
  - `AuthGateway`: `captureSessionSnapshot()` / `restoreSessionSnapshot()` rollback so failed `claimAccount()` / `signInToExistingAccount()` calls never leave a swapped or unbound session; serialized listener persistence that swallows keystore errors without uncaught zone exceptions; resets `lastPulledRev = 0` and clears `lastSyncedAt` on disconnect or user switch.
  - `CloudAccountController`: `enableAnonymousCloudSync`, email OTP `claimAccount`, `signInToExistingAccount`, `setVisibilityTier`, `disableCloudSync`, `signOut`, `deleteCloudCopy`, `deleteAccountAndCloudData` (`confirm: true` gate, never deletes local SQLite data/outbox). Persists account `primary_handle` on bind/claim/sign-in and clears it on disconnect so claimed UI and secondary-device labels survive reloads; `AccountDevicesScreen` marks the current device Primary only when its local identity handle equals the account primary handle.
  - Offline UI: `isKnownOffline(account)` treats `isOnline == false` or `lastSyncError == network_unavailable` as offline (Offline status, offline visibility helper, offline enable gating); manual `Sync Now` shows a connection snackbar on `network_unavailable` without dead-ending retries.
- **Supabase Backend (`supabase/`):**
  - 9 RLS-enabled tables (default deny `anon`, owner-only `SELECT` on 7 user tables, direct writes revoked, `sync_events`/`claim_merges` unreachable by clients).
  - Sanitized `security_barrier` views `public_profiles` / `public_habits` granted `SELECT` only to `authenticated` for `visibility_tier = 'public' AND merged_into_user_id IS NULL` (and non-archived/non-deleted habits).
  - RPCs: `sync_push` / `sync_pull` (`authenticated` only, `SECURITY DEFINER`, `SET search_path = ''`, Unicode trimming, `COLLATE "C"` tie-breaks) and `claim_account_merge` (`service_role` only, advisory lock, `claim_merges` idempotency, PK-collision-safe entity merge).
  - Edge Functions (`verify_jwt = true`, zero external runtime deps, native Web Crypto Ed25519 + canonical base64url trailing-bit rejection): `bind-device-identity`, `claim-account`, `delete-cloud-account`.

## Invariants
- Ed25519 seed and Supabase session tokens never enter SQLite, `shared_preferences`, logs, or exception strings.
- Local SQLite data and `sync_outbox` are never deleted automatically by sign-out, turn-off sync, or cloud deletion.
- `claimAccount()` preserves the prior session snapshot on any failure before local commit and retains `claim_idempotency_key` for idempotent retry.
- Base tables remain owner-only regardless of `visibility_tier`; unauthenticated clients see nothing in public views.
- `sync_outbox` accepts the 6 entity types; `badge_unlock`, `profile`, and `habit_pause_period` deletes are rejected by `sync_push`.
- Photo proofs / Supabase Storage remain out of scope for Slice 2 (ADR 007).

## Pitfalls
- Supabase local `authenticator` preloads `safeupdate`, which rejects an unbounded `DELETE`/`UPDATE` inside a `SECURITY DEFINER` RPC invoked via PostgREST (`21000: DELETE requires a WHERE clause`). Give table-wide refreshes an explicit matching predicate (e.g. `DELETE FROM public.pulse_aggregates WHERE topic_id IS NOT NULL;`, migration `20261230000004`).
- Supabase local defaults grant `ALL` on newly created relations to `authenticated`; views that are auto-updatable can therefore bypass base-table write revokes and RLS (view owner permissions). Always `REVOKE ALL ... FROM PUBLIC, anon, authenticated` on `public_profiles` / `public_habits` before granting `SELECT` (see migration `20261228000005_revoke_view_write_privileges.sql`).
- Always validate canonical round-trip in base64url decoding (`base64UrlNoPadEncode(out) === value`) so trailing-bit mutations cannot bypass `device_key_already_bound`.
- Never compare remote `profile.visibility_tier` against `cloud_account.updated_at` (routine sync metadata updates bump it); guard local unsynced edits via pending/dead-letter `profile` outbox keys.
- In widget tests overriding `supabaseConfigProvider` to `CloudMode.available`, also override `supabaseClientProvider.overrideWithValue(null)` to avoid `GoTrueClient.startAutoRefresh()` timers.
- Construct `SupabaseClient` with `authFlowType: AuthFlowType.implicit` (see `lib/core/config/supabase_providers.dart`): gotrue defaults to `AuthFlowType.pkce` and `signInWithOtp` asserts a non-null `pkceAsyncStorage` before sending any network request. Email OTP uses 6-digit `verifyOTP`, not magic-link PKCE redirects.
- On Podman without `podman.socket`, start local Supabase with `supabase start --exclude vector,logflare`.
- Device revocation RPC/listing endpoint is not yet wired in the client gateway; `AccountDevicesScreen` truthfully shows `removalAvailable: false`.
- In `AccountClaimScreen` / `AccountSignInScreen`, declare progress `Timer?` handles before `try` and cancel them in `finally` before calling `stepLabel.dispose()`; error paths otherwise throw `ValueNotifier used after dispose` (regression tests pump 1s past invalid OTP / device_key_already_bound / account_merged failures).
- Keep the self-referential `profiles.merged_into_user_id` foreign key as `ON DELETE SET NULL` (migration `20261228000004_fix_merged_profile_fk.sql`); default `NO ACTION` makes `delete-cloud-account` (`scope: "account"`) fail with SQLSTATE `23503` once any source profile has merged into the target.

## Social Pulse Core Cloud Contracts (Spec 003 / Issue #14)
- **Migrations:** `20261230000001_pulse_schema_rls_catalog.sql` (7 RLS deny-by-default tables, `pulse_topics` cycle guard, `pulse_catalog` RPC, 12-topic/12-question `en` seed), `20261230000002_pulse_push_pull_and_lifecycle.sql` (`pulse_events` ledger, `pulse_push` / `pulse_pull` RPCs with advisory-lock quota enforcement & tombstone-wins-tie, `claim_account_merge` pulse transfer even > 3/week and envelope move only when target has none), `20261230000003_pulse_aggregates_and_heatmap.sql` (`pulse_resolve_canonical_topic`, `refresh_pulse_aggregates()` with differencing-safe residual country rollup, `public_pulse_heatmap` `security_barrier` view with `REVOKE ALL` before `GRANT SELECT TO authenticated`, `k >= 20`, nearest-5 rounding, and guarded hourly `pg_cron`).
- **Edge Functions:** `classify-pulse-writing` (`verify_jwt = true`, zero external deps): Bearer JWT + Ed25519 `SignedPayload` (`purpose: "pulse_classify"`) with `device_identities` binding check (`403 device_key_not_bound`), strict UTC ISO & `week_key` plausibility, 20 req / 10 min rate limit (`rate_limit_conflict` → `429`), transient safety screen (`200 crisis_support` with region helplines, `422 submission_rejected`), weighted deterministic classifier, coarse geo header region (`ZZ` fallback, raw IP never read/logged), idempotent `pulse_classifications` upsert, zero plaintext logging. `delete-cloud-account` deletes all Pulse tables in both `cloud_copy` and `account` scopes.
- **Client Sync & Recovery:** `OutboxStore` skips `pulse_writing_upsert`/`pulse_writing_delete`. `PulseSyncEngine` drains in `created_at` order, honors `shouldHoldPushes()`, marks `weekly_quota_exceeded` rows `local_only`, protects pending & dead-letter/`error` rows on `pulse_pull`, atomically dead-letters invalid payloads, classifies synced writings in-memory with `classified_revision` loop prevention, and breaks on `429`/offline. `PulseRecoveryService` manages `unlocked` / `lockedNewDevice` / `keyConflictHold` / `reencrypting`, propagates `PulseKeyStorageException` on unlock, blocks third-key rotation while `pending_dek_v1` is set, and marks re-encrypted rows `pending`. `CloudAccountController` resets `last_pulse_rev = 0` and clears `pulse_key_envelope_meta` inside the same transaction on disconnect/sign-out/cloud-delete/user-switch; `lib/main.dart` overrides `pulseAccountKeyCheckHookProvider`.