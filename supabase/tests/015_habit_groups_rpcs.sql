-- Spec 005 (G3) SQL verification suite for Habit Groups management and invite
-- RPCs. Covers auth/device gating, validation, linkability, idempotent joins,
-- rate limiting, capacity, ownership transfer, group deletion, invite expiry
-- and revocation, link changes preserving check-ins, and RPC-only writes.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on
\set alice  'a0000000-0000-4000-8000-000000000001'
\set bob    'b0000000-0000-4000-8000-000000000002'
\set cara   'c0000000-0000-4000-8000-000000000003'
\set dan    'd0000000-0000-4000-8000-000000000004'
\set eve    'e0000000-0000-4000-8000-000000000005'
\set finn   'f0000000-0000-4000-8000-000000000006'
\set gus    'a0000000-0000-4000-8000-000000000007'
\set hana   'b0000000-0000-4000-8000-000000000008'
\set ivan   'c0000000-0000-4000-8000-000000000009'
\set jonah  'd0000000-0000-4000-8000-000000000010'
\set kai    'e0000000-0000-4000-8000-000000000011'
\set lena   'f0000000-0000-4000-8000-000000000012'
\set merger 'a0000000-0000-4000-8000-000000000013'

BEGIN;

-- ---------------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------------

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

CREATE OR REPLACE FUNCTION pg_temp.assert_join_error(
  p_label text,
  p_result jsonb,
  p_code text
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  IF p_result IS DISTINCT FROM jsonb_build_object('ok', false, 'error_code', p_code) THEN
    RAISE EXCEPTION 'FAIL [%]: expected join error %, got %', p_label, p_code, p_result;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.assert_keys(
  p_label text,
  p_obj jsonb,
  p_keys text[]
)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_keys text[];
BEGIN
  SELECT array_agg(k ORDER BY k) INTO v_keys
  FROM jsonb_object_keys(p_obj) AS k;
  IF v_keys IS DISTINCT FROM p_keys THEN
    RAISE EXCEPTION 'FAIL [%]: expected keys %, got %', p_label, p_keys, v_keys;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION pg_temp.assert_json_eq(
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

-- Calls a JSONB-returning RPC expression with the current role/claims.
CREATE OR REPLACE FUNCTION pg_temp.call(p_sql text)
RETURNS jsonb
LANGUAGE plpgsql
AS $$
DECLARE
  v_result jsonb;
BEGIN
  EXECUTE p_sql INTO v_result;
  RETURN v_result;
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
-- 1. Seed auth users, profiles, device identities, and habits
-- ---------------------------------------------------------------------------

INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  (:'alice'::uuid, 'authenticated', 'authenticated', 'g3-alice@example.invalid', false, now(), now()),
  (:'bob'::uuid, 'authenticated', 'authenticated', 'g3-bob@example.invalid', false, now(), now()),
  (:'cara'::uuid, 'authenticated', 'authenticated', 'g3-cara@example.invalid', false, now(), now()),
  (:'dan'::uuid, 'authenticated', 'authenticated', 'g3-dan@example.invalid', false, now(), now()),
  (:'eve'::uuid, 'authenticated', 'authenticated', 'g3-eve@example.invalid', false, now(), now()),
  (:'finn'::uuid, 'authenticated', 'authenticated', 'g3-finn@example.invalid', false, now(), now()),
  (:'gus'::uuid, 'authenticated', 'authenticated', 'g3-gus@example.invalid', false, now(), now()),
  (:'hana'::uuid, 'authenticated', 'authenticated', 'g3-hana@example.invalid', false, now(), now()),
  (:'ivan'::uuid, 'authenticated', 'authenticated', 'g3-ivan@example.invalid', false, now(), now()),
  (:'jonah'::uuid, 'authenticated', 'authenticated', 'g3-jonah@example.invalid', false, now(), now()),
  (:'kai'::uuid, 'authenticated', 'authenticated', 'g3-kai@example.invalid', false, now(), now()),
  (:'lena'::uuid, 'authenticated', 'authenticated', 'g3-lena@example.invalid', false, now(), now()),
  (:'merger'::uuid, 'authenticated', 'authenticated', 'g3-merger@example.invalid', false, now(), now());

UPDATE public.profiles AS p
SET display_handle = v.display_handle
FROM (VALUES
  (:'alice'::uuid, 'Handle-Alice-1'),
  (:'bob'::uuid, 'Handle-Bob-2'),
  (:'cara'::uuid, 'Handle-Cara-3'),
  (:'dan'::uuid, 'Handle-Dan-4'),
  (:'eve'::uuid, 'Handle-Eve-5'),
  (:'finn'::uuid, 'Handle-Finn-6'),
  (:'gus'::uuid, 'Handle-Gus-7'),
  (:'hana'::uuid, 'Handle-Hana-8'),
  (:'ivan'::uuid, 'Handle-Ivan-9'),
  (:'jonah'::uuid, 'Handle-Jonah-10'),
  (:'kai'::uuid, 'Handle-Kai-11'),
  (:'lena'::uuid, 'Handle-Lena-12'),
  (:'merger'::uuid, 'Handle-Merger-13')
) AS v(user_id, display_handle)
WHERE p.user_id = v.user_id;

UPDATE public.profiles
SET merged_into_user_id = :'alice'::uuid
WHERE user_id = :'merger'::uuid;

-- Device identity handles intentionally differ from profile handles: group
-- RPCs must always copy public.profiles.display_handle.
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint,
  display_handle, is_primary, revoked_at, created_at, updated_at
)
SELECT
  repeat(v.k, 43), v.user_id, 'anon_g3_' || v.slug, 'fp_g3_' || v.slug,
  'Device-' || v.slug, true, NULL, now(), now()
FROM (VALUES
  ('A'::text, :'alice'::uuid, 'alice'),
  ('B'::text, :'bob'::uuid, 'bob'),
  ('C'::text, :'cara'::uuid, 'cara'),
  ('D'::text, :'dan'::uuid, 'dan'),
  ('E'::text, :'eve'::uuid, 'eve'),
  ('F'::text, :'finn'::uuid, 'finn'),
  ('G'::text, :'gus'::uuid, 'gus'),
  ('H'::text, :'hana'::uuid, 'hana'),
  ('I'::text, :'ivan'::uuid, 'ivan'),
  ('J'::text, :'jonah'::uuid, 'jonah'),
  ('K'::text, :'kai'::uuid, 'kai'),
  ('L'::text, :'lena'::uuid, 'lena'),
  ('M'::text, :'merger'::uuid, 'merger')
) AS v(k, user_id, slug);

-- A revoked device key for Alice to verify the auth context check.
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint,
  display_handle, is_primary, revoked_at, created_at, updated_at
) VALUES (
  repeat('X', 43), :'alice'::uuid, 'anon_g3_alice_revoked', 'fp_g3_alice_revoked',
  'Device-alice-revoked', false, now(), now(), now()
);

INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
)
SELECT
  'habit-' || v.slug || '-1', v.user_id, 'Habit ' || v.slug,
  'walk', 'slate', 'daily', 7, 0, now(), now()
FROM (VALUES
  ('alice', :'alice'::uuid), ('bob', :'bob'::uuid), ('cara', :'cara'::uuid),
  ('dan', :'dan'::uuid), ('eve', :'eve'::uuid), ('finn', :'finn'::uuid),
  ('gus', :'gus'::uuid), ('hana', :'hana'::uuid), ('ivan', :'ivan'::uuid),
  ('jonah', :'jonah'::uuid), ('kai', :'kai'::uuid), ('lena', :'lena'::uuid)
) AS v(slug, user_id);

INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES
  ('habit-alice-2', :'alice'::uuid, 'Habit alice 2', 'walk', 'slate', 'daily', 7, 0, now(), now()),
  ('habit-bob-2', :'bob'::uuid, 'Habit bob 2', 'walk', 'slate', 'daily', 7, 0, now(), now()),
  ('habit-alice-archived', :'alice'::uuid, 'Habit archived', 'walk', 'slate', 'daily', 7, 0, now(), now()),
  ('habit-alice-deleted', :'alice'::uuid, 'Habit deleted', 'walk', 'slate', 'daily', 7, 0, now(), now()),
  ('habit-alice-reflection', :'alice'::uuid, 'Habit reflection', 'journal', 'violet', 'daily', 7, 0, now(), now());

UPDATE public.habits SET archived_at = now() WHERE id = 'habit-alice-archived';
UPDATE public.habits SET deleted_at = now() WHERE id = 'habit-alice-deleted';
UPDATE public.habits SET habit_kind = 'reflection' WHERE id = 'habit-alice-reflection';

-- ---------------------------------------------------------------------------
-- 2. RPC shape, security definer, search_path, privileges, scope
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'all 7 G3 RPCs and the G4 groups_pull RPC exist with expected signatures',
  to_regprocedure('public.create_habit_group(text,text,text,text,integer,text,text)') IS NOT NULL
    AND to_regprocedure('public.join_habit_group(text,text,text,text)') IS NOT NULL
    AND to_regprocedure('public.set_habit_group_link(text,text,text)') IS NOT NULL
    AND to_regprocedure('public.leave_habit_group(text,text,text)') IS NOT NULL
    AND to_regprocedure('public.update_habit_group(text,text,text,text)') IS NOT NULL
    AND to_regprocedure('public.create_habit_group_invite(text,text)') IS NOT NULL
    AND to_regprocedure('public.revoke_habit_group_invite(text,text)') IS NOT NULL
    AND to_regprocedure('public.groups_pull(text)') IS NOT NULL
);

SELECT pg_temp.assert_true(
  'all 7 group RPCs are SECURITY DEFINER, SET search_path = empty, returning jsonb',
  (
    SELECT count(*) = 7
    FROM pg_proc AS p
    WHERE p.pronamespace = 'public'::regnamespace
      AND p.proname IN (
        'create_habit_group', 'join_habit_group', 'set_habit_group_link',
        'leave_habit_group', 'update_habit_group',
        'create_habit_group_invite', 'revoke_habit_group_invite'
      )
      AND p.prosecdef
      AND p.proconfig @> ARRAY['search_path=""']::text[]
      AND p.prorettype = 'jsonb'::regtype
  )
);

SELECT pg_temp.assert_true(
  'groups_pull is SECURITY DEFINER with empty search_path and exact EXECUTE roles',
  (SELECT p.prosecdef AND p.proconfig @> ARRAY['search_path=""']::text[]
     FROM pg_proc p
    WHERE p.oid = 'public.groups_pull(text)'::regprocedure)
    AND has_function_privilege('authenticated', 'public.groups_pull(text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.groups_pull(text)', 'EXECUTE')
);

SELECT pg_temp.assert_true(
  'authenticated can execute all 7 RPCs; anon cannot',
  has_function_privilege('authenticated', 'public.create_habit_group(text,text,text,text,integer,text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.join_habit_group(text,text,text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.set_habit_group_link(text,text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.leave_habit_group(text,text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.update_habit_group(text,text,text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.create_habit_group_invite(text,text)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.revoke_habit_group_invite(text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.create_habit_group(text,text,text,text,integer,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.join_habit_group(text,text,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.set_habit_group_link(text,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.leave_habit_group(text,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.update_habit_group(text,text,text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.create_habit_group_invite(text,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public.revoke_habit_group_invite(text,text)', 'EXECUTE')
);

SELECT pg_temp.assert_true(
  'internal group helpers are not executable by authenticated or anon',
  NOT has_function_privilege('authenticated', 'public._habit_group_parse_uuid(text)', 'EXECUTE')
    AND NOT has_function_privilege('authenticated', 'public._habit_group_is_linkable_habit(uuid,text)', 'EXECUTE')
    AND NOT has_function_privilege('authenticated', 'public._habit_group_generate_invite_code()', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public._habit_group_parse_uuid(text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public._habit_group_is_linkable_habit(uuid,text)', 'EXECUTE')
    AND NOT has_function_privilege('anon', 'public._habit_group_generate_invite_code()', 'EXECUTE')
);

-- ---------------------------------------------------------------------------
-- 3. anon denied, authenticated auth/device gating
-- ---------------------------------------------------------------------------

SET LOCAL ROLE anon;
SELECT pg_temp.as_user(NULL);
SELECT pg_temp.assert_fails_msg(
  'anon denied create_habit_group',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  NULL, '42501'
);
SELECT pg_temp.assert_fails_msg(
  'anon denied join_habit_group',
  $q$SELECT public.join_habit_group(repeat('A',43), 'ABCD2345', 'habit-alice-1', '2026-12-30')$q$,
  NULL, '42501'
);
RESET ROLE;

SET LOCAL ROLE authenticated;

SELECT pg_temp.as_user(NULL);
SELECT pg_temp.assert_fails_msg(
  'missing jwt sub gives auth_required',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'auth_required', 'P0001'
);

SELECT pg_temp.as_user('a9999999-0000-4000-8000-000000000099'::uuid);
SELECT pg_temp.assert_fails_msg(
  'missing profile gives auth_required',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'auth_required', 'P0001'
);

SELECT pg_temp.as_user(:'merger'::uuid);
SELECT pg_temp.assert_fails_msg(
  'merged profile gives account_merged',
  $q$SELECT public.create_habit_group(repeat('M',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'account_merged', 'P0001'
);

SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.assert_fails_msg(
  'wrong device key gives device_key_not_bound',
  $q$SELECT public.create_habit_group(repeat('B',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'device_key_not_bound', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'null device key gives device_key_not_bound',
  $q$SELECT public.create_habit_group(NULL::text, 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'device_key_not_bound', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'revoked device key gives device_key_not_bound',
  $q$SELECT public.create_habit_group(repeat('X',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'device_key_not_bound', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join also enforces auth context before payload validation',
  $q$SELECT public.join_habit_group('', 'bad', 'bad', 'bad')$q$,
  'device_key_not_bound', 'P0001'
);

-- ---------------------------------------------------------------------------
-- 4. create_habit_group validation and happy path
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_fails_msg(
  'create blank name -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), '   ', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create padded name -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), ' Crew ', 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create name over 48 chars -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), repeat('n',49), 'Run', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create blank title -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', ' ', 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create title over 60 chars -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', repeat('t',61), 'daily', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create unknown frequency -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'monthly', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create daily target not 7 -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 6, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create weekly target 0 -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'weekly', 0, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create weekly target 7 -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'weekly', 7, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create null target -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', NULL::integer, 'habit-alice-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create blank habit_id -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, '', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create habit_id over 128 -> invalid_payload',
  format($q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, %L, '2026-12-30')$q$, repeat('h', 129)),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create malformed local_date -> invalid_payload',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-1', '2026-1-1')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create with another user''s habit -> habit_not_linkable',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-bob-1', '2026-12-30')$q$,
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create with archived habit -> habit_not_linkable',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-archived', '2026-12-30')$q$,
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create with deleted habit -> habit_not_linkable',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-deleted', '2026-12-30')$q$,
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create with reflection habit -> habit_not_linkable',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-alice-reflection', '2026-12-30')$q$,
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create with unsynced habit -> habit_not_linkable',
  $q$SELECT public.create_habit_group(repeat('A',43), 'Crew', 'Run', 'daily', 7, 'habit-absent', '2026-12-30')$q$,
  'habit_not_linkable', 'P0001'
);

-- Happy path: daily group, owner membership and link.
SELECT pg_temp.call($q$SELECT public.create_habit_group(
  repeat('A',43), 'Morning Crew', 'Morning Run', 'daily', 7,
  'habit-alice-1', '2026-12-30')$q$) AS create1
\gset
SELECT (:'create1'::jsonb ->> 'group_id') AS g1
\gset
SELECT (:'create1'::jsonb ->> 'member_id') AS m1
\gset

SELECT pg_temp.assert_keys('create returns exactly group_id,member_id', :'create1'::jsonb, ARRAY['group_id','member_id']::text[]);

RESET ROLE;
SELECT pg_temp.assert_true(
  'create stores the group with fixed defaults',
  (
    SELECT count(*) = 1
    FROM public.habit_groups
    WHERE id = :'g1'::uuid
      AND name = 'Morning Crew'
      AND shared_habit_title = 'Morning Run'
      AND frequency = 'daily'
      AND weekly_target = 7
      AND max_members = 8
      AND deleted_at IS NULL
      AND updated_at = created_at
  )
);
SELECT pg_temp.assert_true(
  'create stores the owner membership with server profile handle',
  (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE id = :'m1'::uuid
      AND group_id = :'g1'::uuid
      AND user_id = :'alice'::uuid
      AND display_handle = 'Handle-Alice-1'
      AND role = 'owner'
      AND joined_date = DATE '2026-12-30'
      AND left_at IS NULL
      AND left_date IS NULL
  )
);
SELECT pg_temp.assert_true(
  'create stores the owner link to the chosen habit',
  (
    SELECT count(*) = 1
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid
      AND user_id = :'alice'::uuid
      AND habit_id = 'habit-alice-1'
  )
);

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'alice'::uuid);

-- Weekly bounds accepted at the edge (48-char name, 60-emoji title, target 6).
SELECT pg_temp.call($q$SELECT public.create_habit_group(
  repeat('A',43), repeat('n',48), repeat('🏃',60), 'weekly', 6,
  'habit-alice-2', '2026-12-30')$q$) AS create_edge
\gset
SELECT (:'create_edge'::jsonb ->> 'group_id') AS g_edge
\gset
RESET ROLE;
SELECT pg_temp.assert_true(
  'create accepts 48-char name, 60-emoji title, weekly target 6',
  (
    SELECT count(*) = 1
    FROM public.habit_groups
    WHERE id = :'g_edge'::uuid
      AND char_length(name) = 48
      AND char_length(shared_habit_title) = 60
      AND frequency = 'weekly'
      AND weekly_target = 6
  )
);

-- ---------------------------------------------------------------------------
-- 5. update_habit_group: owner-only, validation, frequency/target immutable
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;

SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.assert_fails_msg(
  'non-owner update on existing group -> not_owner',
  format($q$SELECT public.update_habit_group(repeat('B',43), %L, 'Hacked', 'Hacked')$q$, :'g1'),
  'not_owner', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'update malformed group_id -> invalid_payload',
  $q$SELECT public.update_habit_group(repeat('B',43), 'not-a-uuid', 'Hacked', 'Hacked')$q$,
  'invalid_payload', 'P0001'
);

SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.assert_fails_msg(
  'update unknown group -> not_owner',
  $q$SELECT public.update_habit_group(repeat('A',43), '99999999-9999-4999-8999-999999999999', 'New', 'New')$q$,
  'not_owner', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'update blank name -> invalid_payload',
  format($q$SELECT public.update_habit_group(repeat('A',43), %L, '  ', 'Run')$q$, :'g1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'update padded title -> invalid_payload',
  format($q$SELECT public.update_habit_group(repeat('A',43), %L, 'Crew', ' Run ')$q$, :'g1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'update title over 60 chars -> invalid_payload',
  format($q$SELECT public.update_habit_group(repeat('A',43), %L, 'Crew', %L)$q$, :'g1', repeat('t', 61)),
  'invalid_payload', 'P0001'
);

SELECT pg_temp.call(format($q$SELECT public.update_habit_group(
  repeat('A',43), %L, 'Morning Crew II', 'Morning Run II')$q$, :'g1')) AS upd1
\gset
SELECT pg_temp.assert_keys('update returns group_id,updated_at', :'upd1'::jsonb, ARRAY['group_id','updated_at']::text[]);
SELECT (:'upd1'::jsonb ->> 'updated_at') AS upd1_ts
\gset
SELECT pg_temp.assert_true(
  'update returns UTC ISO-8601 timestamp',
  :'upd1_ts' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z$'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'update changes name/title only; frequency and target immutable',
  (
    SELECT count(*) = 1
    FROM public.habit_groups
    WHERE id = :'g1'::uuid
      AND name = 'Morning Crew II'
      AND shared_habit_title = 'Morning Run II'
      AND frequency = 'daily'
      AND weekly_target = 7
      AND :'upd1_ts'::timestamptz = updated_at
  )
);

-- ---------------------------------------------------------------------------
-- 6. Invite creation and revocation
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;

SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.assert_fails_msg(
  'non-owner create invite -> not_owner',
  format($q$SELECT public.create_habit_group_invite(repeat('B',43), %L)$q$, :'g1'),
  'not_owner', 'P0001'
);

SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.assert_fails_msg(
  'create invite malformed group_id -> invalid_payload',
  $q$SELECT public.create_habit_group_invite(repeat('A',43), 'not-a-uuid')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'create invite unknown group -> not_owner',
  $q$SELECT public.create_habit_group_invite(repeat('A',43), '99999999-9999-4999-8999-999999999999')$q$,
  'not_owner', 'P0001'
);

SELECT pg_temp.call(format($q$SELECT public.create_habit_group_invite(repeat('A',43), %L)$q$, :'g1')) AS inv1
\gset
SELECT (:'inv1'::jsonb ->> 'code') AS code1
\gset
SELECT (:'inv1'::jsonb ->> 'expires_at') AS exp1
\gset

SELECT pg_temp.assert_keys('create invite returns code,group_id,expires_at', :'inv1'::jsonb, ARRAY['code','expires_at','group_id']::text[]);
SELECT pg_temp.assert_true(
  'invite code is 8-char Crockford Base32 and group_id matches',
  :'code1' ~ '^[0-9A-HJKMNP-TV-Z]{8}$'
    AND (:'inv1'::jsonb ->> 'group_id') = :'g1'
);
SELECT pg_temp.assert_true(
  'invite expires_at is UTC ISO-8601',
  :'exp1' ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z$'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'invite row is stored with +7 day lifetime and creator',
  (
    SELECT count(*) = 1
    FROM public.habit_group_invites
    WHERE code = :'code1'
      AND group_id = :'g1'::uuid
      AND created_by = :'alice'::uuid
      AND revoked_at IS NULL
      AND expires_at - created_at = INTERVAL '7 days'
      AND :'exp1'::timestamptz = expires_at
  )
);

-- ---------------------------------------------------------------------------
-- 7. join_habit_group: validation, errors, happy path, idempotency
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);

SELECT pg_temp.assert_fails_msg(
  'join lowercase code -> invalid_payload',
  format($q$SELECT public.join_habit_group(repeat('B',43), 'abcd2345', 'habit-bob-1', '2026-12-30')$q$),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join 7-char code -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABC2345', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join 9-char code -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABCD23456', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join code containing I excluded -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABCD123I', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join code containing L excluded -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABCD123L', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join code containing O excluded -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABCD123O', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join code containing U excluded -> invalid_payload',
  $q$SELECT public.join_habit_group(repeat('B',43), 'ABCD123U', 'habit-bob-1', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join blank habit_id -> invalid_payload',
  format($q$SELECT public.join_habit_group(repeat('B',43), %L, '', '2026-12-30')$q$, :'code1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'join malformed local_date -> invalid_payload',
  format($q$SELECT public.join_habit_group(repeat('B',43), %L, 'habit-bob-1', '12/30/2026')$q$, :'code1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_join_error(
  'join unknown valid code -> invite_not_found',
  public.join_habit_group(repeat('B',43), 'ZZZZZZZZ', 'habit-bob-1', '2026-12-30'),
  'invite_not_found'
);
SELECT pg_temp.assert_join_error(
  'join with another user''s habit -> habit_not_linkable',
  public.join_habit_group(repeat('B',43), :'code1', 'habit-alice-1', '2026-12-30'),
  'habit_not_linkable'
);
SELECT pg_temp.assert_join_error(
  'join with archived habit -> habit_not_linkable',
  public.join_habit_group(repeat('B',43), :'code1', 'habit-alice-archived', '2026-12-30'),
  'habit_not_linkable'
);
SELECT pg_temp.assert_join_error(
  'join with deleted habit -> habit_not_linkable',
  public.join_habit_group(repeat('B',43), :'code1', 'habit-alice-deleted', '2026-12-30'),
  'habit_not_linkable'
);
SELECT pg_temp.assert_join_error(
  'join with reflection habit -> habit_not_linkable',
  public.join_habit_group(repeat('B',43), :'code1', 'habit-alice-reflection', '2026-12-30'),
  'habit_not_linkable'
);
SELECT pg_temp.assert_join_error(
  'join with unsynced habit -> habit_not_linkable',
  public.join_habit_group(repeat('B',43), :'code1', 'habit-absent', '2026-12-30'),
  'habit_not_linkable'
);

-- Happy join.
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-1', '2026-12-30')$q$, :'code1')) AS join_bob
\gset
SELECT (:'join_bob'::jsonb ->> 'member_id') AS m_bob
\gset
SELECT pg_temp.assert_keys('join returns group_id,member_id', :'join_bob'::jsonb, ARRAY['group_id','member_id']::text[]);
SELECT pg_temp.assert_true(
  'join returns target group and new member id',
  (:'join_bob'::jsonb ->> 'group_id') = :'g1'
    AND (:'join_bob'::jsonb ->> 'member_id') IS NOT NULL
);

RESET ROLE;
SELECT pg_temp.assert_true(
  'join stores active member with server profile handle, not device handle',
  (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE id = :'m_bob'::uuid
      AND group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND display_handle = 'Handle-Bob-2'
      AND role = 'member'
      AND joined_date = DATE '2026-12-30'
      AND left_at IS NULL
  )
);
SELECT pg_temp.assert_true(
  'join stores member link and keeps owner link',
  (
    SELECT count(*) = 2
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid
      AND (
        (user_id = :'alice'::uuid AND habit_id = 'habit-alice-1')
        OR (user_id = :'bob'::uuid AND habit_id = 'habit-bob-1')
      )
  )
);

-- Idempotent join: same active member, no duplicate row, no link change.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-2', '2026-12-31')$q$, :'code1')) AS join_bob_again
\gset
SELECT pg_temp.assert_true(
  'idempotent join returns the same member id and group',
  (:'join_bob_again'::jsonb ->> 'member_id') = :'m_bob'
    AND (:'join_bob_again'::jsonb ->> 'group_id') = :'g1'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'idempotent join creates no duplicate active membership and leaves the link unchanged',
  (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND left_at IS NULL
  )
  AND (
    SELECT habit_id = 'habit-bob-1'
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid AND user_id = :'bob'::uuid
  )
);

-- ---------------------------------------------------------------------------
-- 8. Expired and revoked invites
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.call(format($q$SELECT public.create_habit_group_invite(repeat('A',43), %L)$q$, :'g1')) AS inv_exp
\gset
SELECT (:'inv_exp'::jsonb ->> 'code') AS code_exp
\gset

SELECT pg_temp.call(format($q$SELECT public.create_habit_group_invite(repeat('A',43), %L)$q$, :'g1')) AS inv_rev
\gset
SELECT (:'inv_rev'::jsonb ->> 'code') AS code_rev
\gset

RESET ROLE;
UPDATE public.habit_group_invites
SET expires_at = now() - INTERVAL '1 minute'
WHERE code = :'code_exp';

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'cara'::uuid);
SELECT pg_temp.assert_join_error(
  'expired invite -> invite_expired',
  public.join_habit_group(repeat('C',43), :'code_exp', 'habit-cara-1', '2026-12-30'),
  'invite_expired'
);

SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.assert_fails_msg(
  'revoke expired invite -> invite_expired',
  format($q$SELECT public.revoke_habit_group_invite(repeat('A',43), %L)$q$, :'code_exp'),
  'invite_expired', 'P0001'
);

SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.assert_fails_msg(
  'non-owner revoke -> not_owner',
  format($q$SELECT public.revoke_habit_group_invite(repeat('B',43), %L)$q$, :'code_rev'),
  'not_owner', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'revoke malformed code -> invalid_payload',
  $q$SELECT public.revoke_habit_group_invite(repeat('B',43), 'bad')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'revoke unknown valid code -> invite_not_found',
  $q$SELECT public.revoke_habit_group_invite(repeat('B',43), 'ZZZZZZZZ')$q$,
  'invite_not_found', 'P0001'
);

SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.call(format($q$SELECT public.revoke_habit_group_invite(repeat('A',43), %L)$q$, :'code_rev')) AS rev1
\gset
SELECT pg_temp.assert_keys('revoke returns code,revoked_at', :'rev1'::jsonb, ARRAY['code','revoked_at']::text[]);
SELECT pg_temp.assert_true(
  'revoke returns matching code and UTC ISO revoked_at',
  (:'rev1'::jsonb ->> 'code') = :'code_rev'
    AND (:'rev1'::jsonb ->> 'revoked_at') ~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?Z$'
);
SELECT (:'rev1'::jsonb ->> 'revoked_at') AS rev1_ts
\gset
RESET ROLE;
SELECT pg_temp.assert_true(
  'revoke sets revoked_at on the invite row',
  (
    SELECT count(*) = 1
    FROM public.habit_group_invites
    WHERE code = :'code_rev'
      AND revoked_at IS NOT NULL
      AND :'rev1_ts'::timestamptz = revoked_at
  )
);

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'cara'::uuid);
SELECT pg_temp.assert_join_error(
  'revoked invite -> invite_expired',
  public.join_habit_group(repeat('C',43), :'code_rev', 'habit-cara-1', '2026-12-30'),
  'invite_expired'
);

-- ---------------------------------------------------------------------------
-- 9. set_habit_group_link: membership, linkability, past check-ins preserved
-- ---------------------------------------------------------------------------

SELECT pg_temp.as_user(:'cara'::uuid);
SELECT pg_temp.assert_fails_msg(
  'non-member set link -> not_member',
  format($q$SELECT public.set_habit_group_link(repeat('C',43), %L, 'habit-cara-1')$q$, :'g1'),
  'not_member', 'P0001'
);
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.assert_fails_msg(
  'set link malformed group_id -> invalid_payload',
  $q$SELECT public.set_habit_group_link(repeat('B',43), 'not-a-uuid', 'habit-bob-1')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link unknown group -> not_member',
  $q$SELECT public.set_habit_group_link(repeat('B',43), '99999999-9999-4999-8999-999999999999', 'habit-bob-1')$q$,
  'not_member', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link blank habit_id -> invalid_payload',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, '')$q$, :'g1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link another user''s habit -> habit_not_linkable',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, 'habit-alice-1')$q$, :'g1'),
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link archived habit -> habit_not_linkable',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, 'habit-alice-archived')$q$, :'g1'),
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link deleted habit -> habit_not_linkable',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, 'habit-alice-deleted')$q$, :'g1'),
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link reflection habit -> habit_not_linkable',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, 'habit-alice-reflection')$q$, :'g1'),
  'habit_not_linkable', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'set link unsynced habit -> habit_not_linkable',
  format($q$SELECT public.set_habit_group_link(repeat('B',43), %L, 'habit-absent')$q$, :'g1'),
  'habit_not_linkable', 'P0001'
);

RESET ROLE;
INSERT INTO public.habit_group_checkins (group_id, user_id, local_date)
VALUES (:'g1'::uuid, :'bob'::uuid, DATE '2026-12-29');

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.set_habit_group_link(
  repeat('B',43), %L, 'habit-bob-2')$q$, :'g1')) AS link_bob
\gset
SELECT pg_temp.assert_keys('set link returns group_id,habit_id', :'link_bob'::jsonb, ARRAY['group_id','habit_id']::text[]);
SELECT pg_temp.assert_true(
  'set link returns target group and new habit id',
  (:'link_bob'::jsonb ->> 'group_id') = :'g1'
    AND (:'link_bob'::jsonb ->> 'habit_id') = 'habit-bob-2'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'set link updates only the caller''s link and keeps past check-ins',
  (
    SELECT count(*) = 1
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND habit_id = 'habit-bob-2'
      AND updated_at >= created_at
  )
  AND (
    SELECT count(*) = 1
    FROM public.habit_group_checkins
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND local_date = DATE '2026-12-29'
      AND deleted_at IS NULL
  )
  AND (
    SELECT habit_id = 'habit-alice-1'
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid AND user_id = :'alice'::uuid
  )
);

-- ---------------------------------------------------------------------------
-- 10. leave_habit_group: errors, non-owner leave, rejoin history
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'cara'::uuid);
SELECT pg_temp.assert_fails_msg(
  'non-member leave -> not_member',
  format($q$SELECT public.leave_habit_group(repeat('C',43), %L, '2026-12-30')$q$, :'g1'),
  'not_member', 'P0001'
);

SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.assert_fails_msg(
  'leave malformed group_id -> invalid_payload',
  $q$SELECT public.leave_habit_group(repeat('B',43), 'not-a-uuid', '2026-12-30')$q$,
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'leave malformed local_date -> invalid_payload',
  format($q$SELECT public.leave_habit_group(repeat('B',43), %L, '2026-99-99')$q$, :'g1'),
  'invalid_payload', 'P0001'
);
SELECT pg_temp.assert_fails_msg(
  'leave local_date before joined_date -> invalid_payload',
  format($q$SELECT public.leave_habit_group(repeat('B',43), %L, '2026-12-29')$q$, :'g1'),
  'invalid_payload', 'P0001'
);

SELECT pg_temp.call(format($q$SELECT public.leave_habit_group(
  repeat('B',43), %L, '2026-12-30')$q$, :'g1')) AS leave_bob
\gset
SELECT pg_temp.assert_keys(
  'leave returns group_id,left,deleted,new_owner_user_id',
  :'leave_bob'::jsonb,
  ARRAY['deleted','group_id','left','new_owner_user_id']::text[]
);
SELECT pg_temp.assert_true(
  'non-owner leave reports left, not deleted, no new owner',
  (:'leave_bob'::jsonb ->> 'group_id') = :'g1'
    AND (:'leave_bob'::jsonb ->> 'left')::boolean IS TRUE
    AND (:'leave_bob'::jsonb ->> 'deleted')::boolean IS FALSE
    AND (:'leave_bob'::jsonb -> 'new_owner_user_id') = 'null'::jsonb
);
SELECT pg_temp.assert_fails_msg(
  'repeated leave -> not_member',
  format($q$SELECT public.leave_habit_group(repeat('B',43), %L, '2026-12-30')$q$, :'g1'),
  'not_member', 'P0001'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'leave marks membership left and preserves own link and past check-ins',
  (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND left_at IS NOT NULL
      AND left_date = DATE '2026-12-30'
  )
  AND EXISTS (
    SELECT 1
    FROM public.habit_group_links
    WHERE group_id = :'g1'::uuid AND user_id = :'bob'::uuid
      AND habit_id = 'habit-bob-2'
  )
  AND EXISTS (
    SELECT 1
    FROM public.habit_group_checkins
    WHERE group_id = :'g1'::uuid AND user_id = :'bob'::uuid
      AND local_date = DATE '2026-12-29'
  )
);

-- Rejoin after leaving adds a new membership row but only one active.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-1', '2026-12-30')$q$, :'code1')) AS rejoin_bob
\gset
SELECT (:'rejoin_bob'::jsonb ->> 'member_id') AS m_bob2
\gset
RESET ROLE;
SELECT pg_temp.assert_true(
  'rejoin creates a new active row while preserving the left row',
  :'m_bob2' <> :'m_bob'
  AND (
    SELECT count(*) = 2
    FROM public.habit_group_members
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
  )
  AND (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE group_id = :'g1'::uuid
      AND user_id = :'bob'::uuid
      AND left_at IS NULL
  )
);

-- ---------------------------------------------------------------------------
-- 11. Rate limiting: 10 join attempts per 10 minutes per caller
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'kai'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('K',43), %L, 'habit-kai-1', '2026-12-30')$q$, :'code1')) AS join_kai
\gset
SELECT (:'join_kai'::jsonb ->> 'member_id') AS m_kai
\gset

-- Nine more successful idempotent attempts bring Kai to exactly 10.
SELECT pg_temp.assert_true(
  'attempts 2..10 succeed as idempotent no-ops',
  (
    SELECT count(*) = 9
    FROM generate_series(1, 9) AS n
    WHERE (
      pg_temp.call(format($q$SELECT public.join_habit_group(
        repeat('K',43), %L, 'habit-kai-1', '2026-12-30')$q$, :'code1')) ->> 'member_id'
    ) = :'m_kai'
  )
);

SELECT pg_temp.assert_join_error(
  '11th join attempt within 10 minutes -> rate_limited',
  public.join_habit_group(repeat('K',43), :'code1', 'habit-kai-1', '2026-12-30'),
  'rate_limited'
);

RESET ROLE;
SELECT pg_temp.assert_true(
  'rate limit counts 10 attempts for Kai during the window',
  (
    SELECT COALESCE(sum(attempt_count), 0) = 10
    FROM public.habit_group_join_attempts
    WHERE user_id = :'kai'::uuid
      AND window_start > now() - INTERVAL '10 minutes'
  )
);

-- Unknown-invite failures are counted and persist rather than rolling back.
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'lena'::uuid);
SELECT pg_temp.assert_join_error(
  'first unknown invite persists a counted failure',
  public.join_habit_group(repeat('L',43), 'ZZZZZZZZ', 'habit-lena-1', '2026-12-30'),
  'invite_not_found'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'unknown invite attempt remains in the counter table',
  (
    SELECT COALESCE(sum(attempt_count),0)=1
    FROM public.habit_group_join_attempts
    WHERE user_id=:'lena'::uuid AND window_start>now()-INTERVAL '10 minutes'
  )
);
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'lena'::uuid);
DO $$
DECLARE
  v_result jsonb;
BEGIN
  FOR i IN 1..9 LOOP
    v_result := public.join_habit_group(
      repeat('L',43),'ZZZZZZZZ','habit-lena-1','2026-12-30'
    );
    IF v_result IS DISTINCT FROM jsonb_build_object('ok',false,'error_code','invite_not_found') THEN
      RAISE EXCEPTION 'FAIL [attempts 2..10]: unexpected result %', v_result;
    END IF;
  END LOOP;
END;
$$;
SELECT pg_temp.assert_join_error(
  '11th unknown invite is rate limited',
  public.join_habit_group(repeat('L',43), 'ZZZZZZZZ', 'habit-lena-1', '2026-12-30'),
  'rate_limited'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'ten unknown invites persist exactly ten attempts',
  (
    SELECT COALESCE(sum(attempt_count),0)=10
    FROM public.habit_group_join_attempts
    WHERE user_id=:'lena'::uuid AND window_start>now()-INTERVAL '10 minutes'
  )
);
DELETE FROM public.habit_group_join_attempts WHERE user_id=:'lena'::uuid;

-- Expire the caller's attempts: the next join is accepted again.
UPDATE public.habit_group_join_attempts
SET window_start = window_start - INTERVAL '11 minutes'
WHERE user_id = :'kai'::uuid;

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'kai'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('K',43), %L, 'habit-kai-1', '2026-12-30')$q$, :'code1')) AS join_kai_after
\gset
SELECT pg_temp.assert_true(
  'join succeeds again after the 10-minute window',
  (:'join_kai_after'::jsonb ->> 'member_id') = :'m_kai'
);

-- Pre-seeded attempts (service_role writes) also block join and do not create
-- a membership while limited.
RESET ROLE;
INSERT INTO public.habit_group_join_attempts (user_id, window_start, attempt_count)
VALUES (:'lena'::uuid, now() - INTERVAL '5 minutes', 10);

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'lena'::uuid);
SELECT pg_temp.assert_join_error(
  'pre-seeded 10 attempts -> rate_limited',
  public.join_habit_group(repeat('L',43), :'code1', 'habit-lena-1', '2026-12-30'),
  'rate_limited'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'rate-limited join creates no membership',
  NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members
    WHERE group_id = :'g1'::uuid AND user_id = :'lena'::uuid
  )
);
UPDATE public.habit_group_join_attempts
SET window_start = window_start - INTERVAL '11 minutes'
WHERE user_id = :'lena'::uuid;

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'lena'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('L',43), %L, 'habit-lena-1', '2026-12-30')$q$, :'code1')) AS join_lena
\gset
SELECT (:'join_lena'::jsonb ->> 'member_id') AS m_lena
\gset
RESET ROLE;
SELECT pg_temp.assert_true(
  'expired attempts allow the join and store a membership',
  (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE id = :'m_lena'::uuid
      AND group_id = :'g1'::uuid
      AND user_id = :'lena'::uuid
      AND left_at IS NULL
  )
);

-- ---------------------------------------------------------------------------
-- 12. Capacity: max 8 active members, 9th group_full, idempotent at capacity
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.call($q$SELECT public.create_habit_group(
  repeat('A',43), 'Capacity Crew', 'Capacity Habit', 'daily', 7,
  'habit-alice-1', '2026-12-30')$q$) AS create2
\gset
SELECT (:'create2'::jsonb ->> 'group_id') AS g2
\gset
SELECT pg_temp.call(format($q$SELECT public.create_habit_group_invite(repeat('A',43), %L)$q$, :'g2')) AS inv2
\gset
SELECT (:'inv2'::jsonb ->> 'code') AS code2
\gset

-- Bob (already in g1) plus six more fill the group to 8 including the owner.
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-1', '2026-12-30')$q$, :'code2')) AS join_bob_g2
\gset
SELECT (:'join_bob_g2'::jsonb ->> 'member_id') AS m_bob_g2
\gset
SELECT pg_temp.as_user(:'cara'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('C',43), %L, 'habit-cara-1', '2026-12-30')$q$, :'code2')) AS join_cara_g2
\gset
SELECT pg_temp.as_user(:'dan'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('D',43), %L, 'habit-dan-1', '2026-12-30')$q$, :'code2')) AS join_dan_g2
\gset
SELECT pg_temp.as_user(:'eve'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('E',43), %L, 'habit-eve-1', '2026-12-30')$q$, :'code2')) AS join_eve_g2
\gset
SELECT pg_temp.as_user(:'finn'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('F',43), %L, 'habit-finn-1', '2026-12-30')$q$, :'code2')) AS join_finn_g2
\gset
SELECT pg_temp.as_user(:'gus'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('G',43), %L, 'habit-gus-1', '2026-12-30')$q$, :'code2')) AS join_gus_g2
\gset
SELECT pg_temp.as_user(:'hana'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('H',43), %L, 'habit-hana-1', '2026-12-30')$q$, :'code2')) AS join_hana_g2
\gset
RESET ROLE;
SELECT pg_temp.assert_true(
  'capacity group has exactly 8 active members',
  (
    SELECT count(*) = 8
    FROM public.habit_group_members
    WHERE group_id = :'g2'::uuid
      AND left_at IS NULL
  )
);

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'ivan'::uuid);
SELECT pg_temp.assert_join_error(
  '9th member -> group_full',
  public.join_habit_group(
    repeat('I',43), :'code2', 'habit-ivan-1', '2026-12-30'
  ),
  'group_full'
);

-- An existing member re-joining at capacity is an idempotent no-op, not full.
RESET ROLE;
DELETE FROM public.habit_group_join_attempts WHERE user_id=:'bob'::uuid;
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-1', '2026-12-30')$q$, :'code2')) AS join_bob_g2_again
\gset
SELECT pg_temp.assert_true(
  'idempotent join at capacity returns the same member id',
  (:'join_bob_g2_again'::jsonb ->> 'member_id') = :'m_bob_g2'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'group_full attempt did not add a 9th member',
  (
    SELECT count(*) = 8
    FROM public.habit_group_members
    WHERE group_id = :'g2'::uuid AND left_at IS NULL
  )
  AND NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members
    WHERE group_id = :'g2'::uuid AND user_id = :'ivan'::uuid
  )
);

-- ---------------------------------------------------------------------------
-- 13. Ownership transfer to longest-standing active member; deletion when empty
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.call($q$SELECT public.create_habit_group(
  repeat('A',43), 'Ownership Crew', 'Ownership Habit', 'daily', 7,
  'habit-alice-1', '2026-12-30')$q$) AS create3
\gset
SELECT (:'create3'::jsonb ->> 'group_id') AS g3
\gset
SELECT pg_temp.call(format($q$SELECT public.create_habit_group_invite(repeat('A',43), %L)$q$, :'g3')) AS inv3
\gset
SELECT (:'inv3'::jsonb ->> 'code') AS code3
\gset

SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('B',43), %L, 'habit-bob-1', '2026-12-30')$q$, :'code3')) AS join_bob_g3
\gset
SELECT pg_temp.as_user(:'dan'::uuid);
SELECT pg_temp.call(format($q$SELECT public.join_habit_group(
  repeat('D',43), %L, 'habit-dan-1', '2026-12-30')$q$, :'code3')) AS join_dan_g3
\gset

-- Owner leaves: Bob joined before Dan, so Bob becomes owner.
SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.call(format($q$SELECT public.leave_habit_group(
  repeat('A',43), %L, '2026-12-30')$q$, :'g3')) AS leave_owner1
\gset
SELECT pg_temp.assert_true(
  'owner leave transfers ownership to longest-standing active member',
  (:'leave_owner1'::jsonb ->> 'group_id') = :'g3'
    AND (:'leave_owner1'::jsonb ->> 'left')::boolean IS TRUE
    AND (:'leave_owner1'::jsonb ->> 'deleted')::boolean IS FALSE
    AND (:'leave_owner1'::jsonb ->> 'new_owner_user_id') = :'bob'
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'ownership transfer leaves Alice left, Bob sole owner, Dan member, group alive',
  (
    SELECT count(*) = 1
    FROM public.habit_groups
    WHERE id = :'g3'::uuid AND deleted_at IS NULL
  )
  AND NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members
    WHERE group_id = :'g3'::uuid AND user_id = :'alice'::uuid AND left_at IS NULL
  )
  AND (
    SELECT left_at IS NOT NULL AND left_date = DATE '2026-12-30'
    FROM public.habit_group_members
    WHERE group_id = :'g3'::uuid AND user_id = :'alice'::uuid
  )
  AND (
    SELECT role = 'owner' AND left_at IS NULL
    FROM public.habit_group_members
    WHERE group_id = :'g3'::uuid AND user_id = :'bob'::uuid
  )
  AND (
    SELECT role = 'member' AND left_at IS NULL
    FROM public.habit_group_members
    WHERE group_id = :'g3'::uuid AND user_id = :'dan'::uuid
  )
  AND (
    SELECT count(*) = 1
    FROM public.habit_group_members
    WHERE group_id = :'g3'::uuid AND left_at IS NULL AND role = 'owner'
  )
);

-- Bob leaves: Dan becomes owner.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'bob'::uuid);
SELECT pg_temp.call(format($q$SELECT public.leave_habit_group(
  repeat('B',43), %L, '2026-12-30')$q$, :'g3')) AS leave_owner2
\gset
SELECT pg_temp.assert_true(
  'second owner leave transfers ownership to Dan',
  (:'leave_owner2'::jsonb ->> 'new_owner_user_id') = :'dan'
    AND (:'leave_owner2'::jsonb ->> 'deleted')::boolean IS FALSE
);

-- Dan (last active member) leaves: group is deleted with its rows.
SELECT pg_temp.as_user(:'dan'::uuid);
SELECT pg_temp.call(format($q$SELECT public.leave_habit_group(
  repeat('D',43), %L, '2026-12-30')$q$, :'g3')) AS leave_last
\gset
SELECT pg_temp.assert_true(
  'last active member leave deletes the group and reports deleted',
  (:'leave_last'::jsonb ->> 'group_id') = :'g3'
    AND (:'leave_last'::jsonb ->> 'left')::boolean IS TRUE
    AND (:'leave_last'::jsonb ->> 'deleted')::boolean IS TRUE
    AND (:'leave_last'::jsonb -> 'new_owner_user_id') = 'null'::jsonb
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'empty group deletion cascades members, links, invites and check-ins',
  NOT EXISTS (SELECT 1 FROM public.habit_groups WHERE id = :'g3'::uuid)
    AND NOT EXISTS (SELECT 1 FROM public.habit_group_members WHERE group_id = :'g3'::uuid)
    AND NOT EXISTS (SELECT 1 FROM public.habit_group_links WHERE group_id = :'g3'::uuid)
    AND NOT EXISTS (SELECT 1 FROM public.habit_group_invites WHERE group_id = :'g3'::uuid)
    AND NOT EXISTS (SELECT 1 FROM public.habit_group_checkins WHERE group_id = :'g3'::uuid)
);

-- Sole-member owner leave deletes immediately.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'ivan'::uuid);
SELECT pg_temp.call($q$SELECT public.create_habit_group(
  repeat('I',43), 'Solo Crew', 'Solo Habit', 'daily', 7,
  'habit-ivan-1', '2026-12-30')$q$) AS create4
\gset
SELECT (:'create4'::jsonb ->> 'group_id') AS g4
\gset
SELECT pg_temp.call(format($q$SELECT public.leave_habit_group(
  repeat('I',43), %L, '2026-12-30')$q$, :'g4')) AS leave_solo
\gset
SELECT pg_temp.assert_true(
  'sole-member owner leave deletes the group',
  (:'leave_solo'::jsonb ->> 'deleted')::boolean IS TRUE
    AND (:'leave_solo'::jsonb ->> 'new_owner_user_id') IS NULL
);
RESET ROLE;
SELECT pg_temp.assert_true(
  'solo group no longer exists',
  NOT EXISTS (SELECT 1 FROM public.habit_groups WHERE id = :'g4'::uuid)
);

-- ---------------------------------------------------------------------------
-- 14. RPC-only writes remain enforced after G3
-- ---------------------------------------------------------------------------

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user(:'alice'::uuid);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct insert into habit_group_members still denied',
  format($q$INSERT INTO public.habit_group_members
    (id, group_id, user_id, display_handle, role, joined_date)
    VALUES (gen_random_uuid(), %L, %L, 'Fake-Handle', 'owner', DATE '2026-12-30')$q$, :'g1', :'jonah'),
  NULL, '42501'
);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct update habit_groups still denied',
  format($q$UPDATE public.habit_groups SET name = 'Hacked' WHERE id = %L$q$, :'g1'),
  NULL, '42501'
);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct insert habit_group_invites still denied',
  format($q$INSERT INTO public.habit_group_invites (code, group_id, created_by, expires_at)
    VALUES ('ZZZZZZZ9', %L, %L, now() + INTERVAL '7 days')$q$, :'g1', :'alice'),
  NULL, '42501'
);
SELECT pg_temp.assert_fails_msg(
  'authenticated direct insert group checkins still denied',
  format($q$INSERT INTO public.habit_group_checkins (group_id, user_id, local_date)
    VALUES (%L, %L, DATE '2026-12-30')$q$, :'g1', :'alice'),
  NULL, '42501'
);

RESET ROLE;

ROLLBACK;
