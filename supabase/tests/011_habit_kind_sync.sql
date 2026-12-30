-- Spec 006 (R2) SQL verification suite for `habits.habit_kind` through
-- `sync_push` / `sync_pull` / `claim_account_merge`.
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
-- 1. Seed auth users, profiles, and device identities
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('a1a10000-0000-0000-0000-000000000001', 'authenticated', 'authenticated', 'kind-alice@example.invalid', false, now(), now()),
  ('b2b20000-0000-0000-0000-000000000002', 'authenticated', 'authenticated', 'kind-bob@example.invalid', false, now(), now()),
  ('c3c30000-0000-0000-0000-000000000003', 'authenticated', 'authenticated', 'kind-source@example.invalid', false, now(), now()),
  ('d4d40000-0000-0000-0000-000000000004', 'authenticated', 'authenticated', 'kind-target@example.invalid', false, now(), now());

UPDATE public.profiles
SET display_handle = 'Kind-Alice-1111',
    anonymous_id = 'anon_kindalice0001',
    public_key_fingerprint = '1111-1111-1111-1111',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'a1a10000-0000-0000-0000-000000000001';

UPDATE public.profiles
SET display_handle = 'Kind-Bob-2222',
    anonymous_id = 'anon_kindbob000002',
    public_key_fingerprint = '2222-2222-2222-2222',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'b2b20000-0000-0000-0000-000000000002';

UPDATE public.profiles
SET primary_device_key = repeat('S', 43),
    display_handle = 'Kind-Source-3333',
    anonymous_id = 'anon_kindsource003',
    public_key_fingerprint = '3333-3333-3333-3333',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'c3c30000-0000-0000-0000-000000000003';

UPDATE public.profiles
SET primary_device_key = repeat('T', 43),
    display_handle = 'Kind-Target-4444',
    anonymous_id = 'anon_kindtarget004',
    public_key_fingerprint = '4444-4444-4444-4444',
    updated_at = '2026-12-01T10:00:00.000Z'
WHERE user_id = 'd4d40000-0000-0000-0000-000000000004';

INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint, display_handle,
  is_primary, revoked_at, created_at, updated_at
) VALUES
  (repeat('K', 43), 'a1a10000-0000-0000-0000-000000000001', 'anon_kindalice0001', '1111-1111-1111-1111', 'Kind-Alice-1111', true, NULL, now(), now()),
  (repeat('B', 43), 'b2b20000-0000-0000-0000-000000000002', 'anon_kindbob000002', '2222-2222-2222-2222', 'Kind-Bob-2222', true, NULL, now(), now()),
  (repeat('S', 43), 'c3c30000-0000-0000-0000-000000000003', 'anon_kindsource003', '3333-3333-3333-3333', 'Kind-Source-3333', true, NULL, now(), now()),
  (repeat('T', 43), 'd4d40000-0000-0000-0000-000000000004', 'anon_kindtarget004', '4444-4444-4444-4444', 'Kind-Target-4444', true, NULL, now(), now());

-- A row created outside sync (legacy/backfill path) omits habit_kind and gets
-- the column default 'standard'.
INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES (
  'habit-legacy', 'a1a10000-0000-0000-0000-000000000001', 'Legacy Habit',
  'walk', 'slate', 'daily', 7, 0,
  TIMESTAMPTZ '2026-12-01T08:00:00Z', TIMESTAMPTZ '2026-12-01T08:00:00Z'
);

SELECT pg_temp.assert_true(
  'existing rows created without habit_kind default to standard',
  (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'habit-legacy')
);

-- ---------------------------------------------------------------------------
-- 2. Alice: sync_push habit_kind insert/update/validation + sync_pull parity
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('a1a10000-0000-0000-0000-000000000001');

DO $$
DECLARE
  v_key CONSTANT text := repeat('K', 43);
  v_r jsonb;
  v_pull jsonb;
  v_expected jsonb;
BEGIN
  -- 2.1 Insert reflection habit: stored + canonical response carries habit_kind.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-1-reflect-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect',
        'title', 'Daily Reflection',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'reflection',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-01T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-01T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('reflection insert status', v_r->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('reflection insert canonical habit_kind', v_r->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_true(
    'reflection insert stored habit_kind',
    (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'habit-reflect')
  );

  -- 2.2 Insert omitting habit_kind defaults to standard; canonical includes it.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-2-omitted-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-standard',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-standard',
        'title', 'Morning Run',
        'description', NULL,
        'icon_key', 'run',
        'color_key', 'ember',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-01T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-01T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('omitted habit_kind insert status', v_r->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('omitted habit_kind canonical defaults standard', v_r->'results'->0->'canonical'->'habit_kind', '"standard"'::jsonb);
  PERFORM pg_temp.assert_true(
    'omitted habit_kind stored standard',
    (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'habit-standard')
  );

  -- 2.3 Insert with explicit JSON null habit_kind defaults to standard.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-3-null-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-null-kind',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-null-kind',
        'title', 'Null Kind Habit',
        'description', NULL,
        'icon_key', 'book',
        'color_key', 'ocean',
        'habit_kind', NULL,
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-01T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-01T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('null habit_kind canonical defaults standard', v_r->'results'->0->'canonical'->'habit_kind', '"standard"'::jsonb);
  PERFORM pg_temp.assert_true(
    'null habit_kind stored standard',
    (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'habit-null-kind')
  );

  -- 2.4 Update omitting habit_kind preserves reflection (older client).
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-4-omit-update',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect',
        'title', 'Daily Reflection Edited',
        'description', 'Older client update',
        'icon_key', 'journal',
        'color_key', 'violet',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-02T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-02T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('update omitting kind status', v_r->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('update omitting kind canonical preserves reflection', v_r->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('update omitting kind canonical title', v_r->'results'->0->'canonical'->'title', '"Daily Reflection Edited"'::jsonb);
  PERFORM pg_temp.assert_true(
    'update omitting kind stored reflection',
    (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'habit-reflect')
  );

  -- 2.5 Update explicitly sending standard preserves reflection.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-5-standard-update',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect',
        'title', 'Daily Reflection Edited Again',
        'description', 'Explicit standard update',
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'standard',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-03T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-03T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('update sending standard canonical preserves reflection', v_r->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('update sending standard canonical title', v_r->'results'->0->'canonical'->'title', '"Daily Reflection Edited Again"'::jsonb);
  PERFORM pg_temp.assert_true(
    'update sending standard stored reflection',
    (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'habit-reflect')
  );

  -- 2.6 Update with an invalid habit_kind on an existing row is ignored.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-6-invalid-update',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect',
        'title', 'Daily Reflection Invalid Kind Update',
        'description', 'Invalid kind ignored on update',
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'mindfulness',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-04T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-04T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('invalid kind on update status', v_r->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('invalid kind on update canonical preserves reflection', v_r->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('invalid kind on update canonical title', v_r->'results'->0->'canonical'->'title', '"Daily Reflection Invalid Kind Update"'::jsonb);
  PERFORM pg_temp.assert_true(
    'invalid kind on update stored reflection',
    (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'habit-reflect')
  );

  -- 2.7 Standard habit cannot be promoted to reflection by an update.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-7-standard-to-reflection-update',
      'entity_type', 'habit',
      'entity_id', 'habit-standard',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-standard',
        'title', 'Morning Run Updated',
        'description', NULL,
        'icon_key', 'run',
        'color_key', 'ember',
        'habit_kind', 'reflection',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-05T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-05T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('standard cannot become reflection canonical', v_r->'results'->0->'canonical'->'habit_kind', '"standard"'::jsonb);
  PERFORM pg_temp.assert_true(
    'standard cannot become reflection stored',
    (SELECT habit_kind = 'standard' FROM public.habits WHERE id = 'habit-standard')
  );

  -- 2.8 Invalid habit_kind on INSERT is rejected with invalid_payload; row
  --     is not created (savepoint rollback).
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-8-invalid-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-invalid-kind',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-invalid-kind',
        'title', 'Invalid Kind',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'mindfulness',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-01T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-01T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('invalid kind on insert rejected', v_r->'results'->0->'status', '"rejected"'::jsonb);
  PERFORM pg_temp.assert_eq('invalid kind on insert error code', v_r->'results'->0->'error_code', '"invalid_payload"'::jsonb);
  PERFORM pg_temp.assert_true(
    'invalid kind insert row not created',
    NOT EXISTS (SELECT 1 FROM public.habits WHERE id = 'habit-invalid-kind')
  );

  -- 2.9 Non-string habit_kind on insert is rejected with invalid_payload.
  v_r := public.sync_push(v_key, jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-9-nonstring-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-nonstring-kind',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-nonstring-kind',
        'title', 'Nonstring Kind',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 7,
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-01T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-01T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('non-string kind on insert rejected', v_r->'results'->0->'error_code', '"invalid_payload"'::jsonb);
  PERFORM pg_temp.assert_true(
    'non-string kind insert row not created',
    NOT EXISTS (SELECT 1 FROM public.habits WHERE id = 'habit-nonstring-kind')
  );

  -- 2.10 Vector parity: tie keeps existing reflection -> archive -> tombstone
  --      all preserve habit_kind while applying LWW fields.
  v_r := public.sync_push(v_key, jsonb_build_array(
    -- reflection insert for archive/tombstone branches
    jsonb_build_object(
      'event_id', 'hk-10a-reflect-vector-insert',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect-branches',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect-branches',
        'title', 'Reflect Branches',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'reflection',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-02T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-02T08:00:00.000Z'
    ),
    -- tie (same updated_at): existing row wins including reflection kind
    jsonb_build_object(
      'event_id', 'hk-10b-tie',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect-branches',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect-branches',
        'title', 'Tie Loser',
        'description', 'tie',
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'standard',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-02T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-02T08:00:00.000Z'
    ),
    -- archive with a retro client payload sending standard
    jsonb_build_object(
      'event_id', 'hk-10c-archive',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect-branches',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect-branches',
        'title', 'Reflect Branches',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'standard',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-03T08:00:00.000Z',
        'archived_at', '2026-12-03T08:00:00.000Z',
        'deleted_at', NULL
      ),
      'created_at', '2026-12-03T08:00:00.000Z'
    ),
    -- tombstone with a retro client payload omitting habit_kind
    jsonb_build_object(
      'event_id', 'hk-10d-delete',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect-branches',
      'operation', 'delete',
      'payload', jsonb_build_object(
        'id', 'habit-reflect-branches',
        'title', 'Reflect Branches',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-04T08:00:00.000Z',
        'archived_at', '2026-12-03T08:00:00.000Z',
        'deleted_at', NULL
      ),
      'created_at', '2026-12-04T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('tie keeps existing title', v_r->'results'->1->'canonical'->'title', '"Reflect Branches"'::jsonb);
  PERFORM pg_temp.assert_eq('tie keeps existing reflection kind', v_r->'results'->1->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('archive canonical archived_at', v_r->'results'->2->'canonical'->'archived_at', '"2026-12-03T08:00:00.000Z"'::jsonb);
  PERFORM pg_temp.assert_eq('archive canonical keeps reflection kind', v_r->'results'->2->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('delete canonical deleted_at', v_r->'results'->3->'canonical'->'deleted_at', '"2026-12-04T08:00:00.000Z"'::jsonb);
  PERFORM pg_temp.assert_eq('delete canonical keeps reflection kind', v_r->'results'->3->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_true(
    'archive/tombstone stored habit_kind remains reflection',
    (SELECT habit_kind = 'reflection' FROM public.habits WHERE id = 'habit-reflect-branches')
  );

  -- 2.11 sync_pull carries habit_kind for both reflection and defaulted
  --      standard habits (including the legacy row).
  v_pull := public.sync_pull(v_key, 0, 500);
  PERFORM pg_temp.assert_true(
    'sync_pull carries habit_kind for pulled habits',
    EXISTS (
      SELECT 1
      FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-reflect'
        AND row->'payload'->>'habit_kind' = 'reflection'
    )
    AND EXISTS (
      SELECT 1
      FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-standard'
        AND row->'payload'->>'habit_kind' = 'standard'
    )
    AND EXISTS (
      SELECT 1
      FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-legacy'
        AND row->'payload'->>'habit_kind' = 'standard'
    )
    AND EXISTS (
      SELECT 1
      FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-reflect-branches'
        AND row->'payload'->>'habit_kind' = 'reflection'
    )
  );
END $$;

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 3. anon and other-user isolation unchanged
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);
SELECT pg_temp.assert_fails_msg(
  'anon denied sync_push',
  $$SELECT public.sync_push(repeat('K', 43), '[]'::jsonb)$$,
  NULL,
  '42501'
);
SELECT pg_temp.assert_fails_msg(
  'anon denied direct habits read',
  'SELECT 1 FROM public.habits',
  NULL,
  '42501'
);
RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('b2b20000-0000-0000-0000-000000000002');
DO $$
DECLARE
  v_pull jsonb;
  v_r jsonb;
BEGIN
  v_pull := public.sync_pull(repeat('B', 43), 0, 500);
  PERFORM pg_temp.assert_eq(
    'bob pull never includes alice habit rows',
    to_jsonb(jsonb_array_length(v_pull->'rows')),
    '0'::jsonb
  );

  v_r := public.sync_push(repeat('B', 43), jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-bob-steal',
      'entity_type', 'habit',
      'entity_id', 'habit-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-reflect',
        'title', 'Stolen Reflection',
        'description', NULL,
        'icon_key', 'journal',
        'color_key', 'violet',
        'habit_kind', 'standard',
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
    )
  ));
  PERFORM pg_temp.assert_eq(
    'bob habit update on alice row rejected ownership_violation',
    v_r->'results'->0->'error_code',
    '"ownership_violation"'::jsonb
  );
END $$;
RESET ROLE;

SELECT pg_temp.assert_true(
  'alice reflection habit unchanged after bob attempts',
  (SELECT habit_kind = 'reflection' AND title = 'Daily Reflection Invalid Kind Update'
   FROM public.habits WHERE id = 'habit-reflect')
);

-- ---------------------------------------------------------------------------
-- 4. claim_account_merge preserves habit_kind
--    - source-only reflection habit moves to target retaining reflection
--    - existing target reflection habit keeps its kind
--    - source-only standard habit moves standard; target standard stays
-- ---------------------------------------------------------------------------
INSERT INTO public.habits (
  id, user_id, title, icon_key, color_key, habit_kind, frequency_type,
  target_days_per_week, rest_days_per_week, created_at, updated_at
) VALUES
  ('habit-claim-src-reflect', 'c3c30000-0000-0000-0000-000000000003', 'Source Reflection', 'journal', 'violet', 'reflection', 'daily', 7, 0, '2026-12-01T08:00:00.000Z', '2026-12-02T08:00:00.000Z'),
  ('habit-claim-src-standard', 'c3c30000-0000-0000-0000-000000000003', 'Source Standard', 'run', 'ember', 'standard', 'daily', 7, 0, '2026-12-01T08:00:00.000Z', '2026-12-02T08:00:00.000Z'),
  ('habit-claim-tgt-reflect', 'd4d40000-0000-0000-0000-000000000004', 'Target Reflection', 'meditate', 'violet', 'reflection', 'daily', 7, 0, '2026-12-01T08:00:00.000Z', '2026-12-02T08:00:00.000Z'),
  ('habit-claim-tgt-standard', 'd4d40000-0000-0000-0000-000000000004', 'Target Standard', 'book', 'ocean', 'standard', 'daily', 7, 0, '2026-12-01T08:00:00.000Z', '2026-12-02T08:00:00.000Z');

DO $$
DECLARE
  v_src CONSTANT uuid := 'c3c30000-0000-0000-0000-000000000003';
  v_tgt CONSTANT uuid := 'd4d40000-0000-0000-0000-000000000004';
  v_res jsonb;
BEGIN
  v_res := public.claim_account_merge(
    'idem-habit-kind-001',
    v_src,
    v_tgt,
    repeat('S', 43)
  );

  PERFORM pg_temp.assert_eq('claim status', v_res->'status', '"claimed"'::jsonb);
  PERFORM pg_temp.assert_eq(
    'claim merged_counts habits=2',
    v_res->'merged_counts'->'habits',
    '2'::jsonb
  );

  PERFORM pg_temp.assert_true(
    'source-only reflection habit copied to target with reflection kind',
    (SELECT user_id = v_tgt AND habit_kind = 'reflection'
     FROM public.habits WHERE id = 'habit-claim-src-reflect')
  );
  PERFORM pg_temp.assert_true(
    'source-only standard habit copied to target with standard kind',
    (SELECT user_id = v_tgt AND habit_kind = 'standard'
     FROM public.habits WHERE id = 'habit-claim-src-standard')
  );
  PERFORM pg_temp.assert_true(
    'existing target reflection habit kept its reflection kind',
    (SELECT user_id = v_tgt AND habit_kind = 'reflection'
     FROM public.habits WHERE id = 'habit-claim-tgt-reflect')
  );
  PERFORM pg_temp.assert_true(
    'existing target standard habit kept its standard kind',
    (SELECT user_id = v_tgt AND habit_kind = 'standard'
     FROM public.habits WHERE id = 'habit-claim-tgt-standard')
  );
  PERFORM pg_temp.assert_true(
    'source account has no habits after claim',
    NOT EXISTS (SELECT 1 FROM public.habits WHERE user_id = v_src)
  );
END $$;

-- Claimed source device is now bound to target; a newer update omitting
-- habit_kind from target cannot reset the target's reflection habit.
SET LOCAL ROLE authenticated;
SELECT pg_temp.as_user('d4d40000-0000-0000-0000-000000000004');
DO $$
DECLARE
  v_r jsonb;
  v_pull jsonb;
BEGIN
  v_r := public.sync_push(repeat('S', 43), jsonb_build_array(
    jsonb_build_object(
      'event_id', 'hk-claim-target-update',
      'entity_type', 'habit',
      'entity_id', 'habit-claim-tgt-reflect',
      'operation', 'upsert',
      'payload', jsonb_build_object(
        'id', 'habit-claim-tgt-reflect',
        'title', 'Target Reflection Updated',
        'description', NULL,
        'icon_key', 'meditate',
        'color_key', 'violet',
        'frequency_type', 'daily',
        'target_days_per_week', 7,
        'rest_days_per_week', 0,
        'initial_shields', 1,
        'shields_remaining', 1,
        'created_at', '2026-12-01T08:00:00.000Z',
        'updated_at', '2026-12-10T08:00:00.000Z',
        'archived_at', NULL,
        'deleted_at', NULL
      ),
      'created_at', '2026-12-10T08:00:00.000Z'
    )
  ));
  PERFORM pg_temp.assert_eq('claimed device update status', v_r->'results'->0->'status', '"applied"'::jsonb);
  PERFORM pg_temp.assert_eq('claimed device update keeps target reflection kind', v_r->'results'->0->'canonical'->'habit_kind', '"reflection"'::jsonb);
  PERFORM pg_temp.assert_eq('claimed device update applies title', v_r->'results'->0->'canonical'->'title', '"Target Reflection Updated"'::jsonb);

  v_pull := public.sync_pull(repeat('S', 43), 0, 500);
  PERFORM pg_temp.assert_true(
    'target sync_pull carries copied and preserved habit_kind',
    EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-claim-src-reflect'
        AND row->'payload'->>'habit_kind' = 'reflection'
    )
    AND EXISTS (
      SELECT 1 FROM jsonb_array_elements(v_pull->'rows') AS row
      WHERE row->>'entity_type' = 'habit'
        AND row->'payload'->>'id' = 'habit-claim-tgt-reflect'
        AND row->'payload'->>'habit_kind' = 'reflection'
    )
  );
END $$;
RESET ROLE;

ROLLBACK;

\echo 'PASS: 011_habit_kind_sync.sql'
