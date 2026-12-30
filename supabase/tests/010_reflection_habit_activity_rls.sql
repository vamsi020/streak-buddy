-- Spec 006 (R1) SQL/RLS verification suite for `habits.habit_kind` and
-- `public.pulse_activity_days`.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.assert_fails(
  p_label text,
  p_sql text,
  p_expected_sqlstate text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: expected error %, but statement succeeded',
    p_label, COALESCE(p_expected_sqlstate, 'ANY');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
      RAISE;
    END IF;
    IF p_expected_sqlstate IS NOT NULL AND SQLSTATE <> p_expected_sqlstate THEN
      RAISE EXCEPTION 'FAIL [%]: expected SQLSTATE %, got % (%)',
        p_label, p_expected_sqlstate, SQLSTATE, SQLERRM;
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

-- ---------------------------------------------------------------------------
-- 1. Seed auth users (profiles created by existing auth trigger)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('aaaa1111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'reflect-alice@example.invalid', false, now(), now()),
  ('bbbb2222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'reflect-bob@example.invalid', false, now(), now()),
  ('cccc3333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', 'reflect-cascade@example.invalid', false, now(), now());

-- ---------------------------------------------------------------------------
-- 2. `habits.habit_kind` migration default and CHECK constraint
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'habits.habit_kind column is NOT NULL with standard default',
  EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'habits'
      AND column_name = 'habit_kind'
      AND is_nullable = 'NO'
      AND column_default LIKE '''standard''%'
      AND udt_name = 'text'
  )
);

-- Insert omitting habit_kind -> default 'standard'.
INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES (
  'habit-default-kind',
  'aaaa1111-1111-1111-1111-111111111111',
  'Default Habit',
  'run',
  'ember',
  'daily',
  7,
  0,
  TIMESTAMPTZ '2026-12-30T10:00:00Z',
  TIMESTAMPTZ '2026-12-30T10:00:00Z'
);

SELECT pg_temp.assert_true(
  'inserted habit omitting habit_kind defaults to standard',
  (
    SELECT habit_kind = 'standard'
    FROM public.habits
    WHERE id = 'habit-default-kind'
  )
);

-- Valid 'reflection' value is accepted.
INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, habit_kind, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES (
  'habit-reflection-kind',
  'aaaa1111-1111-1111-1111-111111111111',
  'Reflection Habit',
  'journal',
  'violet',
  'reflection',
  'daily',
  7,
  0,
  TIMESTAMPTZ '2026-12-30T10:00:00Z',
  TIMESTAMPTZ '2026-12-30T10:00:00Z'
);

SELECT pg_temp.assert_true(
  'habits accepts valid habit_kind reflection',
  (
    SELECT habit_kind = 'reflection'
    FROM public.habits
    WHERE id = 'habit-reflection-kind'
  )
);

SELECT pg_temp.assert_fails(
  'habits rejects invalid habit_kind via CHECK',
  $$INSERT INTO public.habits (
      id, user_id, title, icon_key, color_key, habit_kind, frequency_type,
      target_days_per_week, rest_days_per_week, created_at, updated_at
    ) VALUES (
      'habit-invalid-kind',
      'aaaa1111-1111-1111-1111-111111111111',
      'Invalid Kind',
      'run',
      'ember',
      'mindfulness',
      'daily',
      7,
      0,
      TIMESTAMPTZ '2026-12-30T10:00:00Z',
      TIMESTAMPTZ '2026-12-30T10:00:00Z'
    )$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects NULL habit_kind',
  $$INSERT INTO public.habits (
      id, user_id, title, icon_key, color_key, habit_kind, frequency_type,
      target_days_per_week, rest_days_per_week, created_at, updated_at
    ) VALUES (
      'habit-null-kind',
      'aaaa1111-1111-1111-1111-111111111111',
      'Null Kind',
      'run',
      'ember',
      NULL,
      'daily',
      7,
      0,
      TIMESTAMPTZ '2026-12-30T10:00:00Z',
      TIMESTAMPTZ '2026-12-30T10:00:00Z'
    )$$,
  '23502'
);

-- ---------------------------------------------------------------------------
-- 3. Seed `pulse_activity_days` rows (as migration/service role)
-- ---------------------------------------------------------------------------
INSERT INTO public.pulse_activity_days (user_id, activity_date)
VALUES
  ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-28'),
  ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-29'),
  ('bbbb2222-2222-2222-2222-222222222222', DATE '2026-12-28');

SELECT pg_temp.assert_fails(
  'pulse_activity_days primary key rejects duplicate (user_id, activity_date)',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-28')$$,
  '23505'
);

SELECT pg_temp.assert_fails(
  'pulse_activity_days rejects unknown auth user via FK',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('dddd4444-4444-4444-4444-444444444444', DATE '2026-12-30')$$,
  '23503'
);

-- ---------------------------------------------------------------------------
-- 4. anon is denied all access to pulse_activity_days
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT pg_temp.assert_fails(
  'anon denied SELECT on pulse_activity_days',
  'SELECT 1 FROM public.pulse_activity_days',
  '42501'
);
SELECT pg_temp.assert_fails(
  'anon denied INSERT on pulse_activity_days',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-30')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'anon denied UPDATE on pulse_activity_days',
  $$UPDATE public.pulse_activity_days SET activity_date = DATE '2026-12-31'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'anon denied DELETE on pulse_activity_days',
  'DELETE FROM public.pulse_activity_days',
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5. Owner (alice) may SELECT only own rows; direct writes denied
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'aaaa1111-1111-1111-1111-111111111111', true);

SELECT pg_temp.assert_true(
  'alice sees exactly her own two activity dates',
  (
    SELECT count(*) = 2
       AND bool_and(user_id = 'aaaa1111-1111-1111-1111-111111111111')
       AND array_agg(activity_date ORDER BY activity_date) =
           ARRAY[DATE '2026-12-28', DATE '2026-12-29']::date[]
    FROM public.pulse_activity_days
  )
);

SELECT pg_temp.assert_fails(
  'authenticated direct INSERT on pulse_activity_days denied',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-30')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated direct UPDATE on pulse_activity_days denied',
  $$UPDATE public.pulse_activity_days SET activity_date = DATE '2026-12-30'
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated direct DELETE on pulse_activity_days denied',
  $$DELETE FROM public.pulse_activity_days
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'$$,
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 6. Second authenticated user (bob) cannot read or write alice's rows
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'bbbb2222-2222-2222-2222-222222222222', true);

SELECT pg_temp.assert_true(
  'bob sees only his own single activity date',
  (
    SELECT count(*) = 1
       AND bool_and(user_id = 'bbbb2222-2222-2222-2222-222222222222')
       AND bool_and(activity_date = DATE '2026-12-28')
    FROM public.pulse_activity_days
  )
);

SELECT pg_temp.assert_true(
  'bob cannot read alice activity date rows',
  (
    SELECT count(*) = 0
    FROM public.pulse_activity_days
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'
  )
);

SELECT pg_temp.assert_fails(
  'bob direct INSERT for alice denied',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('aaaa1111-1111-1111-1111-111111111111', DATE '2026-12-30')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'bob direct INSERT for himself denied (writes RPC-only)',
  $$INSERT INTO public.pulse_activity_days (user_id, activity_date)
    VALUES ('bbbb2222-2222-2222-2222-222222222222', DATE '2026-12-29')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'bob direct UPDATE on alice row denied',
  $$UPDATE public.pulse_activity_days SET activity_date = DATE '2026-12-30'
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'bob direct DELETE on alice row denied',
  $$DELETE FROM public.pulse_activity_days
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'$$,
  '42501'
);

RESET ROLE;

SELECT pg_temp.assert_true(
  'alice rows remain unchanged after bob attempts',
  (
    SELECT count(*) = 2
    FROM public.pulse_activity_days
    WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111'
  )
);

-- ---------------------------------------------------------------------------
-- 7. User cascade: deleting an auth user removes their activity dates
-- ---------------------------------------------------------------------------
INSERT INTO public.pulse_activity_days (user_id, activity_date)
VALUES ('cccc3333-3333-3333-3333-333333333333', DATE '2026-12-30');

SELECT pg_temp.assert_true(
  'cascade seed row exists for temp user',
  (
    SELECT count(*) = 1
    FROM public.pulse_activity_days
    WHERE user_id = 'cccc3333-3333-3333-3333-333333333333'
  )
);

DELETE FROM auth.users
WHERE id = 'cccc3333-3333-3333-3333-333333333333';

SELECT pg_temp.assert_true(
  'deleting auth user cascades pulse_activity_days rows',
  (
    SELECT count(*) = 0
    FROM public.pulse_activity_days
    WHERE user_id = 'cccc3333-3333-3333-3333-333333333333'
  )
);

-- ---------------------------------------------------------------------------
-- 8. Explicit privilege and RLS policy matrix assertions
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'authenticated has SELECT-only on pulse_activity_days',
  has_table_privilege('authenticated', 'public.pulse_activity_days', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_activity_days', 'DELETE')
);

SELECT pg_temp.assert_true(
  'anon has zero privileges on pulse_activity_days',
  NOT has_table_privilege('anon', 'public.pulse_activity_days', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'INSERT')
    AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'UPDATE')
    AND NOT has_table_privilege('anon', 'public.pulse_activity_days', 'DELETE')
);

SELECT pg_temp.assert_true(
  'public has no privileges on pulse_activity_days',
  NOT EXISTS (
    SELECT 1
    FROM information_schema.role_table_grants
    WHERE table_schema = 'public'
      AND table_name = 'pulse_activity_days'
      AND grantee = 'PUBLIC'
  )
);

SELECT pg_temp.assert_true(
  'pulse_activity_days has RLS enabled',
  (
    SELECT relrowsecurity
    FROM pg_class
    WHERE oid = 'public.pulse_activity_days'::regclass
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

\echo 'PASS: 010_reflection_habit_activity_rls.sql'
