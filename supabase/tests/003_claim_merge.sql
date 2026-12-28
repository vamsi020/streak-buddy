-- S2-5 claim_account_merge atomic idempotent Postgres RPC test suite.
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
-- 1. Role privilege checks: anon and authenticated MUST be denied (42501)
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  SET LOCAL ROLE anon;
  PERFORM pg_temp.assert_fails_msg(
    'anon cannot execute claim_account_merge (4 args)',
    $q$
      SELECT public.claim_account_merge(
        'idem-anon-1',
        NULL,
        '11110000-0000-0000-0000-000000000001'::uuid,
        repeat('A', 43)
      )
    $q$,
    NULL,
    '42501'
  );
  RESET ROLE;

  SET LOCAL ROLE authenticated;
  PERFORM pg_temp.assert_fails_msg(
    'authenticated cannot execute claim_account_merge (4 args)',
    $q$
      SELECT public.claim_account_merge(
        'idem-auth-1',
        NULL,
        '11110000-0000-0000-0000-000000000001'::uuid,
        repeat('A', 43)
      )
    $q$,
    NULL,
    '42501'
  );
  PERFORM pg_temp.assert_fails_msg(
    'authenticated cannot execute claim_account_merge (7 args)',
    $q$
      SELECT public.claim_account_merge(
        'idem-auth-2',
        NULL,
        '11110000-0000-0000-0000-000000000001'::uuid,
        repeat('A', 43),
        'anon_1',
        '1111-1111-1111-1111',
        'Test-Fox-1111'
      )
    $q$,
    NULL,
    '42501'
  );
  RESET ROLE;
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Input validation checks
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  PERFORM pg_temp.assert_fails_msg(
    'empty idempotency_key rejected',
    $q$
      SELECT public.claim_account_merge(
        '   ',
        NULL,
        '11110000-0000-0000-0000-000000000001'::uuid,
        repeat('A', 43)
      )
    $q$,
    'invalid_payload'
  );

  PERFORM pg_temp.assert_fails_msg(
    'null target_user_id rejected',
    $q$
      SELECT public.claim_account_merge(
        'idem-val-2',
        NULL,
        NULL,
        repeat('A', 43)
      )
    $q$,
    'invalid_payload'
  );

  PERFORM pg_temp.assert_fails_msg(
    'bad device key length rejected',
    $q$
      SELECT public.claim_account_merge(
        'idem-val-3',
        NULL,
        '11110000-0000-0000-0000-000000000001'::uuid,
        'short-key'
      )
    $q$,
    'invalid_payload'
  );

  PERFORM pg_temp.assert_fails_msg(
    'source equal to target rejected',
    $q$
      SELECT public.claim_account_merge(
        'idem-val-4',
        '11110000-0000-0000-0000-000000000001'::uuid,
        '11110000-0000-0000-0000-000000000001'::uuid,
        repeat('A', 43)
      )
    $q$,
    'invalid_payload'
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Seed users for merge scenarios
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('11110000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', NULL, true, now(), now()),
  ('11110000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'fresh-target@example.invalid', false, now(), now()),
  ('22220000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', NULL, true, now(), now()),
  ('22220000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'existing-target@example.invalid', false, now(), now()),
  ('33330000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'local-target@example.invalid', false, now(), now()),
  ('44440000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'third-user@example.invalid', false, now(), now()),
  ('55550000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', NULL, true, now(), now()),
  ('55550000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'rollback-target@example.invalid', false, now(), now());

-- ---------------------------------------------------------------------------
-- 4. Fresh target adopts claiming device handle/anonymous_id/fingerprint
--    + idempotency replay + idempotency conflict + source sync_push rejected
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_src uuid := '11110000-0000-0000-0000-000000000001';
  v_tgt uuid := '11110000-0000-0000-0000-000000000002';
  v_key_primary text := repeat('K', 43);
  v_key_secondary text := repeat('L', 43);
  v_res jsonb;
  v_replay jsonb;
  v_profile public.profiles;
  v_src_profile public.profiles;
  v_rev_before bigint;
  v_rev_after bigint;
  v_err text;
BEGIN
  UPDATE public.profiles
  SET primary_device_key = v_key_primary,
      display_handle = 'Solar-Fox-4821',
      anonymous_id = 'anon_solarfox000001',
      public_key_fingerprint = 'AAAA-BBBB-CCCC-DDDD',
      updated_at = '2026-12-01T10:00:00.000Z'
  WHERE user_id = v_src;

  INSERT INTO public.device_identities (
    public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
    is_primary, revoked_at, created_at, updated_at
  ) VALUES
    (v_key_primary, v_src, 'anon_solarfox000001', 'AAAA-BBBB-CCCC-DDDD', 'Solar-Fox-4821', true, NULL, '2026-12-01T10:00:00.000Z', '2026-12-01T10:00:00.000Z'),
    (v_key_secondary, v_src, 'anon_solarfox000002', 'EEEE-FFFF-0000-1111', 'Lunar-Owl-9999', false, NULL, '2026-12-01T10:05:00.000Z', '2026-12-01T10:05:00.000Z');

  INSERT INTO public.habits (
    id, user_id, title, description, icon_key, color_key,
    frequency_type, target_days_per_week, rest_days_per_week,
    initial_shields, shields_remaining, created_at, updated_at, archived_at, deleted_at
  ) VALUES (
    'habit-fresh-1', v_src, 'Morning Run', '3km easy pace', 'run', 'ember',
    'daily', 7, 0, 1, 1, '2026-12-01T08:00:00.000Z', '2026-12-02T08:00:00.000Z', NULL, NULL
  );

  INSERT INTO public.check_ins (
    id, user_id, habit_id, local_date, note, created_at, updated_at, deleted_at
  ) VALUES (
    'ci-fresh-1', v_src, 'habit-fresh-1', '2026-12-02', 'felt great', '2026-12-02T08:30:00.000Z', '2026-12-02T08:30:00.000Z', NULL
  );

  INSERT INTO public.badge_unlocks (user_id, badge_id, habit_id, unlocked_at)
  VALUES (v_src, 'first_checkin', 'habit-fresh-1', '2026-12-02T08:30:00.000Z');

  v_res := public.claim_account_merge('idem-fresh-001', v_src, v_tgt, v_key_primary);

  PERFORM pg_temp.assert_eq('fresh claim status', v_res -> 'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq('fresh claim target_user_id', v_res -> 'target_user_id', to_jsonb(v_tgt::text));
  PERFORM pg_temp.assert_eq('fresh claim adopts handle', v_res -> 'primary_handle', '"Solar-Fox-4821"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'fresh claim merged_counts',
    v_res -> 'merged_counts',
    '{"habits":1,"habit_pause_periods":0,"check_ins":1,"shield_usages":0,"badge_unlocks":1}'::jsonb
  );
  PERFORM pg_temp.assert_true('fresh claim server_rev > 0', (v_res ->> 'server_rev')::bigint > 0);

  SELECT * INTO v_profile FROM public.profiles WHERE user_id = v_tgt;
  PERFORM pg_temp.assert_true('target adopted primary_device_key', v_profile.primary_device_key = v_key_primary);
  PERFORM pg_temp.assert_true('target adopted display_handle', v_profile.display_handle = 'Solar-Fox-4821');
  PERFORM pg_temp.assert_true('target adopted anonymous_id', v_profile.anonymous_id = 'anon_solarfox000001');
  PERFORM pg_temp.assert_true('target adopted fingerprint', v_profile.public_key_fingerprint = 'AAAA-BBBB-CCCC-DDDD');

  PERFORM pg_temp.assert_true(
    'claiming device moved as primary',
    EXISTS (SELECT 1 FROM public.device_identities WHERE public_key_b64 = v_key_primary AND user_id = v_tgt AND is_primary = true AND revoked_at IS NULL)
  );
  PERFORM pg_temp.assert_true(
    'secondary device moved as non-primary',
    EXISTS (SELECT 1 FROM public.device_identities WHERE public_key_b64 = v_key_secondary AND user_id = v_tgt AND is_primary = false AND revoked_at IS NULL)
  );

  SELECT * INTO v_src_profile FROM public.profiles WHERE user_id = v_src;
  PERFORM pg_temp.assert_true('source marked merged_into_user_id', v_src_profile.merged_into_user_id = v_tgt);
  PERFORM pg_temp.assert_true('source primary_device_key cleared', v_src_profile.primary_device_key IS NULL);

  PERFORM pg_temp.assert_true(
    'source tables emptied',
    (SELECT count(*) FROM public.habits WHERE user_id = v_src) = 0
    AND (SELECT count(*) FROM public.check_ins WHERE user_id = v_src) = 0
    AND (SELECT count(*) FROM public.badge_unlocks WHERE user_id = v_src) = 0
  );

  -- Idempotency replay returns already_claimed with identical counts and NO rev bump
  v_rev_before := v_profile.server_rev;
  v_replay := public.claim_account_merge('idem-fresh-001', v_src, v_tgt, v_key_primary);
  SELECT server_rev INTO v_rev_after FROM public.profiles WHERE user_id = v_tgt;

  PERFORM pg_temp.assert_eq('replay status', v_replay -> 'status', '"already_claimed"'::jsonb);
  PERFORM pg_temp.assert_eq('replay counts preserved', v_replay -> 'merged_counts', v_res -> 'merged_counts');
  PERFORM pg_temp.assert_eq('replay server_rev preserved', v_replay -> 'server_rev', v_res -> 'server_rev');
  PERFORM pg_temp.assert_true('replay did not bump target rev', v_rev_after = v_rev_before);

  -- Idempotency conflict with mismatched device key
  PERFORM pg_temp.assert_fails_msg(
    'idempotency_key_conflict on mismatched args',
    format(
      'SELECT public.claim_account_merge(%L, %L::uuid, %L::uuid, %L)',
      'idem-fresh-001', v_src, v_tgt, v_key_secondary
    ),
    'idempotency_key_conflict'
  );

  -- Subsequent sync_push as merged source rejects with account_merged
  PERFORM pg_temp.as_user(v_src);
  BEGIN
    PERFORM public.sync_push(v_key_primary, '[]'::jsonb);
    RAISE EXCEPTION 'FAIL [source sync_push]: expected account_merged';
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    PERFORM pg_temp.assert_true('source sync_push returns account_merged', v_err = 'account_merged');
  END;
  PERFORM pg_temp.as_user(NULL);
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Existing target preserves primary identity & visibility tier +
--    full deterministic overlap merge parity across all 5 entity tables
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_src uuid := '22220000-0000-0000-0000-000000000001';
  v_tgt uuid := '22220000-0000-0000-0000-000000000002';
  v_tgt_key text := repeat('T', 43);
  v_src_key text := repeat('S', 43);
  v_res jsonb;
  v_tgt_profile public.profiles;
  v_ci public.check_ins;
  v_sh public.shield_usages;
  v_bu public.badge_unlocks;
  v_p_active public.habit_pause_periods;
  v_p_arch public.habit_pause_periods;
BEGIN
  UPDATE public.profiles
  SET visibility_tier = 'public',
      primary_device_key = v_tgt_key,
      display_handle = 'Target-Bear-1234',
      anonymous_id = 'anon_target00000001',
      public_key_fingerprint = 'TTTT-TTTT-TTTT-TTTT',
      updated_at = '2026-12-01T09:00:00.000Z'
  WHERE user_id = v_tgt;

  UPDATE public.profiles
  SET primary_device_key = v_src_key,
      display_handle = 'Source-Wolf-5678',
      anonymous_id = 'anon_source00000001',
      public_key_fingerprint = 'SSSS-SSSS-SSSS-SSSS',
      updated_at = '2026-12-01T09:00:00.000Z'
  WHERE user_id = v_src;

  INSERT INTO public.device_identities (
    public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
    is_primary, revoked_at, created_at, updated_at
  ) VALUES
    (v_tgt_key, v_tgt, 'anon_target00000001', 'TTTT-TTTT-TTTT-TTTT', 'Target-Bear-1234', true, NULL, '2026-12-01T09:00:00.000Z', '2026-12-01T09:00:00.000Z'),
    (v_src_key, v_src, 'anon_source00000001', 'SSSS-SSSS-SSSS-SSSS', 'Source-Wolf-5678', true, NULL, '2026-12-01T09:00:00.000Z', '2026-12-01T09:00:00.000Z');

  -- Habits: target has active habit-shared + archived habit-arch; source brings habit-src-only
  INSERT INTO public.habits (
    id, user_id, title, description, icon_key, color_key,
    frequency_type, target_days_per_week, rest_days_per_week,
    initial_shields, shields_remaining, created_at, updated_at, archived_at, deleted_at
  ) VALUES
    ('habit-shared', v_tgt, 'Read', NULL, 'book', 'ocean', 'daily', 7, 0, 1, 1, '2026-12-01T08:00:00.000Z', '2026-12-05T12:00:00.000Z', NULL, NULL),
    ('habit-arch', v_tgt, 'Old Habit', NULL, 'walk', 'slate', 'daily', 7, 0, 1, 1, '2026-12-01T08:00:00.000Z', '2026-12-03T12:00:00.000Z', '2026-12-03T12:00:00.000Z', NULL),
    ('habit-src-only', v_src, 'Meditate', NULL, 'meditate', 'violet', 'weekly', 5, 2, 2, 2, '2026-12-01T08:00:00.000Z', '2026-12-04T12:00:00.000Z', NULL, NULL);

  -- Pause periods: open pause on active habit (must normalize closed) + open pause on archived habit (must stay open)
  INSERT INTO public.habit_pause_periods (
    id, user_id, habit_id, start_date, end_date, started_at, ended_at, created_at, deleted_at
  ) VALUES
    ('pause-active-open', v_src, 'habit-shared', '2026-12-04', NULL, '2026-12-04T08:00:00.000Z', NULL, '2026-12-04T08:00:00.000Z', NULL),
    ('pause-arch-open', v_src, 'habit-arch', '2026-12-03', NULL, '2026-12-03T12:00:00.000Z', NULL, '2026-12-03T12:00:00.000Z', NULL);

  -- Check-ins:
  --   2026-12-01: target only (kept)
  --   2026-12-02: source only (union added)
  --   2026-12-03: same-date overlap where source.id ('a-src') < target.id ('z-tgt'), exact tie + source tombstone wins
  INSERT INTO public.check_ins (
    id, user_id, habit_id, local_date, note, created_at, updated_at, deleted_at
  ) VALUES
    ('ci-tgt-1', v_tgt, 'habit-shared', '2026-12-01', 'tgt day 1', '2026-12-01T10:00:00.000Z', '2026-12-01T10:00:00.000Z', NULL),
    ('ci-src-2', v_src, 'habit-shared', '2026-12-02', 'src day 2', '2026-12-02T10:00:00.000Z', '2026-12-02T10:00:00.000Z', NULL),
    ('z-tgt-3', v_tgt, 'habit-shared', '2026-12-03', 'active tie', '2026-12-03T09:00:00.000Z', '2026-12-03T10:00:00.000Z', NULL),
    ('a-src-3', v_src, 'habit-shared', '2026-12-03', 'tomb tie', '2026-12-03T08:00:00.000Z', '2026-12-03T10:00:00.000Z', '2026-12-03T10:00:00.000Z');

  -- Shield usages: overlap on 2026-12-04 with exact tie tombstone winning & id = min ('a-sh' < 'z-sh')
  INSERT INTO public.shield_usages (
    id, user_id, habit_id, covered_date, reason, created_at, deleted_at
  ) VALUES
    ('z-sh', v_tgt, 'habit-shared', '2026-12-04', 'missed_day', '2026-12-04T10:00:00.000Z', NULL),
    ('a-sh', v_src, 'habit-shared', '2026-12-04', 'missed_week', '2026-12-04T09:00:00.000Z', '2026-12-04T10:00:00.000Z');

  -- Badge unlocks:
  --   streak_3: exact tie timestamp, target habit_id NULL vs source 'habit-src-only' -> null last!
  --   streak_7: source earlier unlock wins
  INSERT INTO public.badge_unlocks (user_id, badge_id, habit_id, unlocked_at)
  VALUES
    (v_tgt, 'streak_3', NULL, '2026-12-05T10:00:00.000Z'),
    (v_src, 'streak_3', 'habit-src-only', '2026-12-05T10:00:00.000Z'),
    (v_tgt, 'streak_7', 'habit-shared', '2026-12-06T12:00:00.000Z'),
    (v_src, 'streak_7', 'habit-src-only', '2026-12-06T08:00:00.000Z');

  v_res := public.claim_account_merge('idem-overlap-001', v_src, v_tgt, v_src_key);

  PERFORM pg_temp.assert_eq('overlap claim status', v_res -> 'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq('existing target keeps handle', v_res -> 'primary_handle', '"Target-Bear-1234"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'overlap merged_counts',
    v_res -> 'merged_counts',
    '{"habits":1,"habit_pause_periods":2,"check_ins":2,"shield_usages":1,"badge_unlocks":2}'::jsonb
  );

  SELECT * INTO v_tgt_profile FROM public.profiles WHERE user_id = v_tgt;
  PERFORM pg_temp.assert_true('target kept visibility_tier=public', v_tgt_profile.visibility_tier = 'public');
  PERFORM pg_temp.assert_true('target kept primary_device_key', v_tgt_profile.primary_device_key = v_tgt_key);
  PERFORM pg_temp.assert_true('source device bound as secondary', EXISTS (
    SELECT 1 FROM public.device_identities WHERE public_key_b64 = v_src_key AND user_id = v_tgt AND is_primary = false
  ));

  -- Check-in assertions
  PERFORM pg_temp.assert_true('target has 3 union check-in dates', (
    SELECT count(*) FROM public.check_ins WHERE user_id = v_tgt AND habit_id = 'habit-shared'
  ) = 3);

  SELECT * INTO v_ci FROM public.check_ins WHERE user_id = v_tgt AND habit_id = 'habit-shared' AND local_date = '2026-12-03';
  PERFORM pg_temp.assert_true('check-in overlap chose min lex id', v_ci.id = 'a-src-3');
  PERFORM pg_temp.assert_true('check-in overlap exact tie tombstone won', v_ci.deleted_at = '2026-12-03T10:00:00.000Z');
  PERFORM pg_temp.assert_true('check-in overlap kept earliest created_at', v_ci.created_at = '2026-12-03T08:00:00.000Z');
  PERFORM pg_temp.assert_true('check-in overlap kept tombstone note', v_ci.note = 'tomb tie');

  -- Shield usage assertions
  SELECT * INTO v_sh FROM public.shield_usages WHERE user_id = v_tgt AND habit_id = 'habit-shared' AND covered_date = '2026-12-04';
  PERFORM pg_temp.assert_true('shield overlap chose min lex id', v_sh.id = 'a-sh');
  PERFORM pg_temp.assert_true('shield overlap exact tie tombstone won', v_sh.deleted_at = '2026-12-04T10:00:00.000Z');
  PERFORM pg_temp.assert_true('shield overlap winner reason', v_sh.reason = 'missed_week');

  -- Badge unlock assertions
  SELECT * INTO v_bu FROM public.badge_unlocks WHERE user_id = v_tgt AND badge_id = 'streak_3';
  PERFORM pg_temp.assert_true('badge exact tie null habit_id last', v_bu.habit_id = 'habit-src-only');

  SELECT * INTO v_bu FROM public.badge_unlocks WHERE user_id = v_tgt AND badge_id = 'streak_7';
  PERFORM pg_temp.assert_true('badge earliest unlock wins', v_bu.unlocked_at = '2026-12-06T08:00:00.000Z' AND v_bu.habit_id = 'habit-src-only');

  -- Pause normalization assertions
  SELECT * INTO v_p_active FROM public.habit_pause_periods WHERE id = 'pause-active-open';
  PERFORM pg_temp.assert_true(
    'active habit stale open pause normalized closed',
    v_p_active.end_date = '2026-12-04' AND v_p_active.ended_at = '2026-12-05T12:00:00.000Z'
  );

  SELECT * INTO v_p_arch FROM public.habit_pause_periods WHERE id = 'pause-arch-open';
  PERFORM pg_temp.assert_true(
    'archived habit open pause preserved',
    v_p_arch.end_date IS NULL AND v_p_arch.ended_at IS NULL
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Local-only claim (p_source_user_id IS NULL) + replay idempotency
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_tgt uuid := '33330000-0000-0000-0000-000000000001';
  v_local_key text := repeat('M', 43);
  v_res jsonb;
  v_replay jsonb;
BEGIN
  -- Missing metadata for brand-new unbound local key rejects invalid_payload
  PERFORM pg_temp.assert_fails_msg(
    'local-only claim without metadata for unbound key rejected',
    format(
      'SELECT public.claim_account_merge(%L, NULL, %L::uuid, %L)',
      'idem-local-missing-meta', v_tgt, v_local_key
    ),
    'invalid_payload'
  );

  v_res := public.claim_account_merge(
    'idem-local-001',
    NULL,
    v_tgt,
    v_local_key,
    'anon_local00000001',
    'MMMM-MMMM-MMMM-MMMM',
    'Local-Hawk-7777'
  );

  PERFORM pg_temp.assert_eq('local claim status', v_res -> 'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq('local claim adopts handle', v_res -> 'primary_handle', '"Local-Hawk-7777"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'local claim merged_counts all zero',
    v_res -> 'merged_counts',
    '{"habits":0,"habit_pause_periods":0,"check_ins":0,"shield_usages":0,"badge_unlocks":0}'::jsonb
  );
  PERFORM pg_temp.assert_true('local device inserted as primary', EXISTS (
    SELECT 1 FROM public.device_identities WHERE public_key_b64 = v_local_key AND user_id = v_tgt AND is_primary = true
  ));

  v_replay := public.claim_account_merge(
    'idem-local-001',
    NULL,
    v_tgt,
    v_local_key
  );
  PERFORM pg_temp.assert_eq('local replay already_claimed', v_replay -> 'status', '"already_claimed"'::jsonb);
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. Third-user active device binding raises device_key_already_bound
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_third uuid := '44440000-0000-0000-0000-000000000001';
  v_tgt uuid := '33330000-0000-0000-0000-000000000001';
  v_third_key text := repeat('Z', 43);
BEGIN
  INSERT INTO public.device_identities (
    public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
    is_primary, revoked_at, created_at, updated_at
  ) VALUES (
    v_third_key, v_third, 'anon_third00000001', 'ZZZZ-ZZZZ-ZZZZ-ZZZZ', 'Third-Elk-3333',
    true, NULL, '2026-12-01T10:00:00.000Z', '2026-12-01T10:00:00.000Z'
  );

  PERFORM pg_temp.assert_fails_msg(
    'local-only claim with third-user active key rejected',
    format(
      'SELECT public.claim_account_merge(%L, NULL, %L::uuid, %L)',
      'idem-third-local', v_tgt, v_third_key
    ),
    'device_key_already_bound'
  );

  PERFORM pg_temp.assert_true(
    'no claim_merges row persisted on third-user rejection',
    NOT EXISTS (SELECT 1 FROM public.claim_merges WHERE idempotency_key = 'idem-third-local')
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. Mid-transaction failure rollback test + clean subsequent retry
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_src uuid := '55550000-0000-0000-0000-000000000001';
  v_tgt uuid := '55550000-0000-0000-0000-000000000002';
  v_key text := repeat('R', 43);
  v_caught boolean := false;
  v_res jsonb;
BEGIN
  UPDATE public.profiles
  SET primary_device_key = v_key,
      display_handle = 'Rollback-Fox-0001',
      anonymous_id = 'anon_rollback00001',
      public_key_fingerprint = 'RRRR-RRRR-RRRR-RRRR',
      updated_at = '2026-12-01T10:00:00.000Z'
  WHERE user_id = v_src;

  INSERT INTO public.device_identities (
    public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
    is_primary, revoked_at, created_at, updated_at
  ) VALUES (
    v_key, v_src, 'anon_rollback00001', 'RRRR-RRRR-RRRR-RRRR', 'Rollback-Fox-0001',
    true, NULL, '2026-12-01T10:00:00.000Z', '2026-12-01T10:00:00.000Z'
  );

  INSERT INTO public.habits (
    id, user_id, title, description, icon_key, color_key,
    frequency_type, target_days_per_week, rest_days_per_week,
    initial_shields, shields_remaining, created_at, updated_at, archived_at, deleted_at
  ) VALUES (
    'habit-rollback-1', v_src, 'Stretch', NULL, 'meditate', 'forest',
    'daily', 7, 0, 1, 1, '2026-12-01T08:00:00.000Z', '2026-12-01T08:00:00.000Z', NULL, NULL
  );

  -- Create a subtransaction that calls claim_account_merge and then raises
  BEGIN
    PERFORM public.claim_account_merge('idem-rollback-001', v_src, v_tgt, v_key);
    RAISE EXCEPTION 'simulated_mid_tx_failure';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'simulated_mid_tx_failure' THEN
      v_caught := true;
    ELSE
      RAISE;
    END IF;
  END;

  PERFORM pg_temp.assert_true('simulated failure caught', v_caught);
  PERFORM pg_temp.assert_true('rollback kept source habit intact', EXISTS (
    SELECT 1 FROM public.habits WHERE id = 'habit-rollback-1' AND user_id = v_src
  ));
  PERFORM pg_temp.assert_true('rollback kept source device intact', EXISTS (
    SELECT 1 FROM public.device_identities WHERE public_key_b64 = v_key AND user_id = v_src AND is_primary = true
  ));
  PERFORM pg_temp.assert_true('rollback kept source unmerged', EXISTS (
    SELECT 1 FROM public.profiles WHERE user_id = v_src AND merged_into_user_id IS NULL
  ));
  PERFORM pg_temp.assert_true('rollback left target untouched', EXISTS (
    SELECT 1 FROM public.profiles WHERE user_id = v_tgt AND primary_device_key IS NULL
  ));
  PERFORM pg_temp.assert_true('rollback removed claim_merges row', NOT EXISTS (
    SELECT 1 FROM public.claim_merges WHERE idempotency_key = 'idem-rollback-001'
  ));

  -- Subsequent retry with the exact same idempotency key succeeds cleanly
  v_res := public.claim_account_merge('idem-rollback-001', v_src, v_tgt, v_key);
  PERFORM pg_temp.assert_eq('retry after rollback claimed', v_res -> 'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'retry after rollback merged_counts',
    v_res -> 'merged_counts',
    '{"habits":1,"habit_pause_periods":0,"check_ins":0,"shield_usages":0,"badge_unlocks":0}'::jsonb
  );
END;
$$;

ROLLBACK;
