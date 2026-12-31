# Shared Cross-Language Test Fixtures

Fixtures in this directory are consumed by both Dart (`flutter test`) and
Supabase Edge Function / Deno tests to guarantee byte-for-byte parity across
client and server implementations.

## `crypto_parity_vectors.json`

Generated from the authoritative Dart `IdentityHandleGenerator`,
`canonicalizeJson`, and Ed25519 signing code (`cryptography` package).

- `identities[]`: deterministic Ed25519 seed/public-key test vectors with
  expected derived identifiers per ADR 002:
  - `seed_b64`: 32-byte Ed25519 private seed (unpadded base64url, 43 chars).
  - `public_key_b64`: 32-byte Ed25519 public key (unpadded base64url, 43 chars).
  - `anonymous_id`: `'anon_'` + first 16 lowercase hex chars of `sha256(public_key)`.
  - `public_key_fingerprint`: first 8 bytes of `sha256(public_key)` as `XXXX-XXXX-XXXX-XXXX`.
  - `display_handle`: `<Adjective>-<Noun>-<4 UPPER HEX>` from digest bytes `8..11`.
- `signed_payloads[]`: canonical JSON and detached Ed25519 signature vectors:
  - `public_key_b64`: signer public key matching an entry in `identities[]`.
  - `payload_input`: unsorted JSON object (includes nested maps, lists,
    `null`, booleans, negative/float numbers, and Unicode edge cases).
  - `payload_utf8`: exact compact UTF-8 JSON with recursively sorted keys.
  - `signature_b64`: 64-byte unpadded base64url Ed25519 signature over UTF-8
    bytes of `payload_utf8`.

### Verification
- **Dart:** `test/core/crypto/identity_service_test.dart`
- **Deno (S2-6):** verify handle derivation, canonical JSON re-serialization,
  and Web Crypto Ed25519 signature verification against the same file.

## `sync_merge_vectors.json`

Shared deterministic merge test vectors for pure-Dart `SyncMergeRules` and
Postgres RPC SQL parity tests (`sync_push` / `claim_account_merge`).

- `habit[]`: LWW by `updated_at`, exact-tie keeps existing row, monotonic
  earliest `deleted_at`, archive/restore with newer `updated_at`, and the
  immutable Spec 006 `habit_kind` contract: omitted kind defaults to
  `standard` on insert (`insert_omitted_habit_kind_defaults_standard`), an
  update omitting `habit_kind` or explicitly sending `standard` preserves an
  existing `reflection` kind (`update_omitting_habit_kind_preserves_reflection`,
  `update_sending_standard_preserves_reflection`), reflection updates are
  order-independent (`reflection_insert_and_update_permuted_parity`), and the
  tie, archive, and tombstone branches all keep the existing kind
  (`reflection_tie_keeps_existing_kind`, `archive_preserves_reflection_kind`,
  `delete_tombstone_preserves_reflection_kind`).
  > **Scope note:** shared vectors always carry non-null `local` payloads, so
  > `insert_omitted_habit_kind_defaults_standard` encodes a legacy local row
  > and newer incoming payload that both omit `habit_kind` (decoding to
  > `standard` with LWW title update). Literal `local: null` insert adoption,
  > omitted-field insert defaulting, and SQL insert behavior are additionally
  > proved by `sync_merge_rules_test.dart` and `011_habit_kind_sync.sql`, not
  > by that JSON vector alone.
- `habit_pause_period[]`: immutable field mismatch rejection
  (`invalid_payload`), monotonic close (never reopens, earlier `ended_at`
  wins, tie breaks by earlier `end_date`).
- `pause_normalization[]`: stale-open-pause normalization when the habit is
  active (`archived_at == null`, closes at `start_date` / `habit.updated_at`
  with compensating `upsert` intent) vs preserving open pauses when archived.
- `check_in[]`: same `(habit_id, local_date)` LWW, tombstone vs active,
  resurrection with newer `updated_at`, exact-tie resolves to tombstone,
  `id = min`, `created_at = min`, `updated_at = max`, and permuted arrival
  order.
- `shield_usage[]`: same `(habit_id, covered_date)` latest mutation
  (`deleted_at ?? created_at`), reactivation via newer upsert, exact-tie
  resolves to tombstone, and `id = min`.
- `badge_unlock[]`: monotonic union with earliest `unlocked_at` and
  exact-tie picking lexicographically smallest non-null `habit_id` (`null`
  last).
- `profile[]`: `visibility_tier` LWW by `updated_at` and exact-tie keeps
  existing row.

### Verification
- **Dart (S2-2):** `test/domain/sync/sync_merge_rules_test.dart`
- **SQL parity (S2-4 / S2-5):** assert `sync_push` and `claim_account_merge`
  converge to the exact `expected` rows / error codes (including permuted
  arrival order where `check_permuted` is `true`).

## `pulse_quota_vectors.json`

Shared parity vectors for Social Pulse weekly quota rules (D4): Monday–Sunday
`week_key` computation (including leap days, year rollover, and Mon `00:15`
local timezone-shift invariance), `[-14h, +14h]` server plausibility bounds,
`0..4` active writing quota counts (overflow clamped to `0`), delete refill,
and extension exemption.

## `pulse_taxonomy_vectors.json`

Shared parity vectors for versioned `pulse_topics` alias resolution (ADR 010):
direct canonical ID, single alias, chained alias (`office_burnout -> job_stress -> work`),
two-node cycle, self-loop, dangling alias, and unknown topic ID.

## `pulse_aad_vectors.json`

Frozen canonical AES-256-GCM associated data (AAD) vectors for
`pulse_writings` ciphertext (ADR 012). Encodes UTF-8
`"<writing_id>|<cipher_version>"` (strictly excluding `author_id`) with
expected unpadded base64url and lowercase hex bytes.

## `reflection_streak_vectors.json`

Deterministic weekly reflection streak vectors for pure-Dart
`ReflectionStreakEngine` (Spec 006 / ADR 014 / D10). Each case specifies
`today_local_date`, deduplicated/ignored-future `activity_dates`, and expected
`current_streak_weeks`, `longest_streak_weeks`, `has_activity_this_week`,
`has_activity_today`, Monday `current_week_key`, and sorted
`active_week_keys`:

- Empty history, single-day activity, and duplicate dates within one week.
- Three consecutive active weeks including the current week.
- Open current week with no activity yet preserving the prior consecutive run.
- A gap resetting the current streak while retaining the historical longest
  run, including a gap in the immediately preceding week.
- Sunday/Monday week boundaries, including Sunday activity belonging to the
  previous Monday–Sunday week on a new Monday.
- Cross-year boundary weeks and ignoring activity dates after today.
- No shields and no interaction with habit `StreakEngine` state.

## `pulse_heatmap_response_vectors.json`

Frozen response-contract parity vectors for `GET /functions/v1/get-pulse-heatmap`
(Spec 004 H1, ADR 011). `contract` pins `min_k: 20`, `rounding_step: 5`,
`rollup_order: ["region", "country", "omit"]`, max trend/top-region counts, and
the suppressed copy. `valid_responses[]` covers the base `7d` heatmap, a `30d`
topic drill-down with up to 12 ISO-week trend points and up to 5 top regions,
a suppressed base `all` empty response, and a suppressed topic-drilldown `all`
empty response carrying explicit empty `trend`/`top_regions` arrays.
`invalid_responses[]` pins every rejection
path (`invalid_payload`): wrong `min_k`/`rounding_step`/`rollup_order`,
unrounded or sub-threshold counts, disclaimer false, invalid region level,
non-UTC/invalid `generated_at`, cell/window period mismatch, duplicate trend
periods/top regions, invalid ISO weeks, and over-limit trend/top-region arrays.

## `pulse_suppression_vectors.json`

Shared suppression/rollup parity scenarios (Spec 004 H1, ADR 010/011) matching
`supabase/tests/007_pulse_heatmap_contract.sql`: `k = 19` with 50 writings
suppressed, `k = 20` emitted, `23 -> 25` nearest-5 rounding, residual country
`12 + 10 = 22 -> 20` excluding emitted regions, merged alias-chain contributor
counted once, and global trend distinct contributors across two regions counted
once.

## `pulse_index_vectors.json`

Shared parity vectors for the Collective Wellbeing Index (Spec 004 H7a,
ADR 016), matching `supabase/tests/008_pulse_index.sql`:

- `method_v1`: the published `v1` method row (`dimensions_json` labels and
  descriptions, topic -> dimension `weights_json` with `fallback`, confidence
  method, rationale, active flag, UTC `published_at`) mirrored by the pure-Dart
  `kPulseIndexMethodV1` constant.
- `invalid_methods[]`: mutation cases for strict method validation (missing
  dimension, weights not summing to 1, negative/zero-sum weights,
  non-topic-driven dimension key, fallback vector missing a topic-driven
  dimension, empty version/rationale, non-UTC timestamp).
- `write_vectors[]`: per-writing topic-vector averaging (single topic, unknown
  topic fallback, two-topic average, duplicate canonical topics).
- `scoring_cases[]`: contributor-equal scoring fixtures with explicit
  per-contributor topics or `writings` lists/prior activity, expected
  dimension scores, confidence bands, and rounded contributor counts:
  `k = 20` mixed topics; `23 -> 25`; contributor-equal vs writing-weighted
  (prolific contributor with three topic writings); a single two-topic writing
  (`relationships + economy`); and zero-canonical-topic writes (empty/NULL
  `topic_ids`) contributing the equal-split fallback into the contributor mean.
- `mean_score_vectors[]`, `rounding_vectors[]`, `band_vectors[]`,
  `normalize_weight_vectors[]`: nearest-5 rounding, rounded mean, 95%
  contributor-level CI bands (including clipping and minimum 5-point width),
  and weight normalization/rejection cases.
- `snapshot_vectors`: valid `pulse_index_snapshots` rows (`GLOBAL` and country,
  `Z` and `+00:00` timestamps) plus mutation-based invalid snapshot cases
  (bad ISO week, `ZZ`/bad region, unrounded/out-of-range/missing dimensions,
  invalid confidence bands, sub-threshold or unrounded contributor count,
  non-UTC timestamp, invalid echoed weights).

### Verification (Social Pulse)
- **Dart (S1):** `test/domain/pulse/pulse_domain_test.dart`
- **Dart (Spec 006 R1):** `test/domain/pulse/pulse_reflection_streak_test.dart` (`reflection_streak_vectors.json` + D10 independence)
- **Dart (H1):** `test/domain/pulse/pulse_heatmap_test.dart` (`pulse_heatmap_response_vectors.json` + `pulse_suppression_vectors.json`), `test/domain/pulse/pulse_regions_test.dart`
- **Dart (H4):** `test/features/pulse/pulse_heatmap_remote_data_source_test.dart`, `test/features/pulse/pulse_heatmap_controller_test.dart`
- **Dart (H5):** `test/features/pulse/pulse_heatmap_formatters_test.dart`, `test/features/pulse/pulse_heatmap_ui_test.dart`
- **Dart (H7a):** `test/domain/pulse/pulse_index_test.dart`, `test/features/pulse/pulse_index_data_source_test.dart`
- **Dart (H7b/UI):** `test/features/pulse/pulse_methodology_ui_test.dart`
- **SQL (H1):** `supabase/tests/007_pulse_heatmap_contract.sql` (`pulse_suppression_vectors.json`)
- **SQL (H7a):** `supabase/tests/008_pulse_index.sql` (`pulse_index_vectors.json`)
- **Deno (H2):** `supabase/functions/_tests/get_pulse_heatmap_test.ts` (`pulse_heatmap_response_vectors.json`)
- **Local E2E (H6):** `scripts/e2e-local-stack.ts` via `./scripts/run-local-e2e.sh` (isolated synthetic heatmap/index privacy checks)

### Verification (Spec 006 R1)
- **Dart:** `test/domain/models/habit_kind_test.dart`, `test/domain/sync/sync_contracts_test.dart` (`HabitKind` + optional wire `habit_kind`), `test/core/database/app_database_test.dart` (populated v6→v7 migration), `test/domain/pulse/pulse_reflection_streak_test.dart` (`reflection_streak_vectors.json`).
- **SQL:** `supabase/tests/010_reflection_habit_activity_rls.sql` (`habits.habit_kind` default/CHECK and `pulse_activity_days` RLS/owner-only/cascade).

### Verification (Spec 006 R2 — `habit_kind` through repository and sync)
- **Dart:** `test/features/habits/habit_repository_test.dart` (create-with-kind, immutable update/archive/restore/delete, outbox `habit_kind`), `test/domain/sync/sync_merge_rules_test.dart` (`sync_merge_vectors.json` immutable-kind vectors), `test/features/sync/pull_store_test.dart` (reflection kind applied on insert, preserved on staged pull and canonical push updates).
- **SQL:** `supabase/tests/011_habit_kind_sync.sql` (insert/canonical/pull `habit_kind`, omitted-field and explicit `standard` updates preserve reflection, invalid insert rejection, claim merge preservation, anon/other-user isolation) plus `002_sync_rpcs_and_parity.sql` expected canonicals.

### Verification (Spec 006 R3 — activity recording, streak engine and check-in hook)
- **Dart:** `test/domain/pulse/pulse_reflection_streak_test.dart` (`reflection_streak_vectors.json` + D10 independence), `test/features/pulse/pulse_reflection_activity_test.dart` (create/extend record today's local date idempotently; later-day extension records the new date and new-day check-in; outbox insert failure rolls back writing + activity date in the same transaction; delete on a fresh date and drafts/sync pulls/re-encryption record nothing; check-in hook failure keeps writing), `test/features/pulse/pulse_reflection_streak_provider_test.dart` (ascending `reflectionActivityDatesProvider` + separate `reflectionStreakProvider`), `test/features/pulse/reflection_streak_independence_test.dart` (zero cross-impact between habit `StreakEngine`/shields and reflection weeks).

### Verification (Spec 006 R4 — activity date cloud sync and account lifecycle)
- **Dart:** `test/features/pulse/pulse_activity_sync_test.dart` (unsynced-only push, full sorted union apply, idempotent re-sync, new-device restore matching the reflection streak without habit/check-in/writing rows, non-fatal failure retention, `CloudMode.unavailable`, absent/`local_only` zero-network gate across direct + lifecycle triggers, first-error precedence when activity and pull/push fail, `account_merged` surfacing without push/pull retry storm, held pushes still sync key-independent dates, 1,000-date chunking, dispose cancels pending debounce and a pending follow-up, coalesced triggers run exactly one bounded follow-up, failed first cycle still runs its queued follow-up, queued follow-up inherits `ignoreBackoff`), `test/features/pulse/pulse_activity_lifecycle_test.dart` (production provider/controller sign-in and claim restore/merge via default pulse sync hook, anonymous cloud enable trigger, local-only zero gateway calls, writing save schedules pulse sync when active and works offline with zero network, throwing sync hook swallowed for enable/claim/sign-in, app resume before startup restore completes stays idle until bootstrap is ready), `test/features/pulse/pulse_writing_mutation_hook_test.dart` (create/extend/delete invoke synchronous `onMutation` once after commit, already-deleted delete does not, drafts/failures do not, throwing hook never fails saves), `test/features/pulse/pulse_remote_gateway_test.dart` (`pulse_activity_sync` snake_case RPC params, strict response parsing, 1,000-date constructor/gateway enforcement, sanitized error mapping including `account_merged`, unavailable/fake gateways, provider wiring), `test/features/account/cloud_account_controller_test.dart` (cloud deletion keeps local `reflection_activity_days` for both scopes).
- **SQL:** `supabase/tests/012_reflection_activity_sync.sql` (`pulse_activity_sync` auth/device-binding parity, empty `search_path`/PUBLIC+anon EXECUTE denial, NULL/NULL-element/multidimensional/1,000-limit/BC/`-infinity`/UTC+1-vs-UTC+2 validation, union insert + idempotent replay + full sorted return, owner-only RLS and direct-write denial; `claim_account_merge` date union with exact unchanged `merged_counts` and replay idempotency; anon/other-user isolation). Independent QA suite `supabase/tests/013_qa_reflection_ritual.sql` re-verifies the Spec 006 schema/RLS/RPC/claim/deletion contracts black-box.
- **Deno:** `supabase/functions/_tests/handlers_test.ts` (`deleteUserPulseRows` deletes `pulse_activity_days`; both `cloud_copy` and `account` scopes invoke pulse row deletion).
- **Local-stack E2E:** `scripts/e2e-local-stack.ts` via `./scripts/run-local-e2e.sh` (live `sync_push`/`sync_pull` `habit_kind`, `pulse_activity_sync` union/limits/auth/RLS, claim date union and unchanged `merged_counts`, new-device restore, and `delete-cloud-account` date removal for both scopes).

### Verification (Spec 004 independent QA)
- **SQL black-box (QA):** `supabase/tests/009_qa_pulse_heatmap_index.sql` (`./supabase/tests/run.sh`).
- **Flutter black-box (QA):** `test/qa/pulse_heatmap_methodology_blackbox_test.dart` (`flutter test test/qa`).
- **Local-stack E2E:** `./scripts/run-local-e2e.sh` exercises live `get-pulse-heatmap` and `compute_pulse_index_snapshot` privacy/suppression/window/drill-down/index scenarios.

### Verification (Spec 006 independent QA)
- **SQL black-box (QA):** `supabase/tests/013_qa_reflection_ritual.sql` (`./supabase/tests/run.sh`).
- **Flutter black-box (QA):** `test/qa/reflection_ritual_domain_blackbox_test.dart`, `test/qa/reflection_ritual_persistence_blackbox_test.dart`, `test/qa/reflection_ritual_sync_lifecycle_blackbox_test.dart`, `test/qa/reflection_ritual_ui_blackbox_test.dart` (`flutter test test/qa`).
- **Local-stack E2E:** `./scripts/run-local-e2e.sh` exercises live Spec 006 `habit_kind`, `pulse_activity_sync`, claim union, new-device restore, and cloud-deletion scenarios.

## `group_rpc_wire_vectors.json`

Frozen G1 schema, RPC signature, limit, error-code, Crockford Base32 invite
code, and privacy-allowlist contract for Habit Groups (spec 005, ADR 015).
Pins all 8 RPC names/parameter lists, the 6 server tables and their columns,
zero Pulse table references, zero added `sync_outbox` types, and a sample
`groups_pull` snapshot. G3 implements the RPC bodies against these names;
G6 uses `lib/domain/groups/group_wire.dart` to encode requests and decode the
snapshot.

### Verification (Spec 005 G1)
- **Dart:** `test/domain/groups/group_models_test.dart`
- **SQL:** `supabase/tests/014_habit_groups_schema_rls.sql` (`./supabase/tests/run.sh`)

## `group_streak_vectors.json`

Shared deterministic streak and team-shield vectors frozen in G1 for G2's pure-Dart
`GroupStreakEngine.evaluate` (spec 005). Each vector pins group frequency/target,
member `joined_date`/`left_date`, active check-in dates, `today_local_date`,
`now_utc` (for the 12:00 UTC next-day judgment gate), and expected
`current_streak_periods`, `shields_remaining`, `earning_run_periods`, and
per-period `status`/`required`/`completed`/`shield_used`/`shield_earned`:

- 9 consecutive completed daily periods earning one shield (start 1 → 2, run 2).
- One shielded miss (streak unchanged at 3, earning run restarts) followed by an
  unshielded miss that resets the streak to 0, then one completed period
  (streak 1, shields 0, earning 1).
- A member joining mid-period not required until the next period.
- Weekly `weekly_target = 3` with a shielded miss (streak stays 1, shields 0,
  earning 0) and an open current week.
- Open period before 12:00 UTC next day vs. late sync at 12:00 UTC correcting
  it to a shielded miss (streak stays 8, shields 1, earning 0).
- Leaver history plus a skipped period with no required members: Dec21–25 are
  `missed_reset` at streak 0 and consume no shield (`shields_remaining = 1`),
  followed by a skipped Dec26 and 3 completed periods (streak 3, earning 3).

Canonical shield rule: a missed period consumes one shield **only when the
current streak > 0 and a shield is available**, keeping the streak unchanged
(never incrementing it); with no shield or a streak of 0 it is `missed_reset`
and consumes no shield. Either kind of miss restarts `earning_run_periods` at 0.

### Verification (Spec 005 G2)
- **Dart:** `test/domain/groups/group_streak_engine_test.dart` (all shared
  vectors plus judgment-gate, membership/rejoin, shield cap/consumption, weekly
  target, duplicate/tombstone/future-date, and empty-member edge cases).
