-- Spec 006 (R4) SQL verification suite for `public.pulse_activity_sync`,
-- `claim_account_merge` date union, and cloud-deletion/RLS contracts.
--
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

-- ---------------------------------------------------------------------------
-- 1. Seed users, profiles, and device identities
-- ---------------------------------------------------------------------------
-- Alice: primary RPC caller
-- Bob: other-user isolation
-- Merged: profile already merged into Alice (account_merged check)
-- Source/Target: claim_account_merge date-union scenario
-- Other: untouched third user for claim merge
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('a1a10000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'act-alice@example.invalid', false, now(), now()),
  ('b2b20000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'act-bob@example.invalid', false, now(), now()),
  ('c3c30000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'act-merged@example.invalid', true, now(), now()),
  ('d4d40000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'act-source@example.invalid', false, now(), now()),
  ('e5e50000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'act-target@example.invalid', false, now(), now()),
  ('f6f60000-0000-0000-0000-000000000006', 'authenticated', 'authenticated', 'act-other@example.invalid', false, now(), now());

UPDATE public.profiles
SET display_handle = 'Act-Alice-1111',
    anonymous_id = 'anon_actalice00001',
    public_key_fingerprint = '1111-1111-1111-1111',
    primary_device_key = repeat('A', 43),
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'a1a10000-0000-0000-0000-000000000001';

UPDATE public.profiles
SET display_handle = 'Act-Bob-2222',
    anonymous_id = 'anon_actbob000002',
    public_key_fingerprint = '2222-2222-2222-2222',
    primary_device_key = repeat('B', 43),
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'b2b20000-0000-0000-0000-000000000002';

UPDATE public.profiles
SET display_handle = 'Act-Merged-3333',
    anonymous_id = 'anon_actmerged03',
    public_key_fingerprint = '3333-3333-3333-3333',
    primary_device_key = repeat('M', 43),
    merged_into_user_id = 'a1a10000-0000-0000-0000-000000000001',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'c3c30000-0000-0000-0000-000000000003';

UPDATE public.profiles
SET display_handle = 'Act-Source-4444',
    anonymous_id = 'anon_actsource04',
    public_key_fingerprint = '4444-4444-4444-4444',
    primary_device_key = repeat('S', 43),
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'd4d40000-0000-0000-0000-000000000004';

UPDATE public.profiles
SET display_handle = 'Act-Target-5555',
    anonymous_id = 'anon_acttarget05',
    public_key_fingerprint = '5555-5555-5555-5555',
    primary_device_key = repeat('T', 43),
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'e5e50000-0000-0000-0000-000000000005';

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
  is_primary, revoked_at, created_at, updated_at
) VALUES
  (repeat('A', 43), 'a1a10000-0000-0000-0000-000000000001', 'anon_actalice00001', '1111-1111-1111-1111', 'Act-Alice-1111', true, NULL, now(), now()),
  (repeat('R', 43), 'a1a10000-0000-0000-0000-000000000001', 'anon_actalice00001', '1111-1111-1111-1111', 'Act-Alice-1111', false, now(), now(), now()),
  (repeat('B', 43), 'b2b20000-0000-0000-0000-000000000002', 'anon_actbob000002', '2222-2222-2222-2222', 'Act-Bob-2222', true, NULL, now(), now()),
  (repeat('M', 43), 'c3c30000-0000-0000-0000-000000000003', 'anon_actmerged03', '3333-3333-3333-3333', 'Act-Merged-3333', true, NULL, now(), now()),
  (repeat('S', 43), 'd4d40000-0000-0000-0000-000000000004', 'anon_actsource04', '4444-4444-4444-4444', 'Act-Source-4444', true, NULL, now(), now()),
  (repeat('T', 43), 'e5e50000-0000-0000-0000-000000000005', 'anon_acttarget05', '5555-5555-5555-5555', 'Act-Target-5555', true, NULL, now(), now());

-- ---------------------------------------------------------------------------
-- 2. Static privilege/contract checks
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'pulse_activity_sync is SECURITY DEFINER with empty search_path and authenticated-only execute',
  (
    SELECT count(*) = 1
       AND bool_and(p.prosecdef)
       AND bool_and(p.proconfig IS NOT NULL)
       AND bool_and(p.proconfig @> ARRAY['search_path=""']::text[])
       AND bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE'))
       AND bool_and(NOT has_function_privilege('anon', p.oid, 'EXECUTE'))
       AND bool_and(NOT EXISTS (
         SELECT 1
         FROM aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) a
         WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
       ))
    FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname = 'pulse_activity_sync'
  )
);

SELECT pg_temp.assert_true(
  'claim_account_merge remains service_role-only execute',
  (
    SELECT count(*) = 1
       AND bool_and(has_function_privilege('service_role', p.oid, 'EXECUTE'))
       AND bool_and(NOT has_function_privilege('authenticated', p.oid, 'EXECUTE'))
       AND bool_and(NOT has_function_privilege('anon', p.oid, 'EXECUTE'))
    FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname = 'claim_account_merge'
  )
);

SELECT pg_temp.assert_true(
  'pulse_activity_days keeps RLS and SELECT-only authenticated privileges',
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.pulse_activity_days'::regclass)
    AND has_table_privilege('authenticated', 'public.pulse_activity_days', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'DELETE')
    AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'SELECT')
);

-- ---------------------------------------------------------------------------
-- 3. anon is denied execute and table access
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT pg_temp.assert_fails_msg(
  'anon denied pulse_activity_sync execute',
  $$SELECT public.pulse_activity_sync(repeat('A', 43), ARRAY[]::date[])$$,
  NULL,
  '42501'
);
SELECT pg_temp.assert_fails_msg(
  'anon denied pulse_activity_days SELECT',
  'SELECT 1 FROM public.pulse_activity_days',
  NULL,
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 4. Auth and active device-binding checks (parity with pulse_push)
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;

SELECT pg_temp.as_user(NULL);
SELECT pg_temp.assert_fails_msg(
  'null auth.uid rejected with auth_required',
  $$SELECT public.pulse_activity_sync(repeat('A', 43), ARRAY[]::date[])$$,
  'auth_required',
  'P0001'
);

SELECT pg_temp.as_user('c3c30000-0000-0000-0000-000000000003');
SELECT pg_temp.assert_fails_msg(
  'merged account rejected with account_merged',
  $$SELECT public.pulse_activity_sync(repeat('M', 43), ARRAY[]::date[])$$,
  'account_merged',
  'P0001'
);

SELECT pg_temp.as_user('a1a10000-0000-0000-0000-000000000001');
SELECT pg_temp.assert_fails_msg(
  'missing device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync(NULL, ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'empty device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync('', ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'whitespace device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync('   ', ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'malformed device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync('not-a-valid-device-key', ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'unbound device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('U', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'revoked device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('R', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'another user active device key rejected with device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('B', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);

-- ---------------------------------------------------------------------------
-- 5. Payload validation, union insert, idempotency, sorted full return
-- ---------------------------------------------------------------------------
DO $do$
DECLARE
  v_alice CONSTANT uuid := 'a1a10000-0000-0000-0000-000000000001';
  v_key CONSTANT text := repeat('A', 43);
  v_res jsonb;
  v_replay jsonb;
  v_today date := (now() AT TIME ZONE 'utc')::date;
  v_before integer;
BEGIN
  -- Empty array on a fresh user returns empty dates and inserts nothing.
  v_res := public.pulse_activity_sync(v_key, ARRAY[]::date[]);
  PERFORM pg_temp.assert_eq(
    'empty array on fresh user returns {"dates": []}',
    v_res,
    '{"dates": []}'::jsonb
  );
  PERFORM pg_temp.assert_true(
    'empty array inserts no rows',
    (SELECT count(*) = 0 FROM public.pulse_activity_days WHERE user_id = v_alice)
  );

  -- First union insert (with duplicate input) returns sorted unique dates.
  v_res := public.pulse_activity_sync(
    v_key,
    ARRAY[DATE '2026-12-20', DATE '2026-12-22', DATE '2026-12-20']::date[]
  );
  PERFORM pg_temp.assert_eq(
    'first sync returns sorted unique dates',
    v_res,
    '{"dates": ["2026-12-20", "2026-12-22"]}'::jsonb
  );
  PERFORM pg_temp.assert_true(
    'first sync stored exactly two rows for caller',
    (
      SELECT count(*) = 2
         AND bool_and(user_id = v_alice)
      FROM public.pulse_activity_days
      WHERE user_id = v_alice
    )
  );

  -- Idempotent replay returns identical set and inserts no duplicates.
  v_replay := public.pulse_activity_sync(
    v_key,
    ARRAY[DATE '2026-12-20', DATE '2026-12-22', DATE '2026-12-20']::date[]
  );
  PERFORM pg_temp.assert_eq('idempotent replay returns same dates', v_replay, v_res);
  PERFORM pg_temp.assert_true(
    'idempotent replay keeps row count unchanged',
    (SELECT count(*) = 2 FROM public.pulse_activity_days WHERE user_id = v_alice)
  );

  -- New call unions with prior dates and returns ALL caller dates sorted.
  v_res := public.pulse_activity_sync(
    v_key,
    ARRAY[DATE '2026-12-22', DATE '2026-12-25']::date[]
  );
  PERFORM pg_temp.assert_eq(
    'union call returns prior and new dates sorted',
    v_res,
    '{"dates": ["2026-12-20", "2026-12-22", "2026-12-25"]}'::jsonb
  );

  -- Empty array returns existing dates sorted.
  v_res := public.pulse_activity_sync(v_key, ARRAY[]::date[]);
  PERFORM pg_temp.assert_eq(
    'empty array returns all existing caller dates',
    v_res,
    '{"dates": ["2026-12-20", "2026-12-22", "2026-12-25"]}'::jsonb
  );

  -- Past dates are accepted.
  v_res := public.pulse_activity_sync(v_key, ARRAY[DATE '2000-01-01']::date[]);
  PERFORM pg_temp.assert_true(
    'distant past date accepted and returned first',
    (v_res -> 'dates' -> 0) = '"2000-01-01"'::jsonb
  );

  -- Dates below 0001-01-01 (BC/year 0000) and -infinity are rejected.
  PERFORM pg_temp.assert_fails_msg(
    'BC/year-0000 date rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY[DATE %L, DATE ''0001-01-01'' - 1]::date[])',
      v_key, DATE '2026-11-04'
    ),
    'invalid_payload',
    'P0001'
  );
  PERFORM pg_temp.assert_true(
    'BC-date payload inserted no valid sibling date',
    NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days
      WHERE user_id = v_alice AND activity_date = DATE '2026-11-04'
    )
  );
  PERFORM pg_temp.assert_fails_msg(
    '-infinity date rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY[DATE %L, ''-infinity''::date]::date[])',
      v_key, DATE '2026-11-05'
    ),
    'invalid_payload',
    'P0001'
  );
  PERFORM pg_temp.assert_true(
    '-infinity payload inserted no valid sibling date',
    NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days
      WHERE user_id = v_alice AND activity_date = DATE '2026-11-05'
    )
  );

  -- NULL input array rejected.
  PERFORM pg_temp.assert_fails_msg(
    'NULL input array rejected with invalid_payload',
    format('SELECT public.pulse_activity_sync(%L, NULL::date[])', v_key),
    'invalid_payload',
    'P0001'
  );

  -- NULL element rejected and valid sibling in same payload is not inserted.
  PERFORM pg_temp.assert_fails_msg(
    'NULL element rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY[DATE %L, NULL]::date[])',
      v_key, DATE '2026-11-01'
    ),
    'invalid_payload',
    'P0001'
  );
  PERFORM pg_temp.assert_true(
    'NULL-element payload inserted nothing',
    NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days
      WHERE user_id = v_alice AND activity_date = DATE '2026-11-01'
    )
  );

  -- Multidimensional array rejected.
  PERFORM pg_temp.assert_fails_msg(
    'multidimensional array rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY[ARRAY[DATE %L]])',
      v_key, DATE '2026-11-02'
    ),
    'invalid_payload',
    'P0001'
  );

  -- UTC+1 accepted; UTC+2 rejected (with no partial insert).
  v_res := public.pulse_activity_sync(v_key, ARRAY[v_today + 1]::date[]);
  PERFORM pg_temp.assert_true(
    'UTC+1 date accepted and returned',
    EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(v_res -> 'dates') AS d
      WHERE d = to_char(v_today + 1, 'YYYY-MM-DD')
    )
  );
  PERFORM pg_temp.assert_fails_msg(
    'UTC+2 date rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY[DATE %L, DATE %L]::date[])',
      v_key, DATE '2026-11-03', v_today + 2
    ),
    'invalid_payload',
    'P0001'
  );
  PERFORM pg_temp.assert_true(
    'UTC+2 payload inserted no valid sibling date',
    NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days
      WHERE user_id = v_alice AND activity_date = DATE '2026-11-03'
    )
  );

  -- 1,001 dates rejected; exactly 1,000 accepted.
  PERFORM pg_temp.assert_fails_msg(
    '1001 dates rejected with invalid_payload',
    format(
      'SELECT public.pulse_activity_sync(%L, ARRAY(SELECT DATE %L + g FROM generate_series(0, 1000) AS g)::date[])',
      v_key, DATE '2020-01-01'
    ),
    'invalid_payload',
    'P0001'
  );
  SELECT count(*) INTO v_before
  FROM public.pulse_activity_days
  WHERE user_id = v_alice;
  v_res := public.pulse_activity_sync(
    v_key,
    ARRAY(SELECT DATE '2020-01-01' + g FROM generate_series(0, 999) AS g)::date[]
  );
  PERFORM pg_temp.assert_true(
    'exactly 1000 dates accepted and all stored',
    jsonb_array_length(v_res -> 'dates') = v_before + 1000
      AND (SELECT count(*) = 1000 FROM public.pulse_activity_days
           WHERE user_id = v_alice
             AND activity_date BETWEEN DATE '2020-01-01' AND DATE '2020-01-01' + 999)
  );
  PERFORM pg_temp.assert_true(
    '1000-date response stays sorted ascending',
    (v_res -> 'dates' -> 0) = '"2000-01-01"'::jsonb
      AND (v_res -> 'dates' -> (jsonb_array_length(v_res -> 'dates') - 1))
          = to_jsonb(to_char(v_today + 1, 'YYYY-MM-DD'))
  );

  -- Exact lower boundary 0001-01-01 is accepted and emitted as 4-digit ISO.
  v_res := public.pulse_activity_sync(v_key, ARRAY[DATE '0001-01-01']::date[]);
  PERFORM pg_temp.assert_true(
    'lower boundary 0001-01-01 accepted and returned first',
    (v_res -> 'dates' -> 0) = '"0001-01-01"'::jsonb
  );
END;
$do$;

-- ---------------------------------------------------------------------------
-- 6. Owner-only SELECT and direct-write denial after R4 migration
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'alice SELECT sees only alice rows through RLS',
  (
    SELECT count(*) > 0 AND bool_and(user_id = 'a1a10000-0000-0000-0000-000000000001')
    FROM public.pulse_activity_days
  )
);

SELECT pg_temp.assert_fails_msg(
  'authenticated direct INSERT remains denied',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('a1a10000-0000-0000-0000-000000000001', DATE '2026-12-26')$$,
  NULL,
  '42501'
);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct UPDATE remains denied',
  $$UPDATE public.pulse_activity_days SET activity_date = DATE '2026-12-26'
    WHERE user_id = 'a1a10000-0000-0000-0000-000000000001'$$,
  NULL,
  '42501'
);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct DELETE remains denied',
  $$DELETE FROM public.pulse_activity_days
    WHERE user_id = 'a1a10000-0000-0000-0000-000000000001'$$,
  NULL,
  '42501'
);

-- ---------------------------------------------------------------------------
-- 7. Other-user isolation: Bob only syncs and reads his own dates
-- ---------------------------------------------------------------------------
SELECT pg_temp.as_user('b2b20000-0000-0000-0000-000000000002');

DO $do$
DECLARE
  v_alice CONSTANT uuid := 'a1a10000-0000-0000-0000-000000000001';
  v_bob CONSTANT uuid := 'b2b20000-0000-0000-0000-000000000002';
  v_res jsonb;
BEGIN
  v_res := public.pulse_activity_sync(
    repeat('B', 43),
    ARRAY[DATE '2026-12-29']::date[]
  );
  PERFORM pg_temp.assert_eq(
    'bob sync returns only bob dates',
    v_res,
    '{"dates": ["2026-12-29"]}'::jsonb
  );
  PERFORM pg_temp.assert_true(
    'bob stored only his own row',
    (
      SELECT count(*) = 1 AND bool_and(user_id = v_bob)
      FROM public.pulse_activity_days
    )
  );
  PERFORM pg_temp.assert_true(
    'bob cannot read alice rows',
    (
      SELECT count(*) = 0
      FROM public.pulse_activity_days
      WHERE user_id = v_alice
    )
  );
END;
$do$;

RESET ROLE;

SELECT pg_temp.assert_true(
  'alice rows unaffected by bob sync',
  (
    SELECT count(*) > 0 AND bool_and(user_id = 'a1a10000-0000-0000-0000-000000000001')
    FROM public.pulse_activity_days
    WHERE user_id = 'a1a10000-0000-0000-0000-000000000001'
  )
);

-- ---------------------------------------------------------------------------
-- 8. claim_account_merge unions pulse_activity_days
--    - Existing target dates kept (target-only)
--    - Overlapping date not duplicated
--    - Source-only dates moved to target
--    - Source rows removed
--    - Replay idempotent, merged_counts keys unchanged
--    - Other users untouched
-- ---------------------------------------------------------------------------
INSERT INTO public.pulse_activity_days (user_id, activity_date) VALUES
  ('e5e50000-0000-0000-0000-000000000005', DATE '2026-12-01'),
  ('e5e50000-0000-0000-0000-000000000005', DATE '2026-12-08'),
  ('d4d40000-0000-0000-0000-000000000004', DATE '2026-12-08'),
  ('d4d40000-0000-0000-0000-000000000004', DATE '2026-12-15'),
  ('f6f60000-0000-0000-0000-000000000006', DATE '2026-12-25');

DO $do$
DECLARE
  v_src CONSTANT uuid := 'd4d40000-0000-0000-0000-000000000004';
  v_tgt CONSTANT uuid := 'e5e50000-0000-0000-0000-000000000005';
  v_other CONSTANT uuid := 'f6f60000-0000-0000-0000-000000000006';
  v_merge jsonb;
  v_replay jsonb;
BEGIN
  v_merge := public.claim_account_merge(
    'idem-activity-001',
    v_src,
    v_tgt,
    repeat('S', 43)
  );
  PERFORM pg_temp.assert_eq('claim status claimed', v_merge -> 'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'merged_counts JSON keys unchanged (exact equality)',
    v_merge -> 'merged_counts',
    '{"habits":0,"habit_pause_periods":0,"check_ins":0,"shield_usages":0,"badge_unlocks":0}'::jsonb
  );
  PERFORM pg_temp.assert_true(
    'target gets exact union of target + source dates',
    (
      SELECT count(*) = 3
         AND array_agg(activity_date ORDER BY activity_date) =
             ARRAY[DATE '2026-12-01', DATE '2026-12-08', DATE '2026-12-15']::date[]
      FROM public.pulse_activity_days
      WHERE user_id = v_tgt
    )
  );
  PERFORM pg_temp.assert_true(
    'source activity dates are removed after claim',
    NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_src
    )
  );
  PERFORM pg_temp.assert_true(
    'other user activity dates untouched by claim',
    (
      SELECT count(*) = 1
         AND bool_and(user_id = v_other)
         AND bool_and(activity_date = DATE '2026-12-25')
      FROM public.pulse_activity_days
      WHERE user_id = v_other
    )
  );

  -- Replay with the same idempotency key is idempotent.
  v_replay := public.claim_account_merge(
    'idem-activity-001',
    v_src,
    v_tgt,
    repeat('S', 43)
  );
  PERFORM pg_temp.assert_eq(
    'replay status already_claimed',
    v_replay -> 'status',
    '"already_claimed"'::jsonb
  );
  PERFORM pg_temp.assert_eq(
    'replay keeps exact merged_counts',
    v_replay -> 'merged_counts',
    v_merge -> 'merged_counts'
  );
  PERFORM pg_temp.assert_true(
    'replay keeps target union unchanged without duplicates',
    (
      SELECT count(*) = 3
      FROM public.pulse_activity_days
      WHERE user_id = v_tgt
    )
  );
  PERFORM pg_temp.assert_true(
    'replay keeps source empty and other untouched',
    NOT EXISTS (SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_src)
      AND (SELECT count(*) = 1 FROM public.pulse_activity_days WHERE user_id = v_other)
  );
END;
$do$;

-- Merged source profile can no longer sync activity dates.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('d4d40000-0000-0000-0000-000000000004');
SELECT pg_temp.assert_fails_msg(
  'merged source rejected with account_merged',
  $$SELECT public.pulse_activity_sync(repeat('S', 43), ARRAY[]::date[])$$,
  'account_merged',
  'P0001'
);
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 9. Force-check global grant/RLS state after claim replacement
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'authenticated still has no direct DML on pulse_activity_days',
  NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'DELETE')
);

SELECT pg_temp.assert_true(
  'pulse_activity_sync remains authenticated-only after claim replacement',
  (
    SELECT count(*) = 1
       AND bool_and(has_function_privilege('authenticated', p.oid, 'EXECUTE'))
       AND bool_and(NOT has_function_privilege('anon', p.oid, 'EXECUTE'))
    FROM pg_proc p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname = 'pulse_activity_sync'
  )
);

SELECT pg_temp.assert_true(
  'pulse_activity_days has exactly one owner-only authenticated SELECT policy',
  (
    SELECT count(*) = 1
       AND bool_and(cmd = 'SELECT')
       AND bool_and('authenticated' = ANY(roles))
       AND bool_and(qual LIKE '%auth.uid()%')
       AND bool_and(qual LIKE '%user_id%')
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'pulse_activity_days'
  )
);

ROLLBACK;

\echo 'PASS: 012_reflection_activity_sync.sql'
