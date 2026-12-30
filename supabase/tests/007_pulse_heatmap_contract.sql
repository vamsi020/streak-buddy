-- Spec 004 H1 SQL verification suite: canonical-topic aggregation, k >= 20
-- suppression, nearest-5 rounding, residual country rollup, alias-chain
-- deduplication, global topic-trend view, and privilege/column contracts.
--
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running. Scenario names mirror
-- `test/fixtures/pulse_suppression_vectors.json`.

\set ON_ERROR_STOP on

BEGIN;

-- Isolate this suite from any pre-existing local demo/seed data.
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

CREATE OR REPLACE FUNCTION pg_temp.test_uuid(
  p_prefix text,
  p_n integer
)
RETURNS uuid
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT (p_prefix || '-' || lpad(p_n::text, 12, '0'))::uuid;
$$;

-- Seeds a synthetic auth user, writing, and classification row. Optional
-- revision/deleted parameters allow activity-filter coverage scenarios.
CREATE OR REPLACE FUNCTION pg_temp.seed_writing(
  p_user_id uuid,
  p_writing_id uuid,
  p_topic_ids text[],
  p_region_code text,
  p_created_at timestamptz,
  p_writing_revision integer DEFAULT 1,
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
    p_user_id::text || '@pulse-h1.invalid',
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
    (p_created_at AT TIME ZONE 'UTC')::date,
    p_writing_revision,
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
-- Fixed clock: 2026-12-30T12:00:00Z is ISO week 2026-W53;
-- 2026-12-16T12:00:00Z is ISO week 2026-W51;
-- 2026-12-09T12:00:00Z is ISO week 2026-W50.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  v_now timestamptz := TIMESTAMPTZ '2026-12-30T12:00:00Z';
  v_week51 timestamptz := TIMESTAMPTZ '2026-12-16T12:00:00Z';
  v_week50 timestamptz := TIMESTAMPTZ '2026-12-09T12:00:00Z';
  i integer;
  v_seq integer;
BEGIN
  -- Retired alias chain for the merged-topic vector:
  -- old-rest-v1 -> old-rest-v2 -> rest-balance (canonical root).
  -- Delete synthetic IDs first so repeat runs inside/outside this transaction
  -- remain conflict-safe.
  DELETE FROM public.pulse_topics
  WHERE id IN ('old-rest-v1', 'old-rest-v2');

  INSERT INTO public.pulse_topics (id, label, active, alias_of, version)
  VALUES
    ('old-rest-v2', 'Old Rest V2', false, 'rest-balance', 2),
    ('old-rest-v1', 'Old Rest V1', false, 'old-rest-v2', 2);

  -- 1. subregion_k19_50_writings_suppressed:
  --    19 distinct contributors across 50 writings in US-CA for technology.
  FOR i IN 1..50 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('10000000-0000-4000-8000', ((i - 1) % 19) + 1),
      pg_temp.test_uuid('11000000-0000-4000-8000', i),
      ARRAY['technology']::text[],
      'US-CA',
      v_now
    );
  END LOOP;

  -- 2. region_k20_emitted: 20 distinct contributors for community in GB-LND.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('20000000-0000-4000-8000', i),
      pg_temp.test_uuid('21000000-0000-4000-8000', i),
      ARRAY['community']::text[],
      'GB-LND',
      v_now
    );
  END LOOP;

  -- 3. region_k23_rounds_to_25: 23 distinct contributors for climate in IN-MH.
  FOR i IN 1..23 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('30000000-0000-4000-8000', i),
      pg_temp.test_uuid('31000000-0000-4000-8000', i),
      ARRAY['climate']::text[],
      'IN-MH',
      v_now
    );
  END LOOP;

  -- 4. Residual country rollup for economy:
  --    IN-MH: 20 distinct (emitted region, must be excluded from remainder)
  --    IN-KA: 12 distinct (suppressed -> rolls into IN)
  --    IN-DL: 10 distinct (suppressed -> rolls into IN)
  --    Expected country IN residual: raw 22 (rounded 20), NOT 42.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('40000000-0000-4000-8000', i),
      pg_temp.test_uuid('41000000-0000-4000-8000', i),
      ARRAY['economy']::text[],
      'IN-MH',
      v_now
    );
  END LOOP;

  FOR i IN 1..12 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('42000000-0000-4000-8000', i),
      pg_temp.test_uuid('43000000-0000-4000-8000', i),
      ARRAY['economy']::text[],
      'IN-KA',
      v_now
    );
  END LOOP;

  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('44000000-0000-4000-8000', i),
      pg_temp.test_uuid('45000000-0000-4000-8000', i),
      ARRAY['economy']::text[],
      'IN-DL',
      v_now
    );
  END LOOP;

  -- 5. merged_alias_contributor_counted_once:
  --    10 contributors write under old-rest-v1.
  --    9 contributors write with BOTH old-rest-v2 and canonical rest-balance
  --      in one writing (writing must be deduped).
  --    1 contributor (user 20) writes twice: once under old-rest-v1 and once
  --      under canonical rest-balance (contributor must be counted once).
  --    Canonical rest-balance in CA-ON: 20 distinct contributors, 21 writings.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('50000000-0000-4000-8000', i),
      pg_temp.test_uuid('51000000-0000-4000-8000', i),
      ARRAY['old-rest-v1']::text[],
      'CA-ON',
      v_now
    );
  END LOOP;

  FOR i IN 11..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('50000000-0000-4000-8000', i),
      pg_temp.test_uuid('51000000-0000-4000-8000', i),
      ARRAY['old-rest-v2', 'rest-balance']::text[],
      'CA-ON',
      v_now
    );
  END LOOP;

  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('50000000-0000-4000-8000', 20),
    pg_temp.test_uuid('51000000-0000-4000-8000', 20),
    ARRAY['old-rest-v1']::text[],
    'CA-ON',
    v_now
  );
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('50000000-0000-4000-8000', 20),
    pg_temp.test_uuid('51000000-0000-4000-8000', 21),
    ARRAY['rest-balance']::text[],
    'CA-ON',
    v_now
  );

  -- 6. global_trend_same_contributor_two_regions_counted_once (health, 2026-W51):
  --    Users 1..10 write in both US-CA and US-NY (20 writings).
  --    Users 11..15 write only US-CA (5 writings).
  --    Users 16..20 write only US-NY (5 writings).
  --    Global distinct contributors = 20 (not the per-region sum 30);
  --    global writings = 30.
  v_seq := 0;
  FOR i IN 1..10 LOOP
    v_seq := v_seq + 1;
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('60000000-0000-4000-8000', i),
      pg_temp.test_uuid('61000000-0000-4000-8000', v_seq),
      ARRAY['health']::text[],
      'US-CA',
      v_week51
    );
    v_seq := v_seq + 1;
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('60000000-0000-4000-8000', i),
      pg_temp.test_uuid('61000000-0000-4000-8000', v_seq),
      ARRAY['health']::text[],
      'US-NY',
      v_week51
    );
  END LOOP;

  FOR i IN 11..15 LOOP
    v_seq := v_seq + 1;
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('60000000-0000-4000-8000', i),
      pg_temp.test_uuid('61000000-0000-4000-8000', v_seq),
      ARRAY['health']::text[],
      'US-CA',
      v_week51
    );
  END LOOP;

  FOR i IN 16..20 LOOP
    v_seq := v_seq + 1;
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('60000000-0000-4000-8000', i),
      pg_temp.test_uuid('61000000-0000-4000-8000', v_seq),
      ARRAY['health']::text[],
      'US-NY',
      v_week51
    );
  END LOOP;

  -- 7. trend_activity_filter_coverage (identity, 2026-W50):
  --    19 active contributors + 1 soft-deleted + 1 flagged classification +
  --    1 stale-revision classification. If any contaminant were counted, the
  --    group would reach k >= 20 and emit a trend row; all must be excluded.
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('70000000-0000-4000-8000', i),
      pg_temp.test_uuid('71000000-0000-4000-8000', i),
      ARRAY['identity']::text[],
      'DE-BE',
      v_week50
    );
  END LOOP;

  -- Soft-deleted writing (deleted_at IS NOT NULL).
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 20),
    pg_temp.test_uuid('71000000-0000-4000-8000', 20),
    ARRAY['identity']::text[],
    'DE-BE',
    v_week50,
    1,
    1,
    v_week50,
    false
  );

  -- Flagged classification (deleted_flag = true).
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 21),
    pg_temp.test_uuid('71000000-0000-4000-8000', 21),
    ARRAY['identity']::text[],
    'DE-BE',
    v_week50,
    1,
    1,
    NULL,
    true
  );

  -- Stale classification revision (writing revision 2, classification 1).
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 22),
    pg_temp.test_uuid('71000000-0000-4000-8000', 22),
    ARRAY['identity']::text[],
    'DE-BE',
    v_week50,
    2,
    1,
    NULL,
    false
  );

  PERFORM public.refresh_pulse_aggregates(v_now);
END;
$$;

-- ---------------------------------------------------------------------------
-- Suppression, rounding, rollup, and alias assertions
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'subregion_k19_50_writings_suppressed: 19 contributors / 50 writings suppressed in heatmap and trend',
  NOT EXISTS (
    SELECT 1 FROM public.public_pulse_heatmap
    WHERE topic_id = 'technology'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'technology'
    )
    AND (
      SELECT contributor_count = 19 AND writing_count = 50
      FROM public.pulse_aggregates
      WHERE topic_id = 'technology'
        AND region_code = 'US'
        AND region_level = 'country'
        AND period_key = '7d'
    )
);

SELECT pg_temp.assert_true(
  'region_k20_emitted: k = 20 emitted at region and global trend (community GB-LND)',
  (
    SELECT contributor_count_rounded = 20
       AND writing_count_rounded = 20
       AND region_level = 'region'
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'community'
      AND region_code = 'GB-LND'
      AND period_key = '7d'
  )
    AND (
      SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
      FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'community' AND period_key = '2026-W53'
    )
);

SELECT pg_temp.assert_true(
  'region_k23_rounds_to_25: 23 contributors round to 25 in heatmap and trend (climate IN-MH)',
  (
    SELECT contributor_count_rounded = 25
       AND writing_count_rounded = 25
       AND region_level = 'region'
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'climate'
      AND region_code = 'IN-MH'
      AND period_key = '7d'
  )
    AND (
      SELECT contributor_count_rounded = 25 AND writing_count_rounded = 25
      FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'climate' AND period_key = '2026-W53'
    )
);

SELECT pg_temp.assert_true(
  'country_remainder_12_plus_10_rounds_to_20: emitted IN-MH excluded; residual IN is raw 22 -> rounded 20 (not 42)',
  (
    SELECT contributor_count_rounded = 20
       AND writing_count_rounded = 20
       AND region_level = 'region'
    FROM public.public_pulse_heatmap
    WHERE topic_id = 'economy'
      AND region_code = 'IN-MH'
      AND period_key = '7d'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap
      WHERE topic_id = 'economy'
        AND region_code IN ('IN-KA', 'IN-DL')
    )
    AND (
      SELECT contributor_count = 22 AND writing_count = 22
      FROM public.pulse_aggregates
      WHERE topic_id = 'economy'
        AND region_code = 'IN'
        AND region_level = 'country'
        AND period_key = '7d'
    )
    AND (
      SELECT contributor_count_rounded = 20
         AND writing_count_rounded = 20
         AND region_level = 'country'
      FROM public.public_pulse_heatmap
      WHERE topic_id = 'economy'
        AND region_code = 'IN'
        AND period_key = '7d'
    )
);

SELECT pg_temp.assert_true(
  'merged_alias_contributor_counted_once: alias chain deduped before contributor/writing counts (rest-balance CA-ON)',
  (
    SELECT contributor_count = 20 AND writing_count = 21
    FROM public.pulse_aggregates
    WHERE topic_id = 'rest-balance'
      AND region_code = 'CA-ON'
      AND period_key = '7d'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.pulse_aggregates
      WHERE topic_id IN ('old-rest-v1', 'old-rest-v2')
    )
    AND (
      SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
      FROM public.public_pulse_heatmap
      WHERE topic_id = 'rest-balance'
        AND region_code = 'CA-ON'
        AND period_key = '7d'
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap_trend
      WHERE topic_id IN ('old-rest-v1', 'old-rest-v2')
    )
    AND (
      SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
      FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'rest-balance' AND period_key = '2026-W53'
    )
);

SELECT pg_temp.assert_true(
  'global_trend_same_contributor_two_regions_counted_once: global distinct 20 (not summed 30), writings 30 (health 2026-W51)',
  (
    SELECT contributor_count_rounded = 20 AND writing_count_rounded = 30
    FROM public.public_pulse_heatmap_trend
    WHERE topic_id = 'health' AND period_key = '2026-W51'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.public_pulse_heatmap
      WHERE topic_id = 'health'
        AND region_code IN ('US-CA', 'US-NY')
    )
    AND (
      SELECT contributor_count = 20 AND writing_count = 30
      FROM public.pulse_aggregates
      WHERE topic_id = 'health'
        AND region_code = 'US'
        AND region_level = 'country'
        AND period_key = '2026-W51'
    )
);

SELECT pg_temp.assert_true(
  'null on zero: absent topic and suppressed 19-contributor topic return no trend rows and NULL max',
  (SELECT count(*) = 0 FROM public.public_pulse_heatmap_trend WHERE topic_id = 'no-such-topic')
    AND (
      SELECT max(contributor_count_rounded) IS NULL
      FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'no-such-topic'
    )
    AND (
      SELECT max(contributor_count_rounded) IS NULL
      FROM public.public_pulse_heatmap_trend
      WHERE topic_id = 'technology'
    )
);

-- ---------------------------------------------------------------------------
-- Trend activity-filter coverage: soft-deleted, flagged classification, and
-- stale-revision classification must not count toward global trends.
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'trend_activity_filters: 19 active + 3 contaminants emit no trend row (identity 2026-W50)',
  NOT EXISTS (
    SELECT 1
    FROM public.public_pulse_heatmap_trend
    WHERE topic_id = 'identity'
      AND period_key = '2026-W50'
  )
);

-- Add the 20th active contributor and recompute aggregates.
DO $$
DECLARE
  v_now timestamptz := TIMESTAMPTZ '2026-12-30T12:00:00Z';
  v_week50 timestamptz := TIMESTAMPTZ '2026-12-09T12:00:00Z';
BEGIN
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 23),
    pg_temp.test_uuid('71000000-0000-4000-8000', 23),
    ARRAY['identity']::text[],
    'DE-BE',
    v_week50
  );
  PERFORM public.refresh_pulse_aggregates(v_now);
END;
$$;

SELECT pg_temp.assert_true(
  'trend_activity_filters: 20 active contributors emit 20/20; soft-deleted, flagged, and stale-revision rows excluded',
  (
    SELECT contributor_count_rounded = 20 AND writing_count_rounded = 20
    FROM public.public_pulse_heatmap_trend
    WHERE topic_id = 'identity'
      AND period_key = '2026-W50'
  )
);

-- ---------------------------------------------------------------------------
-- View column and security_barrier contracts
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'public_pulse_heatmap_trend exposes only rounded global columns (no raw counts or region columns)',
  (
    SELECT array_agg(column_name::text ORDER BY ordinal_position)
      = ARRAY[
          'topic_id',
          'period_key',
          'contributor_count_rounded',
          'writing_count_rounded'
        ]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'public_pulse_heatmap_trend'
  )
    AND NOT EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap_trend'
        AND column_name IN ('contributor_count', 'writing_count')
    )
    AND (
      SELECT 'security_barrier=true' = ANY(COALESCE(c.reloptions, ARRAY[]::text[]))
      FROM pg_class AS c
      INNER JOIN pg_namespace AS n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = 'public_pulse_heatmap_trend'
    )
);

SELECT pg_temp.assert_true(
  'public_pulse_heatmap contract intact: only rounded counts exposed and security_barrier enabled',
  NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'public_pulse_heatmap'
      AND column_name IN ('contributor_count', 'writing_count')
  )
    AND EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap'
        AND column_name = 'contributor_count_rounded'
    )
    AND EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap'
        AND column_name = 'writing_count_rounded'
    )
    AND EXISTS (
      SELECT 1 FROM information_schema.columns
      WHERE table_schema = 'public'
        AND table_name = 'public_pulse_heatmap'
        AND column_name = 'region_level'
    )
    AND (
      SELECT 'security_barrier=true' = ANY(COALESCE(c.reloptions, ARRAY[]::text[]))
      FROM pg_class AS c
      INNER JOIN pg_namespace AS n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = 'public_pulse_heatmap'
    )
);

-- ---------------------------------------------------------------------------
-- Privilege matrix: anon/authenticated denied; service_role SELECT-only
-- ---------------------------------------------------------------------------

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);

SELECT pg_temp.assert_fails(
  'anon denied SELECT on public_pulse_heatmap_trend',
  'SELECT 1 FROM public.public_pulse_heatmap_trend',
  '42501'
);

RESET ROLE;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config(
  'request.jwt.claim.sub',
  '10000000-0000-4000-8000-000000000001',
  true
);

SELECT pg_temp.assert_fails(
  'authenticated denied SELECT on public_pulse_heatmap_trend',
  'SELECT 1 FROM public.public_pulse_heatmap_trend',
  '42501'
);

RESET ROLE;

SET LOCAL ROLE service_role;

SELECT pg_temp.assert_true(
  'service_role can SELECT from public_pulse_heatmap_trend',
  (SELECT count(*) > 0 FROM public.public_pulse_heatmap_trend)
);

RESET ROLE;

SELECT pg_temp.assert_true(
  'public_pulse_heatmap_trend grants SELECT only to service_role and nothing to anon/authenticated',
  NOT has_table_privilege('anon', 'public.public_pulse_heatmap_trend', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap_trend', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap_trend', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap_trend', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap_trend', 'DELETE')
    AND has_table_privilege('service_role', 'public.public_pulse_heatmap_trend', 'SELECT')
    AND NOT has_table_privilege('service_role', 'public.public_pulse_heatmap_trend', 'INSERT')
    AND NOT has_table_privilege('service_role', 'public.public_pulse_heatmap_trend', 'UPDATE')
    AND NOT has_table_privilege('service_role', 'public.public_pulse_heatmap_trend', 'DELETE')
);

ROLLBACK;

\echo 'PASS: 007_pulse_heatmap_contract.sql'
