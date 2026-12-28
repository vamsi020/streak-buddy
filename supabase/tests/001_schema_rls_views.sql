-- S2-3 SQL/RLS/View verification suite for Streak Buddy Slice 2.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

-- ---------------------------------------------------------------------------
-- Helper: assert that a SQL statement raises an expected SQLSTATE (or error).
-- ---------------------------------------------------------------------------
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
-- 1. Seed three auth users via auth.users (tests handle_new_auth_user trigger)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('11111111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'alice@example.invalid', false, now(), now()),
  ('22222222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'bob@example.invalid', false, now(), now()),
  ('33333333-3333-3333-3333-333333333333', 'authenticated', 'authenticated', NULL, true, now(), now());

SELECT pg_temp.assert_true(
  'trigger creates default anonymous profile for alice',
  EXISTS (
    SELECT 1 FROM public.profiles
    WHERE user_id = '11111111-1111-1111-1111-111111111111'
      AND visibility_tier = 'anonymous'
      AND server_rev > 0
  )
);

SELECT pg_temp.assert_true(
  'trigger creates default anonymous profile for anonymous auth user',
  EXISTS (
    SELECT 1 FROM public.profiles
    WHERE user_id = '33333333-3333-3333-3333-333333333333'
      AND visibility_tier = 'anonymous'
      AND server_rev > 0
  )
);

-- Capture alice initial rev and verify monotonic bump on update.
SELECT server_rev AS alice_rev_1
FROM public.profiles
WHERE user_id = '11111111-1111-1111-1111-111111111111' \gset

UPDATE public.profiles
SET visibility_tier = 'public',
    display_handle = 'Swift-Fox-A1B2',
    anonymous_id = 'anon_1111111111111111',
    public_key_fingerprint = 'AAAA-BBBB-CCCC-DDDD',
    updated_at = now()
WHERE user_id = '11111111-1111-1111-1111-111111111111';

SELECT server_rev AS alice_rev_2
FROM public.profiles
WHERE user_id = '11111111-1111-1111-1111-111111111111' \gset

SELECT pg_temp.assert_true(
  'server_rev bumps monotonically on profile update',
  :alice_rev_2 > :alice_rev_1
);

-- Update bob profile to public but merged (must be excluded from public views).
UPDATE public.profiles
SET visibility_tier = 'public',
    display_handle = 'Merged-Owl-C3D4',
    anonymous_id = 'anon_2222222222222222',
    merged_into_user_id = '11111111-1111-1111-1111-111111111111',
    updated_at = now()
WHERE user_id = '22222222-2222-2222-2222-222222222222';

-- Keep anonymous user profile anonymous with handle set (must be excluded from public views).
UPDATE public.profiles
SET display_handle = 'Hidden-Wolf-E5F6',
    anonymous_id = 'anon_3333333333333333',
    updated_at = now()
WHERE user_id = '33333333-3333-3333-3333-333333333333';

-- ---------------------------------------------------------------------------
-- 2. Verify schema CHECK, UNIQUE, partial UNIQUE, and server_rev triggers
-- ---------------------------------------------------------------------------
-- device_identities: allow one active primary, reject second active primary, allow revoked primary.
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
  is_primary, revoked_at, created_at, updated_at
) VALUES (
  'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
  '11111111-1111-1111-1111-111111111111',
  'anon_1111111111111111',
  'AAAA-BBBB-CCCC-DDDD',
  'Swift-Fox-A1B2',
  true, NULL, now(), now()
);

SELECT pg_temp.assert_fails(
  'device_identities rejects second active primary per user',
  $$INSERT INTO public.device_identities (
      public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
      is_primary, revoked_at, created_at, updated_at
    ) VALUES (
      'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB',
      '11111111-1111-1111-1111-111111111111',
      'anon_1111111111111111',
      'EEEE-FFFF-0000-1111',
      'Swift-Fox-A1B2',
      true, NULL, now(), now()
    )$$,
  '23505'
);

-- Revoked primary does NOT conflict with active primary.
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
  is_primary, revoked_at, created_at, updated_at
) VALUES (
  'CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC',
  '11111111-1111-1111-1111-111111111111',
  'anon_1111111111111111',
  '2222-3333-4444-5555',
  'Swift-Fox-A1B2',
  true, now(), now(), now()
);

-- habits: valid active, archived, and deleted rows for alice; valid row for bob.
INSERT INTO public.habits (
  id, user_id, title, description, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, initial_shields, shields_remaining,
  created_at, updated_at, archived_at, deleted_at
) VALUES
  ('habit-alice-active', '11111111-1111-1111-1111-111111111111', 'Morning Run', 'Easy 5k', 'run', 'ocean', 'weekly', 4, 3, 1, 1, now(), now(), NULL, NULL),
  ('habit-alice-archived', '11111111-1111-1111-1111-111111111111', 'Old Habit', NULL, 'book', 'slate', 'daily', 7, 0, 1, 1, now(), now(), now(), NULL),
  ('habit-alice-deleted', '11111111-1111-1111-1111-111111111111', 'Deleted Habit', NULL, 'flame', 'ember', 'daily', 7, 0, 1, 1, now(), now(), NULL, now()),
  ('habit-bob-merged', '22222222-2222-2222-2222-222222222222', 'Merged Habit', NULL, 'gym', 'forest', 'daily', 7, 0, 1, 1, now(), now(), NULL, NULL);

SELECT pg_temp.assert_fails(
  'habits rejects empty title',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-1', '11111111-1111-1111-1111-111111111111', '   ', 'run', 'ember', 'daily', 7, 0, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects title > 60 chars',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-2', '11111111-1111-1111-1111-111111111111', repeat('a', 61), 'run', 'ember', 'daily', 7, 0, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects invalid icon_key',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-3', '11111111-1111-1111-1111-111111111111', 'Test', 'rocket', 'ember', 'daily', 7, 0, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects invalid color_key',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-4', '11111111-1111-1111-1111-111111111111', 'Test', 'run', 'pink', 'daily', 7, 0, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects daily with target != 7',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-5', '11111111-1111-1111-1111-111111111111', 'Test', 'run', 'ember', 'daily', 5, 2, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects rest_days_per_week mismatch',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-bad-6', '11111111-1111-1111-1111-111111111111', 'Test', 'run', 'ember', 'weekly', 4, 2, now(), now())$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'habits rejects shields > 3',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, initial_shields, created_at, updated_at)
    VALUES ('h-bad-7', '11111111-1111-1111-1111-111111111111', 'Test', 'run', 'ember', 'daily', 7, 0, 4, now(), now())$$,
  '23514'
);

-- habit_pause_periods: date order check + no cross-table FK requirement.
INSERT INTO public.habit_pause_periods (
  id, user_id, habit_id, start_date, end_date, started_at, ended_at, created_at
) VALUES (
  'migration-archive-habit-alice-archived',
  '11111111-1111-1111-1111-111111111111',
  'habit-not-yet-inserted-ok',
  DATE '2026-12-01',
  NULL,
  now(),
  NULL,
  now()
);

SELECT pg_temp.assert_fails(
  'habit_pause_periods rejects end_date < start_date',
  $$INSERT INTO public.habit_pause_periods (id, user_id, habit_id, start_date, end_date, started_at, created_at)
    VALUES ('p-bad-1', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-10', DATE '2026-12-09', now(), now())$$,
  '23514'
);

-- check_ins: unique (user_id, habit_id, local_date) + note <= 280.
INSERT INTO public.check_ins (
  id, user_id, habit_id, local_date, note, created_at, updated_at
) VALUES (
  'ci-alice-1', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-27', 'Felt great', now(), now()
);

SELECT pg_temp.assert_fails(
  'check_ins enforces unique (user_id, habit_id, local_date)',
  $$INSERT INTO public.check_ins (id, user_id, habit_id, local_date, created_at, updated_at)
    VALUES ('ci-alice-dup', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-27', now(), now())$$,
  '23505'
);

SELECT pg_temp.assert_fails(
  'check_ins rejects note > 280 chars',
  $$INSERT INTO public.check_ins (id, user_id, habit_id, local_date, note, created_at, updated_at)
    VALUES ('ci-alice-long', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-28', repeat('x', 281), now(), now())$$,
  '23514'
);

-- shield_usages: unique (user_id, habit_id, covered_date) + reason enum.
INSERT INTO public.shield_usages (
  id, user_id, habit_id, covered_date, reason, created_at
) VALUES (
  'su-alice-1', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-20', 'missed_week', now()
);

SELECT pg_temp.assert_fails(
  'shield_usages enforces unique (user_id, habit_id, covered_date)',
  $$INSERT INTO public.shield_usages (id, user_id, habit_id, covered_date, reason, created_at)
    VALUES ('su-alice-dup', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-20', 'missed_day', now())$$,
  '23505'
);

SELECT pg_temp.assert_fails(
  'shield_usages rejects invalid reason',
  $$INSERT INTO public.shield_usages (id, user_id, habit_id, covered_date, reason, created_at)
    VALUES ('su-alice-bad', '11111111-1111-1111-1111-111111111111', 'habit-alice-active', DATE '2026-12-21', 'holiday', now())$$,
  '23514'
);

-- badge_unlocks: catalog check + PK (user_id, badge_id).
INSERT INTO public.badge_unlocks (
  user_id, badge_id, habit_id, unlocked_at
) VALUES (
  '11111111-1111-1111-1111-111111111111', 'first_checkin', 'habit-alice-active', now()
);

SELECT pg_temp.assert_fails(
  'badge_unlocks rejects unknown badge_id',
  $$INSERT INTO public.badge_unlocks (user_id, badge_id, unlocked_at)
    VALUES ('11111111-1111-1111-1111-111111111111', 'not_a_badge', now())$$,
  '23514'
);

-- Internal tables populated by service role / migration role for access checks.
INSERT INTO public.sync_events (event_id, user_id, entity_type, entity_id, result_status, result_payload)
VALUES ('evt-1', '11111111-1111-1111-1111-111111111111', 'habit', 'habit-alice-active', 'applied', '{}'::jsonb);

INSERT INTO public.claim_merges (idempotency_key, source_user_id, target_user_id, device_public_key, status, result)
VALUES ('idem-1', '22222222-2222-2222-2222-222222222222', '11111111-1111-1111-1111-111111111111', 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA', 'merged', '{}'::jsonb);

-- Ensure every syncable row received a unique server_rev.
SELECT pg_temp.assert_true(
  'server_rev values are unique across all syncable tables',
  (
    SELECT count(*) = count(DISTINCT server_rev)
    FROM (
      SELECT server_rev FROM public.profiles
      UNION ALL SELECT server_rev FROM public.device_identities
      UNION ALL SELECT server_rev FROM public.habits
      UNION ALL SELECT server_rev FROM public.habit_pause_periods
      UNION ALL SELECT server_rev FROM public.check_ins
      UNION ALL SELECT server_rev FROM public.shield_usages
      UNION ALL SELECT server_rev FROM public.badge_unlocks
    ) AS all_revs
  )
);

-- ---------------------------------------------------------------------------
-- 3. Verify sanitized view column whitelists (exact columns only)
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'public_profiles exposes exact whitelisted columns',
  (
    SELECT array_agg(column_name::text ORDER BY ordinal_position)
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'public_profiles'
  ) = ARRAY['display_handle', 'anonymous_id', 'created_at']::text[]
);

SELECT pg_temp.assert_true(
  'public_habits exposes exact whitelisted columns',
  (
    SELECT array_agg(column_name::text ORDER BY ordinal_position)
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name = 'public_habits'
  ) = ARRAY[
    'habit_id', 'display_handle', 'title', 'icon_key',
    'color_key', 'frequency_type', 'target_days_per_week'
  ]::text[]
);

-- ---------------------------------------------------------------------------
-- 4. Verify anon role is denied ALL base tables, internal tables, and views
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT pg_temp.assert_fails('anon denied profiles', 'SELECT 1 FROM public.profiles', '42501');
SELECT pg_temp.assert_fails('anon denied device_identities', 'SELECT 1 FROM public.device_identities', '42501');
SELECT pg_temp.assert_fails('anon denied habits', 'SELECT 1 FROM public.habits', '42501');
SELECT pg_temp.assert_fails('anon denied habit_pause_periods', 'SELECT 1 FROM public.habit_pause_periods', '42501');
SELECT pg_temp.assert_fails('anon denied check_ins', 'SELECT 1 FROM public.check_ins', '42501');
SELECT pg_temp.assert_fails('anon denied shield_usages', 'SELECT 1 FROM public.shield_usages', '42501');
SELECT pg_temp.assert_fails('anon denied badge_unlocks', 'SELECT 1 FROM public.badge_unlocks', '42501');
SELECT pg_temp.assert_fails('anon denied sync_events', 'SELECT 1 FROM public.sync_events', '42501');
SELECT pg_temp.assert_fails('anon denied claim_merges', 'SELECT 1 FROM public.claim_merges', '42501');
SELECT pg_temp.assert_fails('anon denied public_profiles view', 'SELECT 1 FROM public.public_profiles', '42501');
SELECT pg_temp.assert_fails('anon denied public_habits view', 'SELECT 1 FROM public.public_habits', '42501');

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5. Verify authenticated owner (alice): own SELECT only, writes denied,
--    internal tables denied, public views filtered
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);

SELECT pg_temp.assert_true('alice sees only her own profile', (SELECT count(*) = 1 FROM public.profiles));
SELECT pg_temp.assert_true('alice sees only her own device_identities', (SELECT count(*) = 2 FROM public.device_identities));
SELECT pg_temp.assert_true('alice sees only her own habits', (SELECT count(*) = 3 FROM public.habits));
SELECT pg_temp.assert_true('alice sees only her own pauses', (SELECT count(*) = 1 FROM public.habit_pause_periods));
SELECT pg_temp.assert_true('alice sees only her own check_ins', (SELECT count(*) = 1 FROM public.check_ins));
SELECT pg_temp.assert_true('alice sees only her own shield_usages', (SELECT count(*) = 1 FROM public.shield_usages));
SELECT pg_temp.assert_true('alice sees only her own badge_unlocks', (SELECT count(*) = 1 FROM public.badge_unlocks));

SELECT pg_temp.assert_fails(
  'authenticated direct UPDATE on profiles denied',
  $$UPDATE public.profiles SET visibility_tier = 'anonymous' WHERE user_id = '11111111-1111-1111-1111-111111111111'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated direct INSERT on habits denied',
  $$INSERT INTO public.habits (id, user_id, title, icon_key, color_key, frequency_type, target_days_per_week, rest_days_per_week, created_at, updated_at)
    VALUES ('h-direct', '11111111-1111-1111-1111-111111111111', 'Direct', 'run', 'ember', 'daily', 7, 0, now(), now())$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated direct DELETE on check_ins denied',
  $$DELETE FROM public.check_ins WHERE id = 'ci-alice-1'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied sync_events',
  'SELECT 1 FROM public.sync_events',
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied claim_merges',
  'SELECT 1 FROM public.claim_merges',
  '42501'
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 6. Verify anonymous Supabase Auth user (role authenticated):
--    cannot read alice's base rows, CAN read sanitized public views
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', '33333333-3333-3333-3333-333333333333', true);

SELECT pg_temp.assert_true('anon-auth user sees zero alice habits', (SELECT count(*) = 0 FROM public.habits));
SELECT pg_temp.assert_true('anon-auth user sees zero alice check_ins', (SELECT count(*) = 0 FROM public.check_ins));
SELECT pg_temp.assert_true('anon-auth user sees only own profile', (SELECT count(*) = 1 FROM public.profiles));

SELECT pg_temp.assert_true(
  'public_profiles returns only public non-merged owner (alice)',
  (
    SELECT count(*) FILTER (
        WHERE anonymous_id = 'anon_1111111111111111'
          AND display_handle = 'Swift-Fox-A1B2'
      ) = 1
      AND count(*) FILTER (
        WHERE anonymous_id IN ('anon_2222222222222222', 'anon_3333333333333333')
      ) = 0
    FROM public.public_profiles
  )
);

SELECT pg_temp.assert_true(
  'public_habits returns only alice active non-archived non-deleted habit',
  (
    SELECT count(*) FILTER (
        WHERE habit_id = 'habit-alice-active'
          AND display_handle = 'Swift-Fox-A1B2'
          AND title = 'Morning Run'
      ) = 1
      AND count(*) FILTER (
        WHERE habit_id IN (
          'habit-alice-archived',
          'habit-alice-deleted',
          'habit-bob-merged'
        )
      ) = 0
    FROM public.public_habits
  )
);

SELECT pg_temp.assert_fails(
  'authenticated cannot DELETE via public_profiles view',
  $$DELETE FROM public.public_profiles WHERE anonymous_id = 'anon_1111111111111111'$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated cannot UPDATE via public_profiles view',
  $$UPDATE public.public_profiles SET display_handle = 'Hacked-0000' WHERE anonymous_id = 'anon_1111111111111111'$$,
  '42501'
);

RESET ROLE;

SELECT pg_temp.assert_true(
  'authenticated has SELECT-only privileges on sanitized public views',
  has_table_privilege('authenticated', 'public.public_profiles', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.public_profiles', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.public_profiles', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.public_profiles', 'DELETE')
    AND has_table_privilege('authenticated', 'public.public_habits', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.public_habits', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.public_habits', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.public_habits', 'DELETE')
);

ROLLBACK;

\echo 'PASS: 001_schema_rls_views.sql'
