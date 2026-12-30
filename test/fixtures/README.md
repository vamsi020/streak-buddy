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
  earliest `deleted_at`, and archive/restore with newer `updated_at`.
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

### Verification (Social Pulse)
- **Dart (S1):** `test/domain/pulse/pulse_domain_test.dart`
