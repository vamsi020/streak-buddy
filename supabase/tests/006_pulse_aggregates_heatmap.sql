-- S8 SQL verification suite for Social Pulse aggregates, residual country
-- rollup (differencing protection), rounding, alias resolution, and
-- `public_pulse_heatmap` view security.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

-- Isolate this suite from any pre-existing local demo/seed data. Both the
-- cleanup and all synthetic inserts below live inside this transaction and
-- are rolled back at the end, leaving local seed data untouched.
DELETE FROM public.pulse_classifications;
DELETE FROM public.pulse_writings;
DELETE FROM public.pulse_aggregates;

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

-- Helper to seed a synthetic auth user, writing, and classification cleanly.
CREATE OR REPLACE FUNCTION pg_temp.seed_writing(
  p_user_id uuid,
  p_writing_id uuid,
  p_topic_ids text[],
  p_region_code text,
  p_created_at timestamptz,
  p_revision integer DEFAULT 1,
  p_class_revision integer DEFAULT 1,
  p_deleted_at timestamptz DEFAULT NULL,
  p_deleted_flag boolean DEFAULT false
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
  VALUES (
    p_user_id,
    'authenticated',
    'authenticated',
    p_user_id::text || '@pulse-s8.invalid',
    false,
    p_created_at,
    p_created_at
  )
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.pulse_writings (
    id, author_id, question_id, body_ciphertext, body_nonce, cipher_version,
    week_key, revision, created_at, updated_at, deleted_at
  ) VALUES (
    p_writing_id,
    p_user_id,
    NULL,
    'Y2lwaGVydGV4dA',
    'bm9uY2U',
    1,
    DATE '2026-12-28',
    p_revision,
    p_created_at,
    p_created_at,
    p_deleted_at
  );

  INSERT INTO public.pulse_classifications (
    writing_id, revision, topic_ids, region_code, classified_at, deleted_flag
  ) VALUES (
    p_writing_id,
    p_class_revision,
    p_topic_ids,
    p_region_code,
    p_created_at,
    p_deleted_flag
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- Fixed clock for deterministic period windows:
--   2026-12-30T12:00:00Z -> ISO week '2026-W53'
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_now timestamptz := TIMESTAMPTZ '2026-12-30T12:00:00Z';
  i integer;
BEGIN
  -- 1. k = 19 distinct contributors in US-CA for 'technology' (omitted from view)
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      ('10000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('11000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['technology']::text[],
      'US-CA',
      v_now - interval '1 day'
    );
  END LOOP;

  -- 2. Single prolific contributor with 25 writings in US-NY for 'economy'
  --    Counts as 1 distinct contributor -> MUST be omitted!
  FOR i IN 1..25 LOOP
    PERFORM pg_temp.seed_writing(
      '20000000-0000-4000-8000-000000000001'::uuid,
      ('21000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['economy']::text[],
      'US-NY',
      v_now - interval '2 days'
    );
  END LOOP;

  -- 3. Rounding & residual country rollup for 'climate':
  --    IN-MH: 20 distinct contributors (emitted at region level, rounded 20)
  --    IN-KA: 12 distinct contributors (suppressed at region level -> rolls up to IN)
  --    IN-DL: 10 distinct contributors (suppressed at region level -> rolls up to IN)
  --    Expected residual country IN row: raw 22 (rounded 20), NOT 42!
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      ('30000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('31000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['climate']::text[],
      'IN-MH',
      v_now - interval '1 day'
    );
  END LOOP;

  FOR i IN 1..12 LOOP
    PERFORM pg_temp.seed_writing(
      ('32000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('33000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['climate']::text[],
      'IN-KA',
      v_now - interval '1 day'
    );
  END LOOP;

  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      ('34000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('35000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['climate']::text[],
      'IN-DL',
      v_now - interval '1 day'
    );
  END LOOP;

  -- 4. Rounding check: GB-LND with 23 distinct contributors for 'community'
  --    Expected: emitted, rounded to 25 (23 -> 25).
  FOR i IN 1..23 LOOP
    PERFORM pg_temp.seed_writing(
      ('40000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('41000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['community']::text[],
      'GB-LND',
      v_now - interval '1 day'
    );
  END LOOP;

  -- 5. Retired topic alias chain:
  --    old-habits-v1 -> old-habits-v2 -> habits-growth (canonical root)
  INSERT INTO public.pulse_topics (id, label, active, alias_of, version)
  VALUES
    ('old-habits-v2', 'Old Habits V2', false, 'habits-growth', 2),
    ('old-habits-v1', 'Old Habits V1', false, 'old-habits-v2', 2);

  -- 20 distinct contributors tagged with retired aliases (10 v1, 10 v2) in CA-ON
  -- Plus 1 contributor tagged with both alias and canonical root in the same writing.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      ('50000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('51000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['old-habits-v1']::text[],
      'CA-ON',
      v_now - interval '1 day'
    );
  END LOOP;

  FOR i IN 11..20 LOOP
    PERFORM pg_temp.seed_writing(
      ('50000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('51000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['old-habits-v2', 'habits-growth']::text[],
      'CA-ON',
      v_now - interval '1 day'
    );
  END LOOP;

  -- 6. Soft-deleted writing and stale revision classification tests on AU-NSW 'health':
  --    19 active valid + 1 soft-deleted + 1 stale revision (w.rev=2, c.rev=1)
  --    Total valid distinct contributors = 19 -> MUST be omitted!
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      ('60000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ('61000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
      ARRAY['health']::text[],
      'AU-NSW',
      v_now - interval '1 day'
    );
  END LOOP;

  -- Soft-deleted 20th contributor
  PERFORM pg_temp.seed_writing(
    '60000000-0000-4000-8000-000000000020'::uuid,
    '61000000-0000-4000-8000-000000000020'::uuid,
    ARRAY['health']::text[],
    'AU-NSW',
    v_now - interval '1 day',
    1,
    1,
    v_now,
    false
  );

  -- Stale classification revision 21st contributor (writing rev=2, class rev=1)
  PERFORM pg_temp.seed_writing(
    '60000000-0000-4000-8000-000000000021'::uuid,
    '61000000-0000-4000-8000-000000000021'::uuid,
    ARRAY['health']::text[],
    'AU-NSW',
    v_now - interval '1 day',
    2,
    1,
    NULL,
    false
  );

  -- Trigger refresh at fixed v_now
  PERFORM public.refresh_pulse_aggregates(v_now);
END;
$$;

-- ---------------------------------------------------------------------------
-- Assertions on pulse_resolve_canonical_topic
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'alias chain resolves to canonical root',
  public.pulse_resolve_canonical_topic('old-habits-v1') = 'habits-growth'
    AND public.pulse_resolve_canonical_topic('old-habits-v2') = 'habits-growth'
    AND public.pulse_resolve_canonical_topic('habits-growth') = 'habits-growth'
    AND public.pulse_resolve_canonical_topic(NULL) IS NULL
);

-- ---------------------------------------------------------------------------
-- Assertions on pulse_aggregates & public_pulse_heatmap
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'k = 19 (technology, US-CA) omitted from public_pulse_heatmap',
  NOT EXISTS (
    SELECT 1 FROM public.public_pulse_heatmap
    WHERE topic_id = 'technology' AND region_code = 'US-CA'
  )
);

SELECT pg_temp.assert_true(
  'single prolific contributor with 25 writings counts as 1 (omitted from heatmap)',
  (
    SELECT contributor_count = 1 AND writing_count = 25
    FROM public.pulse_aggregates
    WHERE topic_id = 'economy' AND region_code = 'US' AND period_key = '7d'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap
      WHERE topic_id = 'economy'
    )
);

SELECT pg_temp.assert_true(
  'k = 20 (climate, IN-MH) emitted at region level rounded to 20',
  (
    SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
      AND region_level = 'region'
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'climate' AND region_code = 'IN-MH' AND period_key = '7d'
  )
);

SELECT pg_temp.assert_true(
  'suppressed sub-regions IN-KA and IN-DL are not emitted at region level',
  NOT EXISTS (
    SELECT 1 FROM public.public_pulse_heatmap
    WHERE topic_id = 'climate' AND region_code IN ('IN-KA', 'IN-DL')
  )
);

SELECT pg_temp.assert_true(
  'residual country IN row counts ONLY suppressed sub-regions (22, rounded 20), NOT 42',
  (
    SELECT contributor_count = 22 AND writing_count = 22
    FROM public.pulse_aggregates
    WHERE topic_id = 'climate' AND region_code = 'IN' AND period_key = '7d'
  )
    AND (
      SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
        AND region_level = 'country'
      FROM public.public_pulse_heatmap
      WHERE topic_id = 'climate' AND region_code = 'IN' AND period_key = '7d'
    )
);

SELECT pg_temp.assert_true(
  'rounding 23 -> 25 (community, GB-LND)',
  (
    SELECT contributor_count_rounded = 25 AND writing_count_rounded = 25
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'community' AND region_code = 'GB-LND' AND period_key = '7d'
  )
);

SELECT pg_temp.assert_true(
  'retired topic aliases roll up to canonical root without double-counting writings',
  (
    SELECT contributor_count = 20 AND writing_count = 20
    FROM public.pulse_aggregates
    WHERE topic_id = 'habits-growth' AND region_code = 'CA-ON' AND period_key = '7d'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.pulse_aggregates
      WHERE topic_id IN ('old-habits-v1', 'old-habits-v2')
    )
);

SELECT pg_temp.assert_true(
  'all period keys emitted (7d, 30d, all, ISO week 2026-W53)',
  (
    SELECT count(*) = 4
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'climate'
      AND region_code = 'IN-MH'
      AND period_key IN ('7d', '30d', 'all', '2026-W53')
  )
);

SELECT pg_temp.assert_true(
  'soft-deleted writing and stale revision classification excluded (health, AU-NSW)',
  (
    SELECT contributor_count = 19
    FROM public.pulse_aggregates
    WHERE topic_id = 'health' AND region_code = 'AU' AND period_key = '7d'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap
      WHERE topic_id = 'health'
    )
);

-- Delete an active writing from IN-MH (20 -> 19) and refresh:
-- IN-MH should disappear from region level and its 19 remaining contributors
-- should now roll up into country IN (19 + 12 + 10 = 41 -> rounded 40).
UPDATE public.pulse_writings
SET deleted_at = TIMESTAMPTZ '2026-12-30T12:00:00Z'
WHERE id = '31000000-0000-4000-8000-000000000001'::uuid;

SELECT public.refresh_pulse_aggregates(TIMESTAMPTZ '2026-12-30T12:00:00Z');

SELECT pg_temp.assert_true(
  'after soft-delete drops IN-MH to 19, IN-MH is omitted and rolls up into country IN (41 -> 40)',
  NOT EXISTS (
    SELECT 1 FROM public.public_pulse_heatmap
    WHERE topic_id = 'climate' AND region_code = 'IN-MH'
  )
    AND (
      SELECT contributor_count = 41
      FROM public.pulse_aggregates
      WHERE topic_id = 'climate' AND region_code = 'IN' AND period_key = '7d'
    )
    AND (
      SELECT contributor_count_rounded = 40
      FROM public.public_pulse_heatmap
      WHERE topic_id = 'climate' AND region_code = 'IN' AND period_key = '7d'
    )
);

-- ---------------------------------------------------------------------------
-- View column contract: NO raw contributor_count or writing_count exposed
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'public_pulse_heatmap exposes no raw contributor_count or writing_count columns',
  NOT EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'public_pulse_heatmap'
      AND column_name IN ('contributor_count', 'writing_count')
  )
    AND EXISTS (
      SELECT 1
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap'
        AND column_name = 'contributor_count_rounded'
    )
    AND EXISTS (
      SELECT 1
      FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap'
        AND column_name = 'writing_count_rounded'
    )
);

-- ---------------------------------------------------------------------------
-- Privilege checks: anon denied SELECT; authenticated SELECT-only on view,
-- denied EXECUTE on refresh_pulse_aggregates & pulse_resolve_canonical_topic
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);

SELECT pg_temp.assert_fails(
  'anon denied SELECT on public_pulse_heatmap',
  'SELECT 1 FROM public.public_pulse_heatmap',
  '42501'
);

SELECT pg_temp.assert_fails(
  'anon denied EXECUTE on refresh_pulse_aggregates',
  'SELECT public.refresh_pulse_aggregates()',
  '42501'
);

SELECT pg_temp.assert_fails(
  'anon denied EXECUTE on pulse_resolve_canonical_topic',
  $$SELECT public.pulse_resolve_canonical_topic('climate')$$,
  '42501'
);

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', '10000000-0000-4000-8000-000000000001', true);

SELECT pg_temp.assert_true(
  'authenticated can SELECT from public_pulse_heatmap',
  (SELECT count(*) > 0 FROM public.public_pulse_heatmap)
);

SELECT pg_temp.assert_fails(
  'authenticated denied DELETE on public_pulse_heatmap',
  'DELETE FROM public.public_pulse_heatmap',
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated denied INSERT on public_pulse_heatmap',
  $$INSERT INTO public.public_pulse_heatmap (
      topic_id, region_code, region_level, period_key, updated_at
    ) VALUES ('x', 'US', 'country', '7d', now())$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated denied UPDATE on public_pulse_heatmap',
  $$UPDATE public.public_pulse_heatmap SET period_key = 'all'$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated denied EXECUTE on refresh_pulse_aggregates',
  'SELECT public.refresh_pulse_aggregates()',
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated denied EXECUTE on pulse_resolve_canonical_topic',
  $$SELECT public.pulse_resolve_canonical_topic('climate')$$,
  '42501'
);

RESET ROLE;

-- Verify explicit privilege matrix on view and functions.
SELECT pg_temp.assert_true(
  'public_pulse_heatmap grants SELECT-only to authenticated and nothing to anon',
  NOT has_table_privilege('anon', 'public.public_pulse_heatmap', 'SELECT')
    AND has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'DELETE')
);

SELECT pg_temp.assert_true(
  'service_role granted EXECUTE on refresh_pulse_aggregates and pulse_resolve_canonical_topic',
  has_function_privilege('service_role', 'public.refresh_pulse_aggregates(timestamptz)', 'EXECUTE')
    AND has_function_privilege('service_role', 'public.pulse_resolve_canonical_topic(text)', 'EXECUTE')
);

ROLLBACK;

\echo 'PASS: 006_pulse_aggregates_heatmap.sql'
