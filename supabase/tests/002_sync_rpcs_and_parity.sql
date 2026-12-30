-- S2-4 SQL RPC, security, pagination, and deterministic merge parity test suite.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION pg_temp.assert_fails_msg(
  p_label text,
  p_sql text,
  p_expected_substr text DEFAULT NULL,
  p_expected_sqlstate text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: expected error %, but statement succeeded',
    p_label, COALESCE(p_expected_substr, p_expected_sqlstate, 'ANY');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
      RAISE;
    END IF;
    IF p_expected_sqlstate IS NOT NULL AND SQLSTATE <> p_expected_sqlstate THEN
      RAISE EXCEPTION 'FAIL [%]: expected SQLSTATE %, got % (%)',
        p_label, p_expected_sqlstate, SQLSTATE, SQLERRM;
    END IF;
    IF p_expected_substr IS NOT NULL AND SQLERRM NOT LIKE '%' || p_expected_substr || '%' THEN
      RAISE EXCEPTION 'FAIL [%]: expected message containing %, got %',
        p_label, p_expected_substr, SQLERRM;
    END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.assert_eq(
  p_label text,
  p_actual jsonb,
  p_expected jsonb
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'FAIL [%]: expected %, got %', p_label, p_expected, p_actual;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.assert_true(
  p_label text,
  p_condition boolean
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_condition IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL [%]: assertion evaluated to %', p_label, p_condition;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.as_user(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', COALESCE(p_user_id::text, ''), true);
END;
$$;

-- Convenience helper to reset test tables between merge parity vectors.
CREATE OR REPLACE FUNCTION pg_temp.reset_user_rows(p_user_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  DELETE FROM public.habits WHERE user_id = p_user_id;
  DELETE FROM public.habit_pause_periods WHERE user_id = p_user_id;
  DELETE FROM public.check_ins WHERE user_id = p_user_id;
  DELETE FROM public.shield_usages WHERE user_id = p_user_id;
  DELETE FROM public.badge_unlocks WHERE user_id = p_user_id;
  DELETE FROM public.sync_events WHERE user_id = p_user_id;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Seed users and device identities
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('aaaa0000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'alice-s24@example.invalid', false, now(), now()),
  ('bbbb0000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'bob-s24@example.invalid', false, now(), now()),
  ('cccc0000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', NULL, true, now(), now());

UPDATE public.profiles
SET display_handle = 'Alice-Fox-1111',
    anonymous_id = 'anon_alice0000000001',
    public_key_fingerprint = '1111-1111-1111-1111',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001';

UPDATE public.profiles
SET display_handle = 'Bob-Owl-2222',
    anonymous_id = 'anon_bob000000000002',
    public_key_fingerprint = '2222-2222-2222-2222',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'bbbb0000-0000-0000-0000-000000000002';

UPDATE public.profiles
SET merged_into_user_id = 'aaaa0000-0000-0000-0000-000000000001',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'cccc0000-0000-0000-0000-000000000003';

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
  is_primary, revoked_at, created_at, updated_at
) VALUES
  ('KEY_ALICE_ACTIVE_00000000000000000000000001', 'aaaa0000-0000-0000-0000-000000000001', 'anon_alice0000000001', '1111-1111-1111-1111', 'Alice-Fox-1111', true, NULL, now(), now()),
  ('KEY_ALICE_REVOKED_0000000000000000000000001', 'aaaa0000-0000-0000-0000-000000000001', 'anon_alice0000000001', '1111-1111-1111-1111', 'Alice-Fox-1111', false, now(), now(), now()),
  ('KEY_BOB_ACTIVE_0000000000000000000000000002', 'bbbb0000-0000-0000-0000-000000000002', 'anon_bob000000000002', '2222-2222-2222-2222', 'Bob-Owl-2222', true, NULL, now(), now()),
  ('KEY_MERGED_ACTIVE_0000000000000000000000003', 'cccc0000-0000-0000-0000-000000000003', 'anon_merged000000003', '3333-3333-3333-3333', 'Merged-Cat-3333', true, NULL, now(), now());

-- ---------------------------------------------------------------------------
-- 2. Auth, role, and batch validation tests
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT pg_temp.assert_fails_msg(
  'anon denied sync_push',
  $$SELECT public.sync_push('KEY_ALICE_ACTIVE_00000000000000000000000001', '[]'::jsonb)$$,
  NULL,
  '42501'
);
SELECT pg_temp.assert_fails_msg(
  'anon denied sync_pull',
  $$SELECT public.sync_pull('KEY_ALICE_ACTIVE_00000000000000000000000001', 0, 10)$$,
  NULL,
  '42501'
);
RESET ROLE;

SET LOCAL ROLE authenticated;

SELECT pg_temp.assert_fails_msg(
  'authenticated denied internal helper',
  $$SELECT public._sync_trim_unicode(' hi ')$$,
  NULL,
  '42501'
);

-- Null auth.uid()
SELECT pg_temp.as_user(NULL);
SELECT pg_temp.assert_fails_msg(
  'sync_push rejects null auth.uid',
  $$SELECT public.sync_push('KEY_ALICE_ACTIVE_00000000000000000000000001', '[]'::jsonb)$$,
  'auth_required'
);

-- Merged account
SELECT pg_temp.as_user('cccc0000-0000-0000-0000-000000000003');
SELECT pg_temp.assert_fails_msg(
  'sync_push rejects merged account',
  $$SELECT public.sync_push('KEY_MERGED_ACTIVE_0000000000000000000000003', '[]'::jsonb)$$,
  'account_merged'
);
SELECT pg_temp.assert_fails_msg(
  'sync_pull rejects merged account',
  $$SELECT public.sync_pull('KEY_MERGED_ACTIVE_0000000000000000000000003', 0, 10)$$,
  'account_merged'
);

-- Unbound and revoked device keys
SELECT pg_temp.as_user('aaaa0000-0000-0000-0000-000000000001');
SELECT pg_temp.assert_fails_msg(
  'sync_push rejects missing device key',
  $$SELECT public.sync_push('KEY_UNKNOWN_0000000000000000000000000000000', '[]'::jsonb)$$,
  'device_key_not_bound'
);
SELECT pg_temp.assert_fails_msg(
  'sync_push rejects revoked device key',
  $$SELECT public.sync_push('KEY_ALICE_REVOKED_0000000000000000000000001', '[]'::jsonb)$$,
  'device_key_not_bound'
);
SELECT pg_temp.assert_fails_msg(
  'sync_push rejects another user device key',
  $$SELECT public.sync_push('KEY_BOB_ACTIVE_0000000000000000000000000002', '[]'::jsonb)$$,
  'device_key_not_bound'
);
SELECT pg_temp.assert_fails_msg(
  'sync_pull rejects revoked device key',
  $$SELECT public.sync_pull('KEY_ALICE_REVOKED_0000000000000000000000001', 0, 10)$$,
  'device_key_not_bound'
);

-- Batch validation
SELECT pg_temp.assert_eq(
  'empty batch returns empty results and 0 high water',
  public.sync_push('KEY_ALICE_ACTIVE_00000000000000000000000001', '[]'::jsonb),
  '{"results": [], "server_rev_high_water": 0}'::jsonb
);
SELECT pg_temp.assert_fails_msg(
  'non-array batch rejected with invalid_batch',
  $$SELECT public.sync_push('KEY_ALICE_ACTIVE_00000000000000000000000001', '{}'::jsonb)$$,
  'invalid_batch'
);
SELECT pg_temp.assert_fails_msg(
  'array with non-object rejected with invalid_batch',
  $$SELECT public.sync_push('KEY_ALICE_ACTIVE_00000000000000000000000001', '[123]'::jsonb)$$,
  'invalid_batch'
);
SELECT pg_temp.assert_fails_msg(
  '101 events rejected with batch_too_large',
  $$SELECT public.sync_push(
      'KEY_ALICE_ACTIVE_00000000000000000000000001',
      (SELECT jsonb_agg(jsonb_build_object('event_id', 'e-' || g)) FROM generate_series(1, 101) AS g)
    )$$,
  'batch_too_large'
);
SELECT pg_temp.assert_fails_msg(
  '>1 MB batch rejected with batch_too_large',
  $$SELECT public.sync_push(
      'KEY_ALICE_ACTIVE_00000000000000000000000001',
      jsonb_build_array(jsonb_build_object('event_id', 'big', 'pad', repeat('x', 1050000)))
    )$$,
  'batch_too_large'
);
SELECT pg_temp.assert_fails_msg(
  'sync_pull rejects negative since_rev',
  $$SELECT public.sync_pull('KEY_ALICE_ACTIVE_00000000000000000000000001', -1, 10)$$,
  'invalid_payload'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 3. Event validation, Unicode trim, savepoint isolation, and idempotency
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('aaaa0000-0000-0000-0000-000000000001');

DO $$
DECLARE
  v_resp jsonb;
  v_replay jsonb;
  v_rev_1 bigint;
BEGIN
  v_resp := public.sync_push(
    'KEY_ALICE_ACTIVE_00000000000000000000000001',
    jsonb_build_array(
      -- 0: unsupported entity
      jsonb_build_object(
        'event_id', 'ev-bad-entity',
        'entity_type', 'photo_proof',
        'entity_id', 'pp-1',
        'operation', 'upsert',
        'payload', '{}'::jsonb,
        'created_at', '2026-12-01T10:00:00.000Z'
      ),
      -- 1: badge_unlock delete disallowed
      jsonb_build_object(
        'event_id', 'ev-bad-badge-del',
        'entity_type', 'badge_unlock',
        'entity_id', 'first_checkin',
        'operation', 'delete',
        'payload', jsonb_build_object('badge_id', 'first_checkin', 'habit_id', 'h-1', 'unlocked_at', '2026-12-01T10:00:00.000Z'),
        'created_at', '2026-12-01T10:00:00.000Z'
      ),
      -- 2: valid habit with Unicode whitespace (NBSP + ideographic space) and unknown field
      jsonb_build_object(
        'event_id', 'ev-ok-habit',
        'entity_type', 'habit',
        'entity_id', 'h-iso',
        'operation', 'upsert',
        'payload', jsonb_build_object(
          'id', 'h-iso',
          'title', E'\u00A0Morning Run\u3000',
          'description', E'\u00A0  \u3000',
          'icon_key', 'run',
          'color_key', 'ocean',
          'frequency_type', 'daily',
          'target_days_per_week', 7,
          'rest_days_per_week', 0,
          'initial_shields', 1,
          'shields_remaining', 1,
          'created_at', '2026-12-01T08:00:00.000Z',
          'updated_at', '2026-12-01T08:00:00.000Z',
          'archived_at', NULL,
          'deleted_at', NULL,
          'future_unknown_key', 'ignored',
          'user_id', 'bbbb0000-0000-0000-0000-000000000002'
        ),
        'created_at', '2026-12-01T08:00:00.000Z'
      ),
      -- 3: invalid date in check_in
      jsonb_build_object(
        'event_id', 'ev-bad-date',
        'entity_type', 'check_in',
        'entity_id', 'ci-bad',
        'operation', 'upsert',
        'payload', jsonb_build_object(
          'id', 'ci-bad',
          'habit_id', 'h-iso',
          'local_date', '2026-02-30',
          'note', NULL,
          'created_at', '2026-12-01T08:00:00.000Z',
          'updated_at', '2026-12-01T08:00:00.000Z',
          'deleted_at', NULL
        ),
        'created_at', '2026-12-01T08:00:00.000Z'
      )
    )
  );

  PERFORM pg_temp.assert_eq('ev-bad-entity status', v_resp -> 'results' -> 0 -> 'error_code', '"unsupported_entity"'::jsonb);
  PERFORM pg_temp.assert_eq('ev-bad-badge-del status', v_resp -> 'results' -> 1 -> 'error_code', '"invalid_operation"'::jsonb);
  PERFORM pg_temp.assert_eq('ev-ok-habit status', v_resp -> 'results' -> 2 -> 'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('ev-ok-habit trimmed unicode title', v_resp -> 'results' -> 2 -> 'canonical' -> 'title', '"Morning Run"'::jsonb);
  PERFORM pg_temp.assert_eq('ev-ok-habit whitespace desc -> null', v_resp -> 'results' -> 2 -> 'canonical' -> 'description', 'null'::jsonb);
  PERFORM pg_temp.assert_eq('ev-bad-date status', v_resp -> 'results' -> 3 -> 'error_code', '"invalid_payload"'::jsonb);

  SELECT server_rev INTO v_rev_1 FROM public.habits WHERE id = 'h-iso';

  -- Replay same event_id: must return duplicate with stored canonical and NOT bump server_rev
  v_replay := public.sync_push(
    'KEY_ALICE_ACTIVE_00000000000000000000000001',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', 'ev-ok-habit',
        'entity_type', 'habit',
        'entity_id', 'h-iso',
        'operation', 'upsert',
        'payload', '{}'::jsonb,
        'created_at', '2026-12-02T08:00:00.000Z'
      )
    )
  );

  PERFORM pg_temp.assert_eq('duplicate replay status', v_replay -> 'results' -> 0 -> 'status', '"duplicate"'::jsonb);
  PERFORM pg_temp.assert_eq('duplicate replay canonical matches', v_replay -> 'results' -> 0 -> 'canonical', v_resp -> 'results' -> 2 -> 'canonical');
  PERFORM pg_temp.assert_eq('duplicate replay high water 0', v_replay -> 'server_rev_high_water', '0'::jsonb);
  PERFORM pg_temp.assert_true('duplicate replay did not bump server_rev', (SELECT server_rev = v_rev_1 FROM public.habits WHERE id = 'h-iso'));
END $$;

-- Bob attempts ownership violations against Alice's event_id and habit id
SELECT pg_temp.as_user('bbbb0000-0000-0000-0000-000000000002');
DO $$
DECLARE
  v_resp jsonb;
BEGIN
  v_resp := public.sync_push(
    'KEY_BOB_ACTIVE_0000000000000000000000000002',
    jsonb_build_array(
      jsonb_build_object(
        'event_id', 'ev-ok-habit',
        'entity_type', 'habit',
        'entity_id', 'h-bob',
        'operation', 'upsert',
        'payload', '{}'::jsonb,
        'created_at', '2026-12-02T08:00:00.000Z'
      ),
      jsonb_build_object(
        'event_id', 'ev-bob-collide-habit',
        'entity_type', 'habit',
        'entity_id', 'h-iso',
        'operation', 'upsert',
        'payload', jsonb_build_object(
          'id', 'h-iso',
          'title', 'Stolen',
          'description', NULL,
          'icon_key', 'run',
          'color_key', 'ocean',
          'frequency_type', 'daily',
          'target_days_per_week', 7,
          'rest_days_per_week', 0,
          'initial_shields', 1,
          'shields_remaining', 1,
          'created_at', '2026-12-01T08:00:00.000Z',
          'updated_at', '2026-12-09T08:00:00.000Z',
          'archived_at', NULL,
          'deleted_at', NULL
        ),
        'created_at', '2026-12-09T08:00:00.000Z'
      ),
      jsonb_build_object(
        'event_id', 'ev-bob-profile-alice',
        'entity_type', 'profile',
        'entity_id', 'aaaa0000-0000-0000-0000-000000000001',
        'operation', 'upsert',
        'payload', jsonb_build_object('visibility_tier', 'public', 'updated_at', '2026-12-09T08:00:00.000Z'),
        'created_at', '2026-12-09T08:00:00.000Z'
      )
    )
  );
  PERFORM pg_temp.assert_eq('cross-user event_id rejected', v_resp -> 'results' -> 0 -> 'error_code', '"ownership_violation"'::jsonb);
  PERFORM pg_temp.assert_eq('cross-user event_id no leak', v_resp -> 'results' -> 0 -> 'canonical', 'null'::jsonb);
  PERFORM pg_temp.assert_eq('cross-user habit id rejected', v_resp -> 'results' -> 1 -> 'error_code', '"ownership_violation"'::jsonb);
  PERFORM pg_temp.assert_eq('cross-user profile rejected', v_resp -> 'results' -> 2 -> 'error_code', '"ownership_violation"'::jsonb);
END $$;

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 4. Deterministic merge parity tests (matching test/fixtures/sync_merge_vectors.json)
-- ---------------------------------------------------------------------------
-- Helper: runs a pair of events (a then b) as alice and returns final canonical of b.
-- Uses valid allowlisted icon_key/color_key in place of fixture placeholder strings.
SELECT pg_temp.reset_user_rows('aaaa0000-0000-0000-0000-000000000001');

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('aaaa0000-0000-0000-0000-000000000001');

DO $$
DECLARE
  v_key CONSTANT text := 'KEY_ALICE_ACTIVE_00000000000000000000000001';
  v_r jsonb;

  -- Helper habit payloads matching sync_merge_vectors.json (icon/color mapped to Slice 1 allowlist)
  v_h1_local jsonb := '{"id":"habit-1","title":"Morning Walk","description":"10 minutes","icon_key":"walk","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":2,"shields_remaining":2,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-02T08:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;
  v_h1_inc   jsonb := '{"id":"habit-1","title":"Morning Run","description":"20 minutes","icon_key":"run","color_key":"forest","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":2,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-03T08:00:00.000Z","archived_at":null,"deleted_at":null,"habit_kind":"standard"}'::jsonb;

  v_h2_local jsonb := '{"id":"habit-2","title":"Server Title","description":null,"icon_key":"book","color_key":"sunset","frequency_type":"weekly","target_days_per_week":4,"rest_days_per_week":3,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-05T10:00:00.000Z","archived_at":null,"deleted_at":null,"habit_kind":"standard"}'::jsonb;
  v_h2_inc   jsonb := '{"id":"habit-2","title":"Incoming Title","description":"Updated","icon_key":"book","color_key":"violet","frequency_type":"weekly","target_days_per_week":4,"rest_days_per_week":3,"initial_shields":1,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-05T10:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;

  v_h3_local jsonb := '{"id":"habit-3","title":"Old Name","description":null,"icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-04T09:00:00.000Z","archived_at":null,"deleted_at":"2026-12-04T09:00:00.000Z"}'::jsonb;
  v_h3_inc   jsonb := '{"id":"habit-3","title":"New Name","description":"Audit update","icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;
  v_h3_exp   jsonb := '{"id":"habit-3","title":"New Name","description":"Audit update","icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","archived_at":null,"deleted_at":"2026-12-04T09:00:00.000Z","habit_kind":"standard"}'::jsonb;

  v_h4_local jsonb := '{"id":"habit-4","title":"Meditate","description":null,"icon_key":"meditate","color_key":"violet","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-05T08:00:00.000Z","archived_at":"2026-12-05T08:00:00.000Z","deleted_at":null}'::jsonb;
  v_h4_inc   jsonb := '{"id":"habit-4","title":"Meditate","description":null,"icon_key":"meditate","color_key":"violet","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-07T08:00:00.000Z","archived_at":null,"deleted_at":null,"habit_kind":"standard"}'::jsonb;

  v_h5_local jsonb := '{"id":"habit-5","title":"Stretch","description":null,"icon_key":"gym","color_key":"ember","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-05T08:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;
  v_h5_inc   jsonb := '{"id":"habit-5","title":"Stretch","description":null,"icon_key":"gym","color_key":"ember","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-08T08:00:00.000Z","archived_at":"2026-12-08T08:00:00.000Z","deleted_at":null,"habit_kind":"standard"}'::jsonb;
BEGIN
  -- HABIT: lww_newer_incoming_wins (normal & permuted)
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h1-a1','entity_type','habit','entity_id','habit-1','operation','upsert','payload',v_h1_local,'created_at','2026-12-02T08:00:00.000Z'),
    jsonb_build_object('event_id','h1-a2','entity_type','habit','entity_id','habit-1','operation','upsert','payload',v_h1_inc,'created_at','2026-12-03T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit lww normal', v_r->'results'->1->'canonical', v_h1_inc);

  -- HABIT: tie_keeps_existing
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h2-a1','entity_type','habit','entity_id','habit-2','operation','upsert','payload',v_h2_local,'created_at','2026-12-05T10:00:00.000Z'),
    jsonb_build_object('event_id','h2-a2','entity_type','habit','entity_id','habit-2','operation','upsert','payload',v_h2_inc,'created_at','2026-12-05T10:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit tie keeps server', v_r->'results'->1->'canonical', v_h2_local);

  -- HABIT: monotonic_earliest_deleted_at_never_clears
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h3-a1','entity_type','habit','entity_id','habit-3','operation','upsert','payload',v_h3_local,'created_at','2026-12-04T09:00:00.000Z'),
    jsonb_build_object('event_id','h3-a2','entity_type','habit','entity_id','habit-3','operation','upsert','payload',v_h3_inc,'created_at','2026-12-06T09:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit monotonic deleted_at normal', v_r->'results'->1->'canonical', v_h3_exp);

  -- HABIT: restore clears archived_at
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h4-a1','entity_type','habit','entity_id','habit-4','operation','upsert','payload',v_h4_local,'created_at','2026-12-05T08:00:00.000Z'),
    jsonb_build_object('event_id','h4-a2','entity_type','habit','entity_id','habit-4','operation','upsert','payload',v_h4_inc,'created_at','2026-12-07T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit restore normal', v_r->'results'->1->'canonical', v_h4_inc);

  -- HABIT: archive sets archived_at
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h5-a1','entity_type','habit','entity_id','habit-5','operation','upsert','payload',v_h5_local,'created_at','2026-12-05T08:00:00.000Z'),
    jsonb_build_object('event_id','h5-a2','entity_type','habit','entity_id','habit-5','operation','upsert','payload',v_h5_inc,'created_at','2026-12-08T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit archive normal', v_r->'results'->1->'canonical', v_h5_inc);

  -- HABIT: explicit delete op without deleted_at sets event.created_at
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','h5-del','entity_type','habit','entity_id','habit-5','operation','delete','payload',v_h5_inc,'created_at','2026-12-09T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit explicit delete sets deleted_at', v_r->'results'->0->'canonical'->'deleted_at', '"2026-12-09T08:00:00.000Z"'::jsonb);
END $$;

-- Permuted habit vectors (using bob)
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('bbbb0000-0000-0000-0000-000000000002');
DO $$
DECLARE
  v_key CONSTANT text := 'KEY_BOB_ACTIVE_0000000000000000000000000002';
  v_r jsonb;
  v_h1_local jsonb := '{"id":"hb-1","title":"Morning Walk","description":"10 minutes","icon_key":"walk","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":2,"shields_remaining":2,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-02T08:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;
  v_h1_inc   jsonb := '{"id":"hb-1","title":"Morning Run","description":"20 minutes","icon_key":"run","color_key":"forest","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":2,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-03T08:00:00.000Z","archived_at":null,"deleted_at":null,"habit_kind":"standard"}'::jsonb;
  v_h3_local jsonb := '{"id":"hb-3","title":"Old Name","description":null,"icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-04T09:00:00.000Z","archived_at":null,"deleted_at":"2026-12-04T09:00:00.000Z"}'::jsonb;
  v_h3_inc   jsonb := '{"id":"hb-3","title":"New Name","description":"Audit update","icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb;
  v_h3_exp   jsonb := '{"id":"hb-3","title":"New Name","description":"Audit update","icon_key":"water","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":0,"shields_remaining":0,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","archived_at":null,"deleted_at":"2026-12-04T09:00:00.000Z","habit_kind":"standard"}'::jsonb;
BEGIN
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','hb1-p1','entity_type','habit','entity_id','hb-1','operation','upsert','payload',v_h1_inc,'created_at','2026-12-03T08:00:00.000Z'),
    jsonb_build_object('event_id','hb1-p2','entity_type','habit','entity_id','hb-1','operation','upsert','payload',v_h1_local,'created_at','2026-12-02T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit lww permuted', v_r->'results'->1->'canonical', v_h1_inc);

  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','hb3-p1','entity_type','habit','entity_id','hb-3','operation','upsert','payload',v_h3_inc,'created_at','2026-12-06T09:00:00.000Z'),
    jsonb_build_object('event_id','hb3-p2','entity_type','habit','entity_id','hb-3','operation','upsert','payload',v_h3_local,'created_at','2026-12-04T09:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('habit monotonic deleted_at permuted', v_r->'results'->1->'canonical', v_h3_exp);
END $$;

-- PAUSE PERIOD, PAUSE NORMALIZATION, CHECK_IN, SHIELD_USAGE, BADGE_UNLOCK, PROFILE parity
RESET ROLE;
SELECT pg_temp.reset_user_rows('aaaa0000-0000-0000-0000-000000000001');
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('aaaa0000-0000-0000-0000-000000000001');

DO $$
DECLARE
  v_key CONSTANT text := 'KEY_ALICE_ACTIVE_00000000000000000000000001';
  v_r jsonb;
  v_p1_closed jsonb := '{"id":"pause-1","habit_id":"habit-x","start_date":"2026-12-02","end_date":"2026-12-05","started_at":"2026-12-02T09:00:00.000Z","ended_at":"2026-12-05T09:00:00.000Z","created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p1_open   jsonb := '{"id":"pause-1","habit_id":"habit-x","start_date":"2026-12-02","end_date":null,"started_at":"2026-12-02T09:00:00.000Z","ended_at":null,"created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p2_late   jsonb := '{"id":"pause-2","habit_id":"habit-x","start_date":"2026-12-02","end_date":"2026-12-08","started_at":"2026-12-02T09:00:00.000Z","ended_at":"2026-12-08T12:00:00.000Z","created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p2_early  jsonb := '{"id":"pause-2","habit_id":"habit-x","start_date":"2026-12-02","end_date":"2026-12-06","started_at":"2026-12-02T09:00:00.000Z","ended_at":"2026-12-06T12:00:00.000Z","created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p3_late_d jsonb := '{"id":"pause-3","habit_id":"habit-x","start_date":"2026-12-02","end_date":"2026-12-07","started_at":"2026-12-02T09:00:00.000Z","ended_at":"2026-12-07T12:00:00.000Z","created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p3_earlyd jsonb := '{"id":"pause-3","habit_id":"habit-x","start_date":"2026-12-02","end_date":"2026-12-05","started_at":"2026-12-02T09:00:00.000Z","ended_at":"2026-12-07T12:00:00.000Z","created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p4_base   jsonb := '{"id":"pause-4","habit_id":"habit-x","start_date":"2026-12-02","end_date":null,"started_at":"2026-12-02T09:00:00.000Z","ended_at":null,"created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p4_bad_sd jsonb := '{"id":"pause-4","habit_id":"habit-x","start_date":"2026-12-03","end_date":null,"started_at":"2026-12-02T09:00:00.000Z","ended_at":null,"created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
  v_p4_bad_hi jsonb := '{"id":"pause-4","habit_id":"habit-99","start_date":"2026-12-02","end_date":null,"started_at":"2026-12-02T09:00:00.000Z","ended_at":null,"created_at":"2026-12-02T09:00:00.000Z"}'::jsonb;
BEGIN
  -- Pause monotonic close, earlier ended_at, tie end_date, immutable mismatches
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','p1-1','entity_type','habit_pause_period','entity_id','pause-1','operation','upsert','payload',v_p1_closed,'created_at','2026-12-05T09:00:00.000Z'),
    jsonb_build_object('event_id','p1-2','entity_type','habit_pause_period','entity_id','pause-1','operation','upsert','payload',v_p1_open,'created_at','2026-12-05T10:00:00.000Z'),
    jsonb_build_object('event_id','p2-1','entity_type','habit_pause_period','entity_id','pause-2','operation','upsert','payload',v_p2_late,'created_at','2026-12-08T12:00:00.000Z'),
    jsonb_build_object('event_id','p2-2','entity_type','habit_pause_period','entity_id','pause-2','operation','upsert','payload',v_p2_early,'created_at','2026-12-06T12:00:00.000Z'),
    jsonb_build_object('event_id','p3-1','entity_type','habit_pause_period','entity_id','pause-3','operation','upsert','payload',v_p3_late_d,'created_at','2026-12-07T12:00:00.000Z'),
    jsonb_build_object('event_id','p3-2','entity_type','habit_pause_period','entity_id','pause-3','operation','upsert','payload',v_p3_earlyd,'created_at','2026-12-07T12:00:00.000Z'),
    jsonb_build_object('event_id','p4-1','entity_type','habit_pause_period','entity_id','pause-4','operation','upsert','payload',v_p4_base,'created_at','2026-12-02T09:00:00.000Z'),
    jsonb_build_object('event_id','p4-2','entity_type','habit_pause_period','entity_id','pause-4','operation','upsert','payload',v_p4_bad_sd,'created_at','2026-12-02T09:00:00.000Z'),
    jsonb_build_object('event_id','p4-3','entity_type','habit_pause_period','entity_id','pause-4','operation','upsert','payload',v_p4_bad_hi,'created_at','2026-12-02T09:00:00.000Z'),
    jsonb_build_object('event_id','p4-del','entity_type','habit_pause_period','entity_id','pause-4','operation','delete','payload',v_p4_base,'created_at','2026-12-02T09:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('pause monotonic close', v_r->'results'->1->'canonical', v_p1_closed);
  PERFORM pg_temp.assert_eq('pause earlier ended_at', v_r->'results'->3->'canonical', v_p2_early);
  PERFORM pg_temp.assert_eq('pause tie end_date', v_r->'results'->5->'canonical', v_p3_earlyd);
  PERFORM pg_temp.assert_eq('pause immutable start_date', v_r->'results'->7->'error_code', '"invalid_payload"'::jsonb);
  PERFORM pg_temp.assert_eq('pause immutable habit_id', v_r->'results'->8->'error_code', '"invalid_payload"'::jsonb);
  PERFORM pg_temp.assert_eq('pause delete rejected', v_r->'results'->9->'error_code', '"invalid_operation"'::jsonb);

  -- Pause normalization: open pause arrives first, then active habit arrives -> pause closed!
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','pn-1','entity_type','habit_pause_period','entity_id','pause-open-1','operation','upsert','payload','{"id":"pause-open-1","habit_id":"h-norm-active","start_date":"2026-12-04","end_date":null,"started_at":"2026-12-04T08:00:00.000Z","ended_at":null,"created_at":"2026-12-04T08:00:00.000Z"}'::jsonb,'created_at','2026-12-04T08:00:00.000Z'),
    jsonb_build_object('event_id','pn-2','entity_type','habit','entity_id','h-norm-active','operation','upsert','payload','{"id":"h-norm-active","title":"Run","description":null,"icon_key":"run","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-10T12:00:00.000Z","archived_at":null,"deleted_at":null}'::jsonb,'created_at','2026-12-10T12:00:00.000Z'),
    -- Second open pause arriving AFTER active habit must also close immediately!
    jsonb_build_object('event_id','pn-3','entity_type','habit_pause_period','entity_id','pause-open-2','operation','upsert','payload','{"id":"pause-open-2","habit_id":"h-norm-active","start_date":"2026-12-05","end_date":null,"started_at":"2026-12-05T08:00:00.000Z","ended_at":null,"created_at":"2026-12-05T08:00:00.000Z"}'::jsonb,'created_at','2026-12-05T08:00:00.000Z'),
    -- Archived habit preserves open pause!
    jsonb_build_object('event_id','pn-4','entity_type','habit','entity_id','h-norm-arch','operation','upsert','payload','{"id":"h-norm-arch","title":"Run Arch","description":null,"icon_key":"run","color_key":"ocean","frequency_type":"daily","target_days_per_week":7,"rest_days_per_week":0,"initial_shields":1,"shields_remaining":1,"created_at":"2026-12-01T08:00:00.000Z","updated_at":"2026-12-10T12:00:00.000Z","archived_at":"2026-12-10T12:00:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-10T12:00:00.000Z'),
    jsonb_build_object('event_id','pn-5','entity_type','habit_pause_period','entity_id','pause-arch-open','operation','upsert','payload','{"id":"pause-arch-open","habit_id":"h-norm-arch","start_date":"2026-12-04","end_date":null,"started_at":"2026-12-04T08:00:00.000Z","ended_at":null,"created_at":"2026-12-04T08:00:00.000Z"}'::jsonb,'created_at','2026-12-04T08:00:00.000Z')
  ));
  PERFORM pg_temp.assert_true(
    'active habit closes previously open pause',
    EXISTS (
      SELECT 1 FROM public.habit_pause_periods
      WHERE id = 'pause-open-1'
        AND end_date = DATE '2026-12-04'
        AND ended_at = '2026-12-10T12:00:00.000Z'::timestamptz
    )
  );
  PERFORM pg_temp.assert_eq('pause arriving after active habit closed', v_r->'results'->2->'canonical'->'end_date', '"2026-12-05"'::jsonb);
  PERFORM pg_temp.assert_eq('pause arriving after active habit ended_at', v_r->'results'->2->'canonical'->'ended_at', '"2026-12-10T12:00:00.000Z"'::jsonb);
  PERFORM pg_temp.assert_eq('archived habit preserves open pause', v_r->'results'->4->'canonical'->'end_date', 'null'::jsonb);

  -- CHECK_IN parity (same_key_lww, tombstone_beats_older_active, resurrection, tie tombstone wins)
  v_r := public.sync_push(v_key, jsonb_build_array(
    -- 1. same_key_lww_and_min_id_created_max_updated (PK ci-z -> ci-a!)
    jsonb_build_object('event_id','ci1-1','entity_type','check_in','entity_id','ci-z','operation','upsert','payload','{"id":"ci-z","habit_id":"habit-1","local_date":"2026-12-05","note":"First note","created_at":"2026-12-05T08:00:00.000Z","updated_at":"2026-12-05T09:00:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-05T09:00:00.000Z'),
    jsonb_build_object('event_id','ci1-2','entity_type','check_in','entity_id','ci-a','operation','upsert','payload','{"id":"ci-a","habit_id":"habit-1","local_date":"2026-12-05","note":"Updated note","created_at":"2026-12-05T07:30:00.000Z","updated_at":"2026-12-05T10:00:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-05T10:00:00.000Z'),
    -- 2. tombstone_beats_older_active
    jsonb_build_object('event_id','ci2-1','entity_type','check_in','entity_id','ci-b6','operation','upsert','payload','{"id":"ci-b6","habit_id":"habit-1","local_date":"2026-12-06","note":"Done!","created_at":"2026-12-06T08:00:00.000Z","updated_at":"2026-12-06T08:30:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-06T08:30:00.000Z'),
    jsonb_build_object('event_id','ci2-2','entity_type','check_in','entity_id','ci-a6','operation','upsert','payload','{"id":"ci-a6","habit_id":"habit-1","local_date":"2026-12-06","note":"Done!","created_at":"2026-12-06T07:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","deleted_at":"2026-12-06T09:00:00.000Z"}'::jsonb,'created_at','2026-12-06T09:00:00.000Z'),
    -- 3. resurrection_beats_older_tombstone
    jsonb_build_object('event_id','ci3-1','entity_type','check_in','entity_id','ci-a7','operation','upsert','payload','{"id":"ci-a7","habit_id":"habit-1","local_date":"2026-12-07","note":"Undone","created_at":"2026-12-07T07:00:00.000Z","updated_at":"2026-12-07T08:00:00.000Z","deleted_at":"2026-12-07T08:00:00.000Z"}'::jsonb,'created_at','2026-12-07T08:00:00.000Z'),
    jsonb_build_object('event_id','ci3-2','entity_type','check_in','entity_id','ci-z7','operation','upsert','payload','{"id":"ci-z7","habit_id":"habit-1","local_date":"2026-12-07","note":"Checked back in","created_at":"2026-12-07T07:30:00.000Z","updated_at":"2026-12-07T11:00:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-07T11:00:00.000Z'),
    -- 4. exact_updated_at_tie_tombstone_wins
    jsonb_build_object('event_id','ci4-1','entity_type','check_in','entity_id','ci-b8','operation','upsert','payload','{"id":"ci-b8","habit_id":"habit-1","local_date":"2026-12-08","note":"Active note","created_at":"2026-12-08T08:00:00.000Z","updated_at":"2026-12-08T10:00:00.000Z","deleted_at":null}'::jsonb,'created_at','2026-12-08T10:00:00.000Z'),
    jsonb_build_object('event_id','ci4-2','entity_type','check_in','entity_id','ci-a8','operation','upsert','payload','{"id":"ci-a8","habit_id":"habit-1","local_date":"2026-12-08","note":"Deleted note","created_at":"2026-12-08T07:00:00.000Z","updated_at":"2026-12-08T10:00:00.000Z","deleted_at":"2026-12-08T10:00:00.000Z"}'::jsonb,'created_at','2026-12-08T10:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('check_in lww min id', v_r->'results'->1->'canonical', '{"id":"ci-a","habit_id":"habit-1","local_date":"2026-12-05","note":"Updated note","created_at":"2026-12-05T07:30:00.000Z","updated_at":"2026-12-05T10:00:00.000Z","deleted_at":null}'::jsonb);
  PERFORM pg_temp.assert_eq('check_in tombstone beats active', v_r->'results'->3->'canonical', '{"id":"ci-a6","habit_id":"habit-1","local_date":"2026-12-06","note":"Done!","created_at":"2026-12-06T07:00:00.000Z","updated_at":"2026-12-06T09:00:00.000Z","deleted_at":"2026-12-06T09:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('check_in resurrection', v_r->'results'->5->'canonical', '{"id":"ci-a7","habit_id":"habit-1","local_date":"2026-12-07","note":"Checked back in","created_at":"2026-12-07T07:00:00.000Z","updated_at":"2026-12-07T11:00:00.000Z","deleted_at":null}'::jsonb);
  PERFORM pg_temp.assert_eq('check_in tie tombstone wins', v_r->'results'->7->'canonical', '{"id":"ci-a8","habit_id":"habit-1","local_date":"2026-12-08","note":"Deleted note","created_at":"2026-12-08T07:00:00.000Z","updated_at":"2026-12-08T10:00:00.000Z","deleted_at":"2026-12-08T10:00:00.000Z"}'::jsonb);

  -- SHIELD_USAGE parity (newer upsert tombstone, explicit delete, reactivation, tie tombstone wins)
  v_r := public.sync_push(v_key, jsonb_build_array(
    -- 1. newer_delete_tombstone_beats_older_upsert (upsert with deleted_at)
    jsonb_build_object('event_id','sh1-1','entity_type','shield_usage','entity_id','sh-z','operation','upsert','payload','{"id":"sh-z","habit_id":"habit-1","covered_date":"2026-12-04","reason":"missed_day","created_at":"2026-12-04T23:00:00.000Z"}'::jsonb,'created_at','2026-12-04T23:00:00.000Z'),
    jsonb_build_object('event_id','sh1-2','entity_type','shield_usage','entity_id','sh-a','operation','upsert','payload','{"id":"sh-a","habit_id":"habit-1","covered_date":"2026-12-04","reason":"missed_day","created_at":"2026-12-04T22:00:00.000Z","deleted_at":"2026-12-05T08:00:00.000Z"}'::jsonb,'created_at','2026-12-05T08:00:00.000Z'),
    -- 2. explicit_delete_without_deleted_at_uses_event_created_at
    jsonb_build_object('event_id','shd-1','entity_type','shield_usage','entity_id','sh-dz','operation','upsert','payload','{"id":"sh-dz","habit_id":"habit-1","covered_date":"2026-12-03","reason":"missed_day","created_at":"2026-12-03T23:00:00.000Z"}'::jsonb,'created_at','2026-12-03T23:00:00.000Z'),
    jsonb_build_object('event_id','shd-2','entity_type','shield_usage','entity_id','sh-da','operation','delete','payload','{"id":"sh-da","habit_id":"habit-1","covered_date":"2026-12-03","reason":"missed_day","created_at":"2026-12-03T22:00:00.000Z"}'::jsonb,'created_at','2026-12-04T08:00:00.000Z'),
    -- 3. newer_upsert_reactivates_older_tombstone
    jsonb_build_object('event_id','sh2-1','entity_type','shield_usage','entity_id','sh-a5','operation','upsert','payload','{"id":"sh-a5","habit_id":"habit-1","covered_date":"2026-12-05","reason":"missed_day","created_at":"2026-12-05T08:00:00.000Z","deleted_at":"2026-12-05T09:00:00.000Z"}'::jsonb,'created_at','2026-12-05T09:00:00.000Z'),
    jsonb_build_object('event_id','sh2-2','entity_type','shield_usage','entity_id','sh-z5','operation','upsert','payload','{"id":"sh-z5","habit_id":"habit-1","covered_date":"2026-12-05","reason":"missed_week","created_at":"2026-12-05T10:00:00.000Z"}'::jsonb,'created_at','2026-12-05T10:00:00.000Z'),
    -- 4. exact_mutation_time_tie_tombstone_wins
    jsonb_build_object('event_id','sh3-1','entity_type','shield_usage','entity_id','sh-b6','operation','upsert','payload','{"id":"sh-b6","habit_id":"habit-1","covered_date":"2026-12-06","reason":"missed_day","created_at":"2026-12-06T10:00:00.000Z"}'::jsonb,'created_at','2026-12-06T10:00:00.000Z'),
    jsonb_build_object('event_id','sh3-2','entity_type','shield_usage','entity_id','sh-a6','operation','upsert','payload','{"id":"sh-a6","habit_id":"habit-1","covered_date":"2026-12-06","reason":"missed_day","created_at":"2026-12-06T09:00:00.000Z","deleted_at":"2026-12-06T10:00:00.000Z"}'::jsonb,'created_at','2026-12-06T10:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('shield newer tombstone', v_r->'results'->1->'canonical', '{"id":"sh-a","habit_id":"habit-1","covered_date":"2026-12-04","reason":"missed_day","created_at":"2026-12-04T22:00:00.000Z","deleted_at":"2026-12-05T08:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('shield explicit delete', v_r->'results'->3->'canonical', '{"id":"sh-da","habit_id":"habit-1","covered_date":"2026-12-03","reason":"missed_day","created_at":"2026-12-03T22:00:00.000Z","deleted_at":"2026-12-04T08:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('shield reactivation', v_r->'results'->5->'canonical', '{"id":"sh-a5","habit_id":"habit-1","covered_date":"2026-12-05","reason":"missed_week","created_at":"2026-12-05T10:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('shield tie tombstone wins', v_r->'results'->7->'canonical', '{"id":"sh-a6","habit_id":"habit-1","covered_date":"2026-12-06","reason":"missed_day","created_at":"2026-12-06T09:00:00.000Z","deleted_at":"2026-12-06T10:00:00.000Z"}'::jsonb);

  -- BADGE_UNLOCK parity
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','b1-1','entity_type','badge_unlock','entity_id','streak_7','operation','upsert','payload','{"badge_id":"streak_7","habit_id":"habit-b","unlocked_at":"2026-12-10T10:00:00.000Z"}'::jsonb,'created_at','2026-12-10T10:00:00.000Z'),
    jsonb_build_object('event_id','b1-2','entity_type','badge_unlock','entity_id','streak_7','operation','upsert','payload','{"badge_id":"streak_7","habit_id":"habit-z","unlocked_at":"2026-12-08T10:00:00.000Z"}'::jsonb,'created_at','2026-12-08T10:00:00.000Z'),
    jsonb_build_object('event_id','b2-1','entity_type','badge_unlock','entity_id','streak_30','operation','upsert','payload','{"badge_id":"streak_30","habit_id":"habit-b","unlocked_at":"2026-12-15T10:00:00.000Z"}'::jsonb,'created_at','2026-12-15T10:00:00.000Z'),
    jsonb_build_object('event_id','b2-2','entity_type','badge_unlock','entity_id','streak_30','operation','upsert','payload','{"badge_id":"streak_30","habit_id":"habit-a","unlocked_at":"2026-12-15T10:00:00.000Z"}'::jsonb,'created_at','2026-12-15T10:00:00.000Z'),
    jsonb_build_object('event_id','b3-1','entity_type','badge_unlock','entity_id','first_checkin','operation','upsert','payload','{"badge_id":"first_checkin","habit_id":null,"unlocked_at":"2026-12-01T10:00:00.000Z"}'::jsonb,'created_at','2026-12-01T10:00:00.000Z'),
    jsonb_build_object('event_id','b3-2','entity_type','badge_unlock','entity_id','first_checkin','operation','upsert','payload','{"badge_id":"first_checkin","habit_id":"habit-x","unlocked_at":"2026-12-01T10:00:00.000Z"}'::jsonb,'created_at','2026-12-01T10:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('badge earliest unlocked_at', v_r->'results'->1->'canonical', '{"badge_id":"streak_7","habit_id":"habit-z","unlocked_at":"2026-12-08T10:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('badge tie smallest habit_id', v_r->'results'->3->'canonical', '{"badge_id":"streak_30","habit_id":"habit-a","unlocked_at":"2026-12-15T10:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('badge tie null last', v_r->'results'->5->'canonical', '{"badge_id":"first_checkin","habit_id":"habit-x","unlocked_at":"2026-12-01T10:00:00.000Z"}'::jsonb);

  -- PROFILE visibility_tier LWW + identity fields untouched
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object('event_id','pr-1','entity_type','profile','entity_id','aaaa0000-0000-0000-0000-000000000001','operation','upsert','payload','{"visibility_tier":"public","updated_at":"2026-12-05T10:00:00.000Z","display_handle":"Spoofed-Handle"}'::jsonb,'created_at','2026-12-05T10:00:00.000Z'),
    jsonb_build_object('event_id','pr-2','entity_type','profile','entity_id','aaaa0000-0000-0000-0000-000000000001','operation','upsert','payload','{"visibility_tier":"anonymous","updated_at":"2026-12-05T10:00:00.000Z"}'::jsonb,'created_at','2026-12-05T10:00:00.000Z'),
    jsonb_build_object('event_id','pr-del','entity_type','profile','entity_id','aaaa0000-0000-0000-0000-000000000001','operation','delete','payload','{"visibility_tier":"anonymous","updated_at":"2026-12-06T10:00:00.000Z"}'::jsonb,'created_at','2026-12-06T10:00:00.000Z')
  ));
  PERFORM pg_temp.assert_eq('profile lww newer wins', v_r->'results'->0->'canonical', '{"visibility_tier":"public","updated_at":"2026-12-05T10:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('profile tie keeps server', v_r->'results'->1->'canonical', '{"visibility_tier":"public","updated_at":"2026-12-05T10:00:00.000Z"}'::jsonb);
  PERFORM pg_temp.assert_eq('profile delete rejected', v_r->'results'->2->'error_code', '"invalid_operation"'::jsonb);
  PERFORM pg_temp.assert_true('profile display_handle never spoofed', (SELECT display_handle = 'Alice-Fox-1111' FROM public.profiles WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001'));
END $$;

-- ---------------------------------------------------------------------------
-- 5. sync_pull pagination, clamp, tombstones, profile inclusion, and isolation
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_key CONSTANT text := 'KEY_ALICE_ACTIVE_00000000000000000000000001';
  v_page jsonb;
  v_cursor bigint := 0;
  v_total_rows integer := 0;
  v_seen_revs bigint[] := ARRAY[]::bigint[];
  v_rev bigint;
  v_has_more boolean := true;
  v_pages integer := 0;
  v_found_tombstone boolean := false;
BEGIN
  -- Initial pull with limit=0 (must clamp to 1) includes profile
  v_page := public.sync_pull(v_key, 0, 0);
  PERFORM pg_temp.assert_eq('p_limit=0 clamps to 1 row', to_jsonb(jsonb_array_length(v_page->'rows')), '1'::jsonb);
  PERFORM pg_temp.assert_eq('initial pull includes profile', v_page->'profile'->'display_handle', '"Alice-Fox-1111"'::jsonb);
  PERFORM pg_temp.assert_eq('initial pull has_more true', v_page->'has_more', 'true'::jsonb);

  -- Walk all pages with limit=2 and assert strict ordering, no dupes, no skips, tombstone present
  WHILE v_has_more LOOP
    v_pages := v_pages + 1;
    IF v_pages > 100 THEN
      RAISE EXCEPTION 'FAIL [sync_pull pagination]: exceeded 100 pages';
    END IF;

    v_page := public.sync_pull(v_key, v_cursor, 2);
    IF v_pages > 1 AND (v_page->>'profile') IS NOT NULL THEN
      -- profile.server_rev could be > cursor on an earlier page; once past it, must be null
      NULL;
    END IF;

    FOR v_rev IN SELECT (elem->>'server_rev')::bigint FROM jsonb_array_elements(v_page->'rows') AS elem
    LOOP
      PERFORM pg_temp.assert_true('sync_pull rev strictly increasing', v_rev > v_cursor);
      PERFORM pg_temp.assert_true('sync_pull rev not duplicated', NOT (v_rev = ANY(v_seen_revs)));
      v_seen_revs := array_append(v_seen_revs, v_rev);
      v_total_rows := v_total_rows + 1;
    END LOOP;

    IF EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_page->'rows') AS elem
      WHERE elem->>'entity_type' = 'check_in'
        AND elem->'payload'->>'id' = 'ci-a6'
        AND elem->'payload'->>'deleted_at' IS NOT NULL
    ) THEN
      v_found_tombstone := true;
    END IF;

    v_cursor := (v_page->>'next_since_rev')::bigint;
    v_has_more := (v_page->>'has_more')::boolean;
  END LOOP;

  PERFORM pg_temp.assert_true('sync_pull returned tombstone check_in', v_found_tombstone);
  PERFORM pg_temp.assert_true(
    'sync_pull total rows matches DB count across all 5 tables',
    v_total_rows = (
      (SELECT count(*) FROM public.habits WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001') +
      (SELECT count(*) FROM public.habit_pause_periods WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001') +
      (SELECT count(*) FROM public.check_ins WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001') +
      (SELECT count(*) FROM public.shield_usages WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001') +
      (SELECT count(*) FROM public.badge_unlocks WHERE user_id = 'aaaa0000-0000-0000-0000-000000000001')
    )
  );

  -- Pulling past latest_rev returns empty rows, profile = null, next_since_rev = p_since_rev
  v_page := public.sync_pull(v_key, (v_page->>'latest_rev')::bigint, 5000);
  PERFORM pg_temp.assert_eq('catch-up pull empty rows', v_page->'rows', '[]'::jsonb);
  PERFORM pg_temp.assert_eq('catch-up pull has_more false', v_page->'has_more', 'false'::jsonb);
  PERFORM pg_temp.assert_eq('catch-up pull profile null', v_page->'profile', 'null'::jsonb);
END $$;

-- Bob's pull never includes Alice's rows
SELECT pg_temp.as_user('bbbb0000-0000-0000-0000-000000000002');
DO $$
DECLARE
  v_page jsonb;
BEGIN
  v_page := public.sync_pull('KEY_BOB_ACTIVE_0000000000000000000000000002', 0, 500);
  PERFORM pg_temp.assert_eq('bob pull contains only bob 2 habits', to_jsonb(jsonb_array_length(v_page->'rows')), '2'::jsonb);
  PERFORM pg_temp.assert_eq('bob pull profile is bob', v_page->'profile'->'display_handle', '"Bob-Owl-2222"'::jsonb);
END $$;

RESET ROLE;

ROLLBACK;

\echo 'PASS: 002_sync_rpcs_and_parity.sql'
