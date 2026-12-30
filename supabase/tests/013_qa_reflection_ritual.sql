-- Independent QA suite (Spec 006): habit_kind sync + reflection activity dates.
--
-- Executes inside one transaction and rolls back, so the local dev database
-- remains unchanged after the run.
\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION pg_temp.qa_eq(
  p_label text,
  p_actual jsonb,
  p_expected jsonb
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'FAIL [%]: expected %, got %', p_label, p_expected, p_actual;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.qa_true(
  p_label text,
  p_condition boolean
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_condition IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'FAIL [%]: condition evaluated to %', p_label, p_condition;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.qa_fails(
  p_label text,
  p_sql text,
  p_expected_substr text DEFAULT NULL,
  p_expected_state text DEFAULT NULL
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: statement unexpectedly succeeded', p_label;
EXCEPTION WHEN OTHERS THEN
  IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
    RAISE;
  END IF;
  IF p_expected_state IS NOT NULL AND SQLSTATE <> p_expected_state THEN
    RAISE EXCEPTION 'FAIL [%]: expected SQLSTATE %, got % (%)',
      p_label, p_expected_state, SQLSTATE, SQLERRM;
  END IF;
  IF p_expected_substr IS NOT NULL AND SQLERRM NOT LIKE '%' || p_expected_substr || '%' THEN
    RAISE EXCEPTION 'FAIL [%]: expected message containing %, got %',
      p_label, p_expected_substr, SQLERRM;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.qa_act_as(p_user uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.role', 'authenticated', true);
  PERFORM set_config('request.jwt.claim.sub', COALESCE(p_user::text, ''), true);
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.qa_habit_event(
  p_event_id text,
  p_entity_id text,
  p_title text,
  p_kind jsonb,
  p_updated_at text,
  p_operation text DEFAULT 'upsert'
) RETURNS jsonb LANGUAGE plpgsql AS $$
DECLARE
  v_payload jsonb;
BEGIN
  v_payload := jsonb_build_object(
    'id', p_entity_id,
    'title', p_title,
    'description', NULL,
    'icon_key', 'journal',
    'color_key', 'ocean',
    'frequency_type', 'daily',
    'target_days_per_week', 7,
    'rest_days_per_week', 0,
    'initial_shields', 1,
    'shields_remaining', 1,
    'created_at', '2026-12-01T08:00:00.000Z',
    'updated_at', p_updated_at,
    'archived_at', NULL,
    'deleted_at', NULL
  );
  IF p_kind IS NOT NULL THEN
    v_payload := v_payload || jsonb_build_object('habit_kind', p_kind);
  END IF;
  RETURN jsonb_build_object(
    'event_id', p_event_id,
    'entity_type', 'habit',
    'entity_id', p_entity_id,
    'operation', p_operation,
    'payload', v_payload,
    'created_at', p_updated_at
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- Fixture users (org-scoped random UUIDs, distinct from other suites)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('9a060000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'qa006-alice@example.invalid', false, now(), now()),
  ('9b060000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'qa006-bob@example.invalid', false, now(), now()),
  ('9c060000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'qa006-merged@example.invalid', true, now(), now()),
  ('9d060000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'qa006-source@example.invalid', false, now(), now()),
  ('9e060000-0000-0000-0000-000000000005', 'authenticated', 'authenticated', 'qa006-target@example.invalid', false, now(), now()),
  ('9f060000-0000-0000-0000-000000000006', 'authenticated', 'authenticated', 'qa006-bulk@example.invalid', false, now(), now()),
  ('a0060000-0000-0000-0000-000000000007', 'authenticated', 'authenticated', 'qa006-cascade@example.invalid', true, now(), now());

UPDATE public.profiles SET
  display_handle = 'QA-Alice-0001',
  anonymous_id = 'anon_qa006alice01',
  public_key_fingerprint = 'A061-A061-A061-A061',
  primary_device_key = repeat('Q', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9a060000-0000-0000-0000-000000000001';

UPDATE public.profiles SET
  display_handle = 'QA-Bob-0002',
  anonymous_id = 'anon_qa006bob0002',
  public_key_fingerprint = 'B062-B062-B062-B062',
  primary_device_key = repeat('W', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9b060000-0000-0000-0000-000000000002';

UPDATE public.profiles SET
  display_handle = 'QA-Merged-0003',
  anonymous_id = 'anon_qa006merged3',
  public_key_fingerprint = 'C063-C063-C063-C063',
  primary_device_key = repeat('M', 43),
  merged_into_user_id = '9a060000-0000-0000-0000-000000000001',
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9c060000-0000-0000-0000-000000000003';

UPDATE public.profiles SET
  display_handle = 'QA-Source-0004',
  anonymous_id = 'anon_qa006source4',
  public_key_fingerprint = 'D064-D064-D064-D064',
  primary_device_key = repeat('S', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9d060000-0000-0000-0000-000000000004';

UPDATE public.profiles SET
  display_handle = 'QA-Target-0005',
  anonymous_id = 'anon_qa006target5',
  public_key_fingerprint = 'E065-E065-E065-E065',
  primary_device_key = repeat('T', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9e060000-0000-0000-0000-000000000005';

UPDATE public.profiles SET
  display_handle = 'QA-Bulk-0006',
  anonymous_id = 'anon_qa006bulk06',
  public_key_fingerprint = 'F066-F066-F066-F066',
  primary_device_key = repeat('U', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = '9f060000-0000-0000-0000-000000000006';

UPDATE public.profiles SET
  display_handle = 'QA-Cascade-0007',
  anonymous_id = 'anon_qa006cascade7',
  public_key_fingerprint = 'G067-G067-G067-G067',
  primary_device_key = repeat('Z', 43),
  updated_at = '2026-12-01T00:00:00.000Z'
WHERE user_id = 'a0060000-0000-0000-0000-000000000007';

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint,
  display_handle, is_primary, revoked_at, created_at, updated_at
) VALUES
  (repeat('Q', 43), '9a060000-0000-0000-0000-000000000001', 'anon_qa006alice01', 'A061-A061-A061-A061', 'QA-Alice-0001', true, NULL, now(), now()),
  (repeat('V', 43), '9a060000-0000-0000-0000-000000000001', 'anon_qa006alice01', 'A061-A061-A061-A061', 'QA-Alice-0001', false, now(), now(), now()),
  (repeat('W', 43), '9b060000-0000-0000-0000-000000000002', 'anon_qa006bob0002', 'B062-B062-B062-B062', 'QA-Bob-0002', true, NULL, now(), now()),
  (repeat('M', 43), '9c060000-0000-0000-0000-000000000003', 'anon_qa006merged3', 'C063-C063-C063-C063', 'QA-Merged-0003', true, NULL, now(), now()),
  (repeat('S', 43), '9d060000-0000-0000-0000-000000000004', 'anon_qa006source4', 'D064-D064-D064-D064', 'QA-Source-0004', true, NULL, now(), now()),
  (repeat('T', 43), '9e060000-0000-0000-0000-000000000005', 'anon_qa006target5', 'E065-E065-E065-E065', 'QA-Target-0005', true, NULL, now(), now()),
  (repeat('U', 43), '9f060000-0000-0000-0000-000000000006', 'anon_qa006bulk06', 'F066-F066-F066-F066', 'QA-Bulk-0006', true, NULL, now(), now()),
  (repeat('Z', 43), 'a0060000-0000-0000-0000-000000000007', 'anon_qa006cascade7', 'G067-G067-G067-G067', 'QA-Cascade-0007', true, NULL, now(), now());

-- ---------------------------------------------------------------------------
-- 1. Static schema, RLS and privilege contracts
-- ---------------------------------------------------------------------------
SELECT pg_temp.qa_true(
  'habits.habit_kind is NOT NULL default standard with allowed-value check',
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'habits'
      AND column_name = 'habit_kind'
      AND is_nullable = 'NO'
      AND udt_name = 'text'
      AND column_default LIKE '''standard''%'
  )
  AND EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.habits'::regclass
      AND contype = 'c'
      AND pg_get_constraintdef(oid) ILIKE '%habit_kind%'
      AND pg_get_constraintdef(oid) ILIKE '%standard%'
      AND pg_get_constraintdef(oid) ILIKE '%reflection%'
  )
);

SELECT pg_temp.qa_true(
  'pulse_activity_days has exactly user_id uuid + activity_date date, PK, cascade FK',
  (
    SELECT count(*) = 2
      AND bool_and(is_nullable = 'NO')
      AND bool_and(
        (column_name = 'user_id' AND udt_name = 'uuid')
        OR (column_name = 'activity_date' AND udt_name = 'date')
      )
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'pulse_activity_days'
  )
  AND EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.pulse_activity_days'::regclass
      AND contype = 'p' AND pg_get_constraintdef(oid) ILIKE '%(user_id, activity_date)%'
  )
  AND EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.pulse_activity_days'::regclass
      AND contype = 'f' AND confrelid = 'auth.users'::regclass
      AND confdeltype = 'c'
  )
);

SELECT pg_temp.qa_true(
  'pulse_activity_days RLS enabled with owner-only authenticated SELECT policy and no direct write grants',
  (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.pulse_activity_days'::regclass)
  AND EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'pulse_activity_days'
      AND cmd = 'SELECT' AND 'authenticated' = ANY(roles)
      AND qual ILIKE '%auth.uid()%' AND qual ILIKE '%user_id%'
  )
  AND has_table_privilege('authenticated', 'public.pulse_activity_days', 'SELECT')
  AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'SELECT')
  AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'INSERT')
  AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'UPDATE')
  AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'DELETE')
  AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'INSERT')
  AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'UPDATE')
  AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'DELETE')
);

SELECT pg_temp.qa_true(
  'pulse_activity_sync is SECURITY DEFINER, empty search_path, authenticated-only execute',
  (
    SELECT count(*) = 1
      AND bool_and(prosecdef)
      AND bool_and(proconfig IS NOT NULL)
      AND bool_and(proconfig @> ARRAY['search_path=""']::text[])
      AND bool_and(has_function_privilege('authenticated', oid, 'EXECUTE'))
      AND bool_and(NOT has_function_privilege('anon', oid, 'EXECUTE'))
      AND bool_and(NOT EXISTS (
        SELECT 1 FROM aclexplode(COALESCE(proacl, acldefault('f', proowner))) a
        WHERE a.grantee = 0 AND a.privilege_type = 'EXECUTE'
      ))
    FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace
      AND proname = 'pulse_activity_sync'
      AND pg_get_function_identity_arguments(oid) = 'p_device_public_key text, p_dates date[]'
  )
);

-- ---------------------------------------------------------------------------
-- 2. habits.habit_kind default + CHECK (direct table constraint)
-- ---------------------------------------------------------------------------
INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES (
  'qa006-default-habit', '9f060000-0000-0000-0000-000000000006',
  'QA Default Kind', 'run', 'ember', 'daily', 7, 0,
  '2026-12-30T00:00:00Z', '2026-12-30T00:00:00Z'
);
SELECT pg_temp.qa_true(
  'habit insert without habit_kind defaults to standard',
  (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'qa006-default-habit')
);

SELECT pg_temp.qa_fails(
  'habit_kind CHECK rejects unknown value',
  $$INSERT INTO public.habits (
      id, user_id, title, icon_key, color_key, habit_kind, frequency_type,
      target_days_per_week, rest_days_per_week, created_at, updated_at
    ) VALUES (
      'qa006-bad-kind', '9f060000-0000-0000-0000-000000000006',
      'QA Bad Kind', 'run', 'ember', 'mystery', 'daily', 7, 0,
      '2026-12-30T00:00:00Z', '2026-12-30T00:00:00Z'
    )$$,
  NULL,
  '23514'
);

-- ---------------------------------------------------------------------------
-- 3. pulse_activity_sync auth, payload validation, union/replay (Alice)
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.qa_act_as('9a060000-0000-0000-0000-000000000001');

-- No JWT sub -> auth_required.
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT pg_temp.qa_fails(
  'pulse_activity_sync without auth sub rejects auth_required',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), ARRAY[]::date[])$$,
  'auth_required',
  'P0001'
);

SELECT pg_temp.qa_act_as('9a060000-0000-0000-0000-000000000001');

-- Merged profile -> account_merged.
DO $merged_check$
BEGIN
  PERFORM pg_temp.qa_act_as('9c060000-0000-0000-0000-000000000003');
  PERFORM pg_temp.qa_fails(
    'merged account pulse_activity_sync rejects account_merged',
    $sql$SELECT public.pulse_activity_sync(repeat('M', 43), ARRAY[DATE '2026-12-01'])$sql$,
    'account_merged',
    'P0001'
  );
  PERFORM pg_temp.qa_act_as('9a060000-0000-0000-0000-000000000001');
END $merged_check$;

-- Device binding failures.
SELECT pg_temp.qa_fails(
  'unknown device key rejects device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('X', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'another user device key rejects device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('W', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'revoked device key rejects device_key_not_bound',
  $$SELECT public.pulse_activity_sync(repeat('V', 43), ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'NULL device key rejects device_key_not_bound',
  $$SELECT public.pulse_activity_sync(NULL, ARRAY[]::date[])$$,
  'device_key_not_bound',
  'P0001'
);

-- Payload validation (all invalid_payload P0001) with no insert side effects.
SELECT pg_temp.qa_fails(
  'NULL dates array rejected',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), NULL::date[])$$,
  'invalid_payload',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'multidimensional date array rejected',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), ARRAY[[DATE '2026-12-01'], [DATE '2026-12-02']])$$,
  'invalid_payload',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'NULL date element rejected',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), ARRAY[DATE '2026-12-01', NULL]::date[])$$,
  'invalid_payload',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'more than 1000 dates rejected',
  $$SELECT public.pulse_activity_sync(
      repeat('Q', 43),
      ARRAY(SELECT DATE '2020-01-01' + g FROM generate_series(0, 1000) g)
    )$$,
  'invalid_payload',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'date more than UTC+1 rejected',
  $$SELECT public.pulse_activity_sync(
      repeat('Q', 43),
      ARRAY[((now() AT TIME ZONE 'utc')::date + 2)]
    )$$,
  'invalid_payload',
  'P0001'
);
SELECT pg_temp.qa_fails(
  'date below 0001-01-01 rejected',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), ARRAY['-infinity'::date])$$,
  'invalid_payload',
  'P0001'
);

DO $$
DECLARE
  v_empty jsonb;
  v_res jsonb;
  v_replay jsonb;
  v_alice CONSTANT uuid := '9a060000-0000-0000-0000-000000000001';
BEGIN
  -- Empty array is valid and returns the caller's full (empty) union.
  v_empty := public.pulse_activity_sync(repeat('Q', 43), ARRAY[]::date[]);
  PERFORM pg_temp.qa_eq('empty array response', v_empty, '{"dates":[]}'::jsonb);
  PERFORM pg_temp.qa_true(
    'invalid calls inserted no rows',
    NOT EXISTS (SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_alice)
  );

  -- Normalize unsorted/duplicate input to a sorted unique union.
  v_res := public.pulse_activity_sync(
    repeat('Q', 43),
    ARRAY[DATE '2026-12-30', DATE '2026-12-01', DATE '2026-12-30', DATE '2026-12-15']
  );
  PERFORM pg_temp.qa_eq(
    'union response sorted unique dates',
    v_res,
    '{"dates": ["2026-12-01", "2026-12-15", "2026-12-30"]}'::jsonb
  );
  PERFORM pg_temp.qa_true(
    'response object has only dates key',
    (SELECT count(*) = 1 AND bool_and(key = 'dates') FROM jsonb_object_keys(v_res) key)
  );
  PERFORM pg_temp.qa_true(
    'alice stored exactly three dates',
    (
      SELECT count(*) = 3
      FROM public.pulse_activity_days
      WHERE user_id = v_alice
    )
  );

  -- Idempotent replay with overlapping subset still returns all prior dates.
  v_replay := public.pulse_activity_sync(repeat('Q', 43), ARRAY[DATE '2026-12-15']);
  PERFORM pg_temp.qa_eq(
    'replay returns full union unchanged',
    v_replay,
    v_res
  );
  PERFORM pg_temp.qa_true(
    'replay did not duplicate rows',
    (SELECT count(*) = 3 FROM public.pulse_activity_days WHERE user_id = v_alice)
  );
END $$;

-- Bob's sync is isolated from Alice.
DO $$
DECLARE
  v_bob CONSTANT uuid := '9b060000-0000-0000-0000-000000000002';
  v_res jsonb;
BEGIN
  PERFORM pg_temp.qa_act_as(v_bob);
  v_res := public.pulse_activity_sync(repeat('W', 43), ARRAY[DATE '2026-12-10']);
  PERFORM pg_temp.qa_eq(
    'bob receives only bob dates',
    v_res,
    '{"dates": ["2026-12-10"]}'::jsonb
  );
END $$;

-- Authenticated owner visibility + direct write denial.
DO $rls_check$
DECLARE
  v_alice CONSTANT uuid := '9a060000-0000-0000-0000-000000000001';
  v_bob CONSTANT uuid := '9b060000-0000-0000-0000-000000000002';
  v_seen integer;
BEGIN
  PERFORM pg_temp.qa_act_as(v_alice);
  SELECT count(*) INTO v_seen FROM public.pulse_activity_days;
  PERFORM pg_temp.qa_true(
    'alice select sees only her own three rows',
    v_seen = 3 AND NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days WHERE user_id <> v_alice
    )
  );
  PERFORM pg_temp.qa_fails(
    'authenticated direct INSERT denied',
    $sql$INSERT INTO public.pulse_activity_days (user_id, activity_date)
      VALUES ('9a060000-0000-0000-0000-000000000001', DATE '2026-12-31')$sql$,
    NULL,
    '42501'
  );
  PERFORM pg_temp.qa_fails(
    'authenticated direct UPDATE denied',
    $sql$UPDATE public.pulse_activity_days SET activity_date = DATE '2026-12-02'
      WHERE user_id = '9a060000-0000-0000-0000-000000000001'$sql$,
    NULL,
    '42501'
  );
  PERFORM pg_temp.qa_fails(
    'authenticated direct DELETE denied',
    $sql$DELETE FROM public.pulse_activity_days
      WHERE user_id = '9a060000-0000-0000-0000-000000000001'$sql$,
    NULL,
    '42501'
  );

  PERFORM pg_temp.qa_act_as(v_bob);
  SELECT count(*) INTO v_seen FROM public.pulse_activity_days;
  PERFORM pg_temp.qa_true(
    'bob select sees only his own one row and not alice dates',
    v_seen = 1 AND NOT EXISTS (
      SELECT 1 FROM public.pulse_activity_days
      WHERE user_id = v_alice OR activity_date IN (DATE '2026-12-01', DATE '2026-12-15', DATE '2026-12-30')
    )
  );
END $rls_check$;

-- Anon cannot read or call.
RESET ROLE;
SET LOCAL ROLE anon;
SELECT pg_temp.qa_fails(
  'anon select on pulse_activity_days denied',
  $$SELECT count(*) FROM public.pulse_activity_days$$,
  NULL,
  '42501'
);
SELECT pg_temp.qa_fails(
  'anon execute pulse_activity_sync denied',
  $$SELECT public.pulse_activity_sync(repeat('Q', 43), ARRAY[]::date[])$$,
  NULL,
  '42501'
);
RESET ROLE;

-- Verify server rows with privileged role (RLS hides other users above).
SELECT pg_temp.qa_true(
  'alice and bob activity rows remain isolated after both syncs',
  (
    SELECT count(*) = 3
      AND array_agg(activity_date ORDER BY activity_date) =
          ARRAY[DATE '2026-12-01', DATE '2026-12-15', DATE '2026-12-30']::date[]
    FROM public.pulse_activity_days
    WHERE user_id = '9a060000-0000-0000-0000-000000000001'
  )
  AND (
    SELECT count(*) = 1 AND bool_and(activity_date = DATE '2026-12-10')
    FROM public.pulse_activity_days
    WHERE user_id = '9b060000-0000-0000-0000-000000000002'
  )
);

-- ---------------------------------------------------------------------------
-- 4. Bounds: exactly 1000 accepted, UTC+1 accepted, 0001-01-01 accepted
--    (isolated QA-Bulk user)
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.qa_act_as('9f060000-0000-0000-0000-000000000006');
DO $$
DECLARE
  v_key CONSTANT text := repeat('U', 43);
  v_bulk CONSTANT uuid := '9f060000-0000-0000-0000-000000000006';
  v_dates date[];
  v_res jsonb;
  v_plus1 date := (now() AT TIME ZONE 'utc')::date + 1;
BEGIN
  v_dates := ARRAY(SELECT DATE '2020-01-01' + g FROM generate_series(0, 999) g);
  v_res := public.pulse_activity_sync(v_key, v_dates);
  PERFORM pg_temp.qa_true(
    'exactly 1000 dates accepted and returned sorted with all 1000 present',
    jsonb_array_length(v_res->'dates') = 1000
      AND (SELECT count(*) = 1000 FROM public.pulse_activity_days WHERE user_id = v_bulk)
  );

  v_res := public.pulse_activity_sync(v_key, ARRAY[v_plus1]);
  PERFORM pg_temp.qa_true(
    'UTC+1 date accepted and returned',
    EXISTS (
      SELECT 1 FROM jsonb_array_elements_text(v_res->'dates') d
      WHERE d = to_char(v_plus1, 'YYYY-MM-DD')
    )
  );

  v_res := public.pulse_activity_sync(v_key, ARRAY[DATE '0001-01-01']);
  PERFORM pg_temp.qa_true(
    'lower bound 0001-01-01 accepted and returned as four-digit date',
    EXISTS (
      SELECT 1 FROM jsonb_array_elements_text(v_res->'dates') d
      WHERE d = '0001-01-01'
    )
  );
  PERFORM pg_temp.qa_true(
    'response dates are sorted ascending',
    (
      SELECT COALESCE(bool_and(prev IS NULL OR prev <= curr), true)
      FROM (
        SELECT lag(d) OVER (ORDER BY ord) AS prev, d AS curr
        FROM jsonb_array_elements_text(v_res->'dates') WITH ORDINALITY AS t(d, ord)
      ) s
    )
  );
END $$;
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5. sync_push habit_kind: insert default/reflection, invalid rejection,
--    immutable update (omitted or explicit reset), pull carry-through (Alice)
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.qa_act_as('9a060000-0000-0000-0000-000000000001');
DO $$
DECLARE
  v_key CONSTANT text := repeat('Q', 43);
  v_alice CONSTANT uuid := '9a060000-0000-0000-0000-000000000001';
  v_res jsonb;
  v_pull jsonb;
BEGIN
  -- Reflection insert.
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-reflect', 'qa006-h-reflect', 'QA Reflect', '"reflection"'::jsonb, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('reflection insert applied', v_res->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.qa_eq('reflection insert canonical kind', v_res->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.qa_true('reflection insert stored', (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'qa006-h-reflect'));

  -- Omitted insert defaults standard.
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-standard', 'qa006-h-standard', 'QA Standard', NULL, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('omitted kind defaults standard in canonical', v_res->'results'->0->'canonical'->'habit_kind', '"standard"'::jsonb);
  PERFORM pg_temp.qa_true('omitted kind stored standard', (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'qa006-h-standard'));

  -- Invalid insert values rejected without writing rows.
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-bad1', 'qa006-h-bad1', 'QA Bad1', '"mystery"'::jsonb, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('unknown kind insert rejected', v_res->'results'->0->'status', '"rejected"'::jsonb);
  PERFORM pg_temp.qa_eq('unknown kind error invalid_payload', v_res->'results'->0->'error_code', '"invalid_payload"'::jsonb);
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-bad2', 'qa006-h-bad2', 'QA Bad2', '42'::jsonb, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('non-string kind insert rejected', v_res->'results'->0->'status', '"rejected"'::jsonb);
  PERFORM pg_temp.qa_eq('non-string kind error invalid_payload', v_res->'results'->0->'error_code', '"invalid_payload"'::jsonb);
  PERFORM pg_temp.qa_true(
    'rejected inserts wrote no habit rows',
    NOT EXISTS (SELECT 1 FROM public.habits WHERE id IN ('qa006-h-bad1', 'qa006-h-bad2'))
  );

  -- Update with omitted kind by an older client keeps reflection.
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-upd1', 'qa006-h-reflect', 'QA Reflect Renamed', NULL, '2026-12-02T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('omitted-kind update applied', v_res->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.qa_true(
    'omitted-kind update keeps reflection kind and updates title',
    (
      SELECT habit_kind = 'reflection' AND title = 'QA Reflect Renamed'
      FROM public.habits WHERE id = 'qa006-h-reflect'
    )
  );
  PERFORM pg_temp.qa_eq(
    'omitted-kind update canonical keeps reflection',
    v_res->'results'->0->'canonical'->'habit_kind',
    '"reflection"'::jsonb
  );

  -- Update explicitly trying to reset to standard is ignored.
  v_res := public.sync_push(v_key, jsonb_build_array(
    pg_temp.qa_habit_event('qa006-h-upd2', 'qa006-h-reflect', 'QA Reflect ResetAttempt', '"standard"'::jsonb, '2026-12-03T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('reset-attempt update applied', v_res->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.qa_true(
    'explicit standard update cannot reset reflection kind',
    (
      SELECT habit_kind = 'reflection' AND title = 'QA Reflect ResetAttempt'
      FROM public.habits WHERE id = 'qa006-h-reflect'
    )
  );
  PERFORM pg_temp.qa_eq(
    'reset-attempt canonical keeps reflection',
    v_res->'results'->0->'canonical'->'habit_kind',
    '"reflection"'::jsonb
  );

  -- sync_pull carries habit_kind in canonical rows for caller.
  v_pull := public.sync_pull(v_key, 0, 500);
  PERFORM pg_temp.qa_true(
    'sync_pull rows include habit_kind for both habits',
    EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') r
      WHERE r->>'entity_type' = 'habit'
        AND r->'payload'->>'id' = 'qa006-h-reflect'
        AND r->'payload'->>'habit_kind' = 'reflection'
    )
    AND EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') r
      WHERE r->>'entity_type' = 'habit'
        AND r->'payload'->>'id' = 'qa006-h-standard'
        AND r->'payload'->>'habit_kind' = 'standard'
    )
  );
END $$;
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 6. claim_account_merge unions pulse_activity_days and preserves habit_kind
-- ---------------------------------------------------------------------------
-- Seed source-only reflection habit + target standard habit via sync_push.
SET LOCAL ROLE authenticated;
SELECT pg_temp.qa_act_as('9d060000-0000-0000-0000-000000000004');
DO $$
DECLARE
  v_res jsonb;
BEGIN
  v_res := public.sync_push(repeat('S', 43), jsonb_build_array(
    pg_temp.qa_habit_event('qa006-claim-src-h', 'qa006-claim-src-h', 'QA Source Habit', '"reflection"'::jsonb, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('source habit insert applied', v_res->'results'->0->'status', '"applied"'::jsonb);
END $$;
SELECT pg_temp.qa_act_as('9e060000-0000-0000-0000-000000000005');
DO $$
DECLARE
  v_res jsonb;
BEGIN
  v_res := public.sync_push(repeat('T', 43), jsonb_build_array(
    pg_temp.qa_habit_event('qa006-claim-tgt-h', 'qa006-claim-tgt-h', 'QA Target Habit', '"standard"'::jsonb, '2026-12-01T08:00:00.000Z')
  ));
  PERFORM pg_temp.qa_eq('target habit insert applied', v_res->'results'->0->'status', '"applied"'::jsonb);
END $$;
RESET ROLE;

INSERT INTO public.pulse_activity_days (user_id, activity_date) VALUES
  ('9d060000-0000-0000-0000-000000000004', DATE '2026-12-01'),
  ('9d060000-0000-0000-0000-000000000004', DATE '2026-12-15'),
  ('9e060000-0000-0000-0000-000000000005', DATE '2026-12-15'),
  ('9e060000-0000-0000-0000-000000000005', DATE '2026-12-20'),
  ('9b060000-0000-0000-0000-000000000002', DATE '2026-12-25');

SET LOCAL ROLE service_role;
DO $$
DECLARE
  v_src CONSTANT uuid := '9d060000-0000-0000-0000-000000000004';
  v_tgt CONSTANT uuid := '9e060000-0000-0000-0000-000000000005';
  v_bob CONSTANT uuid := '9b060000-0000-0000-0000-000000000002';
  v_merge jsonb;
  v_replay jsonb;
BEGIN
  v_merge := public.claim_account_merge(
    'qa006-claim-1', v_src, v_tgt, repeat('S', 43)
  );
  PERFORM pg_temp.qa_eq('claim status claimed', v_merge->'status', '"claimed"'::jsonb);
  PERFORM pg_temp.qa_eq(
    'merged_counts keys and counts unchanged shape (habits=1)',
    v_merge->'merged_counts',
    '{"habits":1,"habit_pause_periods":0,"check_ins":0,"shield_usages":0,"badge_unlocks":0}'::jsonb
  );
  PERFORM pg_temp.qa_true(
    'target dates are exact union of target+source',
    (
      SELECT count(*) = 3
        AND array_agg(activity_date ORDER BY activity_date) =
            ARRAY[DATE '2026-12-01', DATE '2026-12-15', DATE '2026-12-20']::date[]
      FROM public.pulse_activity_days WHERE user_id = v_tgt
    )
  );
  PERFORM pg_temp.qa_true(
    'source dates removed and other user untouched',
    NOT EXISTS (SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_src)
      AND EXISTS (SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_bob AND activity_date = DATE '2026-12-25')
  );
  PERFORM pg_temp.qa_true(
    'source habit transferred with reflection kind and target standard preserved',
    (
      SELECT count(*) = 2
        AND bool_and(user_id = v_tgt)
        AND bool_and(
          (id = 'qa006-claim-src-h' AND habit_kind = 'reflection')
          OR (id = 'qa006-claim-tgt-h' AND habit_kind = 'standard')
        )
      FROM public.habits WHERE id IN ('qa006-claim-src-h', 'qa006-claim-tgt-h')
    )
  );

  -- Replay with same idempotency key.
  v_replay := public.claim_account_merge(
    'qa006-claim-1', v_src, v_tgt, repeat('S', 43)
  );
  PERFORM pg_temp.qa_eq('replay status already_claimed', v_replay->'status', '"already_claimed"'::jsonb);
  PERFORM pg_temp.qa_eq('replay keeps merged_counts', v_replay->'merged_counts', v_merge->'merged_counts');
  PERFORM pg_temp.qa_true(
    'replay keeps target union and source empty',
    (
      SELECT count(*) = 3 FROM public.pulse_activity_days WHERE user_id = v_tgt
    )
    AND NOT EXISTS (SELECT 1 FROM public.pulse_activity_days WHERE user_id = v_src)
  );
END $$;
RESET ROLE;

-- Post-claim auth behaviors and target visibility.
SET LOCAL ROLE authenticated;
SELECT pg_temp.qa_act_as('9d060000-0000-0000-0000-000000000004');
SELECT pg_temp.qa_fails(
  'merged source cannot sync activity dates',
  $$SELECT public.pulse_activity_sync(repeat('S', 43), ARRAY[]::date[])$$,
  'account_merged',
  'P0001'
);
SELECT pg_temp.qa_act_as('9e060000-0000-0000-0000-000000000005');
DO $$
DECLARE
  v_res jsonb;
  v_pull jsonb;
BEGIN
  v_res := public.pulse_activity_sync(repeat('T', 43), ARRAY[]::date[]);
  PERFORM pg_temp.qa_eq(
    'target activity sync returns claimed union',
    v_res,
    '{"dates": ["2026-12-01", "2026-12-15", "2026-12-20"]}'::jsonb
  );
  v_pull := public.sync_pull(repeat('T', 43), 0, 500);
  PERFORM pg_temp.qa_true(
    'target sync_pull carries both claimed habit kinds',
    EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') r
      WHERE r->>'entity_type' = 'habit'
        AND r->'payload'->>'id' = 'qa006-claim-src-h'
        AND r->'payload'->>'habit_kind' = 'reflection'
    )
    AND EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') r
      WHERE r->>'entity_type' = 'habit'
        AND r->'payload'->>'id' = 'qa006-claim-tgt-h'
        AND r->'payload'->>'habit_kind' = 'standard'
    )
  );
END $$;
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 7. Account deletion cascade removes server-only activity dates
-- ---------------------------------------------------------------------------
INSERT INTO public.pulse_activity_days (user_id, activity_date)
VALUES ('a0060000-0000-0000-0000-000000000007', DATE '2026-12-30');
DELETE FROM auth.users WHERE id = 'a0060000-0000-0000-0000-000000000007';
SELECT pg_temp.qa_true(
  'deleting auth user cascades pulse_activity_days server rows',
  NOT EXISTS (
    SELECT 1 FROM public.pulse_activity_days
    WHERE user_id = 'a0060000-0000-0000-0000-000000000007'
  )
);

ROLLBACK;

\echo 'PASS: 013_qa_reflection_ritual.sql'
