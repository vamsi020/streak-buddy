-- Spec 005 (G1) SQL/RLS verification suite for Habit Groups schema and
-- membership-scoped permissions. Covers the six G1 tables only: RPCs,
-- check-in projection trigger, pull, claim merge and deletion belong to G3/G4.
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
-- 1. Schema shape, RLS enablement, privileges, and zero Pulse references
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'all 6 group tables exist with RLS enabled',
  (
    SELECT count(*) = 6
    FROM pg_class AS c
    JOIN pg_namespace AS n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND c.relrowsecurity
      AND c.relname IN (
        'habit_groups', 'habit_group_members', 'habit_group_checkins',
        'habit_group_invites', 'habit_group_links', 'habit_group_join_attempts'
      )
  )
);

SELECT pg_temp.assert_true(
  'no group table column references Pulse writings/classifications/aggregates',
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name LIKE 'habit_group%'
      AND (
        column_name ILIKE '%pulse%'
        OR column_name ILIKE '%writing%'
        OR column_name ILIKE '%classification%'
        OR column_name ILIKE '%topic%'
      )
  )
);

SELECT pg_temp.assert_true(
  'no group table foreign key references any Pulse table',
  NOT EXISTS (
    SELECT 1
    FROM pg_constraint AS con
    JOIN pg_class AS c ON c.oid = con.conrelid
    JOIN pg_class AS ref ON ref.oid = con.confrelid
    WHERE con.contype = 'f'
      AND c.relname LIKE 'habit_group%'
      AND ref.relname ILIKE '%pulse%'
  )
);

SELECT pg_temp.assert_true(
  'no group table stores personal habit title, description, or notes',
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name IN (
        'habit_group_members', 'habit_group_links', 'habit_group_checkins'
      )
      AND column_name IN ('title', 'description', 'note', 'habit_title', 'habit_notes')
  )
);

SELECT pg_temp.assert_true(
  'habit_group_links has exactly (group_id, user_id, habit_id, created_at, updated_at)',
  (
    SELECT array_agg(column_name::text ORDER BY ordinal_position) = ARRAY[
      'group_id', 'user_id', 'habit_id', 'created_at', 'updated_at'
    ]::text[]
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'habit_group_links'
  )
);

SELECT pg_temp.assert_true(
  'authenticated has SELECT-only on the 5 readable group tables and none on join_attempts',
  has_table_privilege('authenticated', 'public.habit_groups', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_groups', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_groups', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_groups', 'DELETE')
    AND has_table_privilege('authenticated', 'public.habit_group_members', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_members', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_members', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_members', 'DELETE')
    AND has_table_privilege('authenticated', 'public.habit_group_checkins', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_checkins', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_checkins', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_checkins', 'DELETE')
    AND has_table_privilege('authenticated', 'public.habit_group_invites', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_invites', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_invites', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_invites', 'DELETE')
    AND has_table_privilege('authenticated', 'public.habit_group_links', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_links', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_links', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_links', 'DELETE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_join_attempts', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_join_attempts', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_join_attempts', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.habit_group_join_attempts', 'DELETE')
    AND NOT has_table_privilege('anon', 'public.habit_groups', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.habit_group_join_attempts', 'SELECT')
);

SELECT pg_temp.assert_true(
  'RLS boolean helpers are executable only by authenticated (needed by policies), never anon',
  has_function_privilege('authenticated', 'public._habit_group_is_active_member(uuid)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public._habit_group_is_owner(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public._habit_group_is_active_member(uuid)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public._habit_group_is_owner(uuid)', 'EXECUTE')
);

SELECT pg_temp.assert_true(
  'RLS helpers are SECURITY DEFINER with SET search_path = empty',
  (
    SELECT count(*) = 2
    FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace
      AND proname IN ('_habit_group_is_active_member', '_habit_group_is_owner')
      AND prosecdef
      AND proconfig @> ARRAY['search_path=""']::text[]
  )
);

SELECT pg_temp.assert_true(
  'service_role retains SELECT/INSERT/UPDATE/DELETE on habit_group_join_attempts',
  has_table_privilege('service_role', 'public.habit_group_join_attempts', 'SELECT')
    AND has_table_privilege('service_role', 'public.habit_group_join_attempts', 'INSERT')
    AND has_table_privilege('service_role', 'public.habit_group_join_attempts', 'UPDATE')
    AND has_table_privilege('service_role', 'public.habit_group_join_attempts', 'DELETE')
);

-- ---------------------------------------------------------------------------
-- 2. Seed users (profiles created by existing auth trigger)
-- ---------------------------------------------------------------------------

INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('a1111111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'groups-alice@example.invalid', false, now(), now()),
  ('b2222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'groups-bob@example.invalid', false, now(), now()),
  ('c3333333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', NULL, true, now(), now()),
  ('d4444444-4444-4444-4444-444444444444', 'authenticated', 'authenticated', 'groups-dave@example.invalid', false, now(), now());

UPDATE public.profiles SET display_handle = 'Swift-Fox-A1B2'
  WHERE user_id = 'a1111111-1111-1111-1111-111111111111';
UPDATE public.profiles SET display_handle = 'Calm-Owl-C3D4'
  WHERE user_id = 'b2222222-2222-2222-2222-222222222222';
UPDATE public.profiles SET display_handle = 'Kind-Bear-E5F6'
  WHERE user_id = 'c3333333-3333-3333-3333-333333333333';

-- ---------------------------------------------------------------------------
-- 3. Constraints and active-membership uniqueness (as postgres/owner)
-- ---------------------------------------------------------------------------

INSERT INTO public.habit_groups (
  id, name, shared_habit_title, frequency, weekly_target, max_members
) VALUES (
  '10000000-0000-0000-0000-000000000001', 'Morning Crew', 'Morning Run', 'daily', 7, 8
), (
  '10000000-0000-0000-0000-000000000002', 'Weekly Readers', 'Read 3 Days', 'weekly', 3, 8
);

SELECT pg_temp.assert_fails(
  'empty group name rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f1', '   ', 'Run', 'daily', 7)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'group name over 48 chars rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f2', repeat('x', 49), 'Run', 'daily', 7)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'shared_habit_title over 60 chars rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f3', 'Crew', repeat('x', 61), 'daily', 7)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'daily frequency requires weekly_target = 7',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f4', 'Crew', 'Run', 'daily', 5)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'weekly frequency rejects weekly_target = 7',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f5', 'Crew', 'Run', 'weekly', 7)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'weekly frequency rejects weekly_target = 0',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f6', 'Crew', 'Run', 'weekly', 0)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'max_members fixed at 8',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target, max_members)
    VALUES ('10000000-0000-0000-0000-0000000000f7', 'Crew', 'Run', 'daily', 7, 9)$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'unknown frequency rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000f8', 'Crew', 'Run', 'monthly', 7)$$,
  '23514'
);

-- Validator parity with Dart: btrim() strips only ASCII space U+0020 and
-- char_length() counts Unicode code points (trailing newline and emoji accepted
-- at the exact code-point limit; leading/trailing ASCII spaces rejected).
INSERT INTO public.habit_groups (
  id, name, shared_habit_title, frequency, weekly_target
) VALUES (
  '10000000-0000-0000-0000-0000000000e1',
  'Morning Crew' || E'\n',
  repeat('🏃', 60),
  'daily',
  7
);

SELECT pg_temp.assert_true(
  'trailing newline and 60 emoji are accepted by SQL CHECKs',
  EXISTS (
    SELECT 1 FROM public.habit_groups
    WHERE id = '10000000-0000-0000-0000-0000000000e1'
      AND name = 'Morning Crew' || E'\n'
      AND char_length(shared_habit_title) = 60
  )
);

SELECT pg_temp.assert_fails(
  '61 emoji in shared_habit_title rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000e2', 'Crew', repeat('🏃', 61), 'daily', 7)$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'ASCII-space-padded name rejected',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000e3', ' Crew ', 'Run', 'daily', 7)$$,
  '23514'
);

INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_at, joined_date
) VALUES
  ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'Swift-Fox-A1B2', 'owner', TIMESTAMPTZ '2026-12-20T10:00:00Z', DATE '2026-12-20'),
  ('20000000-0000-0000-0000-000000000002', '10000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'Calm-Owl-C3D4', 'member', TIMESTAMPTZ '2026-12-21T10:00:00Z', DATE '2026-12-21'),
  ('20000000-0000-0000-0000-000000000003', '10000000-0000-0000-0000-000000000001', 'c3333333-3333-3333-3333-333333333333', 'Kind-Bear-E5F6', 'member', TIMESTAMPTZ '2026-12-22T10:00:00Z', DATE '2026-12-22'),
  -- Left member row retained for required-member history.
  ('20000000-0000-0000-0000-000000000004', '10000000-0000-0000-0000-000000000001', 'd4444444-4444-4444-4444-444444444444', 'Quiet-Deer-1122', 'member', TIMESTAMPTZ '2026-12-19T10:00:00Z', DATE '2026-12-19');

UPDATE public.habit_group_members
SET left_at = TIMESTAMPTZ '2026-12-25T10:00:00Z',
    left_date = DATE '2026-12-25'
WHERE id = '20000000-0000-0000-0000-000000000004';

SELECT pg_temp.assert_fails(
  'one active membership per (group_id, user_id)',
  $$INSERT INTO public.habit_group_members (id, group_id, user_id, display_handle, role, joined_date)
    VALUES ('20000000-0000-0000-0000-0000000000f1', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'Swift-Fox-A1B2', 'member', DATE '2026-12-28')$$,
  '23505'
);
SELECT pg_temp.assert_fails(
  'one active owner per group',
  $$INSERT INTO public.habit_group_members (id, group_id, user_id, display_handle, role, joined_date)
    VALUES ('20000000-0000-0000-0000-0000000000f2', '10000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'Calm-Owl-C3D4', 'owner', DATE '2026-12-28')$$,
  '23505'
);
SELECT pg_temp.assert_fails(
  'left_at and left_date must be paired',
  $$INSERT INTO public.habit_group_members (id, group_id, user_id, display_handle, role, joined_date, left_at)
    VALUES ('20000000-0000-0000-0000-0000000000f3', '10000000-0000-0000-0000-000000000001', 'd4444444-4444-4444-4444-444444444444', 'Quiet-Deer-1122', 'member', DATE '2026-12-20', TIMESTAMPTZ '2026-12-25T10:00:00Z')$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'unknown role rejected',
  $$INSERT INTO public.habit_group_members (id, group_id, user_id, display_handle, role, joined_date)
    VALUES ('20000000-0000-0000-0000-0000000000f4', '10000000-0000-0000-0000-000000000001', 'd4444444-4444-4444-4444-444444444444', 'Quiet-Deer-1122', 'admin', DATE '2026-12-28')$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'invalid Crockford Base32 invite code (contains I) rejected',
  $$INSERT INTO public.habit_group_invites (code, group_id, created_by, expires_at)
    VALUES ('ABCD123I', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2027-01-01T00:00:00Z')$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'lowercase invite code rejected',
  $$INSERT INTO public.habit_group_invites (code, group_id, created_by, expires_at)
    VALUES ('abcd1234', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2027-01-01T00:00:00Z')$$,
  '23514'
);

INSERT INTO public.habit_group_links (group_id, user_id, habit_id) VALUES
  ('10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'habit-alice-private'),
  ('10000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', 'habit-bob-private');

INSERT INTO public.habit_group_checkins (group_id, user_id, local_date, deleted_at) VALUES
  ('10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', DATE '2026-12-24', NULL),
  ('10000000-0000-0000-0000-000000000001', 'b2222222-2222-2222-2222-222222222222', DATE '2026-12-24', NULL),
  ('10000000-0000-0000-0000-000000000001', 'c3333333-3333-3333-3333-333333333333', DATE '2026-12-24', TIMESTAMPTZ '2026-12-25T00:00:00Z');

INSERT INTO public.habit_group_invites (code, group_id, created_by, expires_at, revoked_at) VALUES
  ('ABCD2345', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2027-01-01T00:00:00Z', NULL),
  ('JKMN6789', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2027-01-01T00:00:00Z', TIMESTAMPTZ '2026-12-28T00:00:00Z');

INSERT INTO public.habit_group_join_attempts (user_id, window_start, attempt_count) VALUES
  ('a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2026-12-30T10:00:00Z', 3);

-- ---------------------------------------------------------------------------
-- 4. anon role denied all 6 tables and RLS helpers
-- ---------------------------------------------------------------------------

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT pg_temp.assert_fails('anon denied habit_groups', 'SELECT 1 FROM public.habit_groups', '42501');
SELECT pg_temp.assert_fails('anon denied habit_group_members', 'SELECT 1 FROM public.habit_group_members', '42501');
SELECT pg_temp.assert_fails('anon denied habit_group_checkins', 'SELECT 1 FROM public.habit_group_checkins', '42501');
SELECT pg_temp.assert_fails('anon denied habit_group_invites', 'SELECT 1 FROM public.habit_group_invites', '42501');
SELECT pg_temp.assert_fails('anon denied habit_group_links', 'SELECT 1 FROM public.habit_group_links', '42501');
SELECT pg_temp.assert_fails('anon denied habit_group_join_attempts', 'SELECT 1 FROM public.habit_group_join_attempts', '42501');
SELECT pg_temp.assert_fails(
  'anon denied _habit_group_is_active_member',
  $$SELECT public._habit_group_is_active_member('10000000-0000-0000-0000-000000000001')$$,
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5. Authenticated: direct writes denied on all 6 tables, join_attempts hidden
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);

SELECT pg_temp.assert_fails(
  'direct INSERT habit_groups denied',
  $$INSERT INTO public.habit_groups (id, name, shared_habit_title, frequency, weekly_target)
    VALUES ('10000000-0000-0000-0000-0000000000a1', 'Direct', 'Run', 'daily', 7)$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct UPDATE habit_groups denied',
  $$UPDATE public.habit_groups SET name = 'Hacked' WHERE id = '10000000-0000-0000-0000-000000000001'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct DELETE habit_groups denied',
  $$DELETE FROM public.habit_groups WHERE id = '10000000-0000-0000-0000-000000000001'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct INSERT habit_group_members denied',
  $$INSERT INTO public.habit_group_members (id, group_id, user_id, display_handle, role, joined_date)
    VALUES ('20000000-0000-0000-0000-0000000000a1', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'Fake', 'owner', DATE '2026-12-30')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct UPDATE habit_group_members denied',
  $$UPDATE public.habit_group_members SET role = 'owner' WHERE id = '20000000-0000-0000-0000-000000000002'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct INSERT habit_group_links denied',
  $$INSERT INTO public.habit_group_links (group_id, user_id, habit_id)
    VALUES ('10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', 'habit-forged')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct UPDATE habit_group_links denied',
  $$UPDATE public.habit_group_links SET habit_id = 'habit-forged' WHERE user_id = 'a1111111-1111-1111-1111-111111111111'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct INSERT habit_group_checkins denied',
  $$INSERT INTO public.habit_group_checkins (group_id, user_id, local_date)
    VALUES ('10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', DATE '2026-12-30')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct UPDATE habit_group_checkins denied',
  $$UPDATE public.habit_group_checkins SET deleted_at = now() WHERE local_date = DATE '2026-12-24'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct INSERT habit_group_invites denied',
  $$INSERT INTO public.habit_group_invites (code, group_id, created_by, expires_at)
    VALUES ('PQRS4567', '10000000-0000-0000-0000-000000000001', 'a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2027-01-01T00:00:00Z')$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'direct DELETE habit_group_invites denied',
  $$DELETE FROM public.habit_group_invites WHERE code = 'ABCD2345'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated SELECT habit_group_join_attempts denied',
  'SELECT 1 FROM public.habit_group_join_attempts',
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated INSERT habit_group_join_attempts denied',
  $$INSERT INTO public.habit_group_join_attempts (user_id, window_start, attempt_count)
    VALUES ('a1111111-1111-1111-1111-111111111111', TIMESTAMPTZ '2026-12-30T10:00:00Z', 1)$$,
  '42501'
);
SELECT pg_temp.assert_true(
  'RLS helpers answer only for caller''s own active membership/ownership',
  public._habit_group_is_active_member('10000000-0000-0000-0000-000000000001')
    AND NOT public._habit_group_is_active_member('10000000-0000-0000-0000-000000000002')
    AND public._habit_group_is_owner('10000000-0000-0000-0000-000000000001')
    AND NOT public._habit_group_is_owner('10000000-0000-0000-0000-000000000002')
);

-- Owner (alice): reads group, member history, check-ins, own link and invites.
SELECT pg_temp.assert_true('owner reads own group', (SELECT count(*) = 1 FROM public.habit_groups));
SELECT pg_temp.assert_true('owner reads all member rows incl. left history', (SELECT count(*) = 4 FROM public.habit_group_members));
SELECT pg_temp.assert_true('owner reads group check-ins', (SELECT count(*) = 3 FROM public.habit_group_checkins));
SELECT pg_temp.assert_true('owner reads only own link', (SELECT count(*) = 1 AND max(habit_id) = 'habit-alice-private' FROM public.habit_group_links));
SELECT pg_temp.assert_true('owner reads all group invites', (SELECT count(*) = 2 FROM public.habit_group_invites));

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 6. Non-owner member (bob) and left/non-member (dave)
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'b2222222-2222-2222-2222-222222222222', true);

SELECT pg_temp.assert_true('member reads own group', (SELECT count(*) = 1 FROM public.habit_groups));
SELECT pg_temp.assert_true('member reads group members', (SELECT count(*) = 4 FROM public.habit_group_members));
SELECT pg_temp.assert_true('member reads group check-ins', (SELECT count(*) = 3 FROM public.habit_group_checkins));
SELECT pg_temp.assert_true('member reads only own link (never others'' habit IDs)', (SELECT count(*) = 1 AND max(habit_id) = 'habit-bob-private' FROM public.habit_group_links));
SELECT pg_temp.assert_true('non-owner member reads zero invites', (SELECT count(*) = 0 FROM public.habit_group_invites));
SELECT pg_temp.assert_fails(
  'member cannot read join_attempts',
  'SELECT 1 FROM public.habit_group_join_attempts',
  '42501'
);

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'd4444444-4444-4444-4444-444444444444', true);

SELECT pg_temp.assert_true('non-member reads zero groups', (SELECT count(*) = 0 FROM public.habit_groups));
SELECT pg_temp.assert_true('non-member reads zero members', (SELECT count(*) = 0 FROM public.habit_group_members));
SELECT pg_temp.assert_true('non-member reads zero check-ins', (SELECT count(*) = 0 FROM public.habit_group_checkins));
SELECT pg_temp.assert_true('non-member reads zero links', (SELECT count(*) = 0 FROM public.habit_group_links));
SELECT pg_temp.assert_true('non-member reads zero invites', (SELECT count(*) = 0 FROM public.habit_group_invites));

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 7. Rejoining after leaving is allowed (partial active index)
-- ---------------------------------------------------------------------------

INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_at, joined_date
) VALUES (
  '20000000-0000-0000-0000-000000000005', '10000000-0000-0000-0000-000000000001',
  'd4444444-4444-4444-4444-444444444444', 'Quiet-Deer-1122', 'member',
  TIMESTAMPTZ '2026-12-30T10:00:00Z', DATE '2026-12-30'
);

SELECT pg_temp.assert_true(
  'rejoin adds a new active row while preserving the left row',
  (SELECT count(*) = 2 FROM public.habit_group_members
   WHERE group_id = '10000000-0000-0000-0000-000000000001'
     AND user_id = 'd4444444-4444-4444-4444-444444444444')
);

INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_date
) VALUES (
  '20000000-0000-0000-0000-000000000006', '10000000-0000-0000-0000-000000000002',
  'a1111111-1111-1111-1111-111111111111', 'Swift-Fox-A1B2', 'owner', DATE '2026-12-30'
);

UPDATE public.habit_groups
SET deleted_at = TIMESTAMPTZ '2026-12-30T12:00:00Z'
WHERE id = '10000000-0000-0000-0000-000000000002';

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'a1111111-1111-1111-1111-111111111111', true);

SELECT pg_temp.assert_true(
  'deleted group is not readable by active member',
  (SELECT count(*) = 1 FROM public.habit_groups)
);

RESET ROLE;

ROLLBACK;
