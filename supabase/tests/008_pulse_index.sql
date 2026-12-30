-- Spec 004 H7a SQL verification suite: Collective Wellbeing Index method
-- registry, snapshot computation (contributor-equal scoring, consistency,
-- k >= 20 distinct contributors, nearest-5 rounding, 95% CI bands), alias
-- resolution, activity filters, idempotency, period validation, and
-- privilege/column contracts.
--
-- Executed inside a single transaction that rolls back at the end so local
-- dev databases remain clean after running. Scenario values mirror
-- `test/fixtures/pulse_index_vectors.json`.

\set ON_ERROR_STOP on

BEGIN;

-- Isolate from any pre-existing local demo/seed data and synthetic topics.
DELETE FROM public.pulse_index_snapshots;
DELETE FROM public.pulse_classifications;
DELETE FROM public.pulse_writings;
DELETE FROM public.pulse_aggregates;
DELETE FROM public.pulse_topics WHERE id IN ('old-index-mh-v1', 'old-index-mh-v2');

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

CREATE OR REPLACE FUNCTION pg_temp.assert_invalid_period_key(
  p_label text,
  p_sql text
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: expected invalid_period_key error, statement succeeded',
    p_label;
EXCEPTION
  WHEN OTHERS THEN
    IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
      RAISE;
    END IF;
    IF SQLSTATE <> '22023' OR SQLERRM NOT LIKE 'invalid_period_key%' THEN
      RAISE EXCEPTION 'FAIL [%]: expected invalid_period_key (22023), got % (%)',
        p_label, SQLSTATE, SQLERRM;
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

CREATE OR REPLACE FUNCTION pg_temp.assert_fails_containing(
  p_label text,
  p_sql text,
  p_expected_sqlstate text,
  p_expected_message_part text
)
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  EXECUTE p_sql;
  RAISE EXCEPTION 'FAIL [%]: expected error %, but statement succeeded',
    p_label, p_expected_sqlstate;
EXCEPTION
  WHEN OTHERS THEN
    IF SQLSTATE = 'P0001' AND SQLERRM LIKE 'FAIL [%' THEN
      RAISE;
    END IF;
    IF SQLSTATE <> p_expected_sqlstate
       OR SQLERRM NOT LIKE '%' || p_expected_message_part || '%' THEN
      RAISE EXCEPTION
        'FAIL [%]: expected SQLSTATE % containing %, got % (%)',
        p_label,
        p_expected_sqlstate,
        p_expected_message_part,
        SQLSTATE,
        SQLERRM;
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
    p_user_id::text || '@pulse-index.invalid',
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

CREATE OR REPLACE FUNCTION pg_temp.reset_pulse_index_data()
RETURNS void
LANGUAGE plpgsql
AS $$
BEGIN
  DELETE FROM public.pulse_index_snapshots;
  DELETE FROM public.pulse_classifications;
  DELETE FROM public.pulse_writings;
  DELETE FROM public.pulse_aggregates;
  DELETE FROM public.pulse_topics
   WHERE id IN ('old-index-mh-v1', 'old-index-mh-v2');
END;
$$;

-- Fixed clocks for deterministic ISO weeks:
--   p_now 2026-12-30T12:00:00Z -> current week 2026-W53, latest complete 2026-W52
--   W52 bounds: [2026-12-21T00:00:00Z, 2026-12-28T00:00:00Z)
--   W51 start 2026-12-14, W50 start 2026-12-07, W49 start 2026-11-30,
--   W48 start 2026-11-23.

-- ---------------------------------------------------------------------------
-- 1. pulse_index_methods v1 seed verification
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'method v1 seeded active with expected fields',
  (
    SELECT
      version = 'v1'
      AND active = true
      AND confidence_method = 'contributor_mean_95ci_min5'
      AND published_at = TIMESTAMPTZ '2026-12-30T00:00:00Z'
      AND char_length(btrim(rationale)) > 0
    FROM public.pulse_index_methods
    WHERE version = 'v1'
  )
);

SELECT pg_temp.assert_true(
  'method v1 dimensions_json and rationale match the shared fixture exactly',
  (
    SELECT
      dimensions_json = $json${
        "consistency": {
          "label": "Consistency",
          "description": "Share of the week's contributors who also wrote in the same region (any region for GLOBAL) during at least one of the prior three complete ISO weeks."
        },
        "connection": {
          "label": "Connection",
          "description": "Contributor-equal average of topic-mapped connection weights for the week."
        },
        "expressed_strain": {
          "label": "Expressed strain",
          "description": "Contributor-equal average of topic-mapped expressed-strain weights for the week."
        },
        "agency_hopefulness": {
          "label": "Agency & hopefulness",
          "description": "Contributor-equal average of topic-mapped agency-and-hopefulness weights for the week."
        }
      }$json$::jsonb
      AND rationale = $txt$Self-selected sample of app users; not prevalence, diagnosis, or clinical advice. Scores are contributor-equal aggregates over complete UTC ISO weeks, published only for GLOBAL and countries with at least 20 distinct contributors, rounded to the nearest 5, with 95% contributor-level confidence bands.$txt$
    FROM public.pulse_index_methods
    WHERE version = 'v1'
  )
);

SELECT pg_temp.assert_true(
  'method v1 weights_json matches the shared fixture exactly',
  (
    SELECT weights_json = $json${
      "fallback": {
        "connection": 0.3333333333,
        "expressed_strain": 0.3333333333,
        "agency_hopefulness": 0.3333333334
      },
      "topics": {
        "relationships": {"connection": 1.0},
        "community": {"connection": 0.7, "agency_hopefulness": 0.3},
        "mental-health": {"expressed_strain": 0.6, "agency_hopefulness": 0.4},
        "work-purpose": {"agency_hopefulness": 0.6, "expressed_strain": 0.4},
        "habits-growth": {"agency_hopefulness": 0.8, "connection": 0.2},
        "rest-balance": {"agency_hopefulness": 0.5, "expressed_strain": 0.5},
        "health": {"expressed_strain": 0.5, "agency_hopefulness": 0.5},
        "identity": {"agency_hopefulness": 0.6, "connection": 0.4},
        "society-culture": {"connection": 0.6, "agency_hopefulness": 0.4},
        "economy": {"expressed_strain": 0.7, "agency_hopefulness": 0.3},
        "climate": {"expressed_strain": 0.5, "agency_hopefulness": 0.5},
        "technology": {"expressed_strain": 0.4, "connection": 0.3, "agency_hopefulness": 0.3}
      }
    }$json$::jsonb
    FROM public.pulse_index_methods
    WHERE version = 'v1'
  )
);

SELECT pg_temp.assert_true(
  'method v1 has 12 topics, each vector sums to 1 within 1e-6, only topic-driven keys',
  (
    SELECT
      (SELECT count(*) FROM jsonb_each(weights_json->'topics')) = 12
      AND abs((
        SELECT sum(v::numeric)
        FROM jsonb_each_text(weights_json->'fallback') AS e(k, v)
      ) - 1.0) <= 1e-6
      AND NOT EXISTS (
        SELECT 1
        FROM jsonb_each(weights_json->'topics') AS t(topic_id, vector)
        CROSS JOIN LATERAL (
          SELECT sum(v::numeric) AS total
          FROM jsonb_each_text(t.vector) AS e(k, v)
        ) AS s
        WHERE abs(s.total - 1.0) > 1e-6
      )
      AND NOT EXISTS (
        SELECT 1
        FROM jsonb_each(weights_json->'topics') AS t(topic_id, vector)
        CROSS JOIN LATERAL jsonb_object_keys(vector) AS k(dim)
        WHERE k.dim NOT IN ('connection', 'expressed_strain', 'agency_hopefulness')
      )
      AND NOT EXISTS (
        SELECT 1
        FROM jsonb_object_keys(weights_json->'fallback') AS k(dim)
        WHERE k.dim NOT IN ('connection', 'expressed_strain', 'agency_hopefulness')
      )
    FROM public.pulse_index_methods
    WHERE version = 'v1'
  )
);

SELECT pg_temp.assert_true(
  'pulse_index_weights_valid accepts valid v1/custom weights and rejects malformed shapes',
  public.pulse_index_weights_valid(
    (SELECT weights_json FROM public.pulse_index_methods WHERE version = 'v1')
  )
  AND NOT public.pulse_index_weights_valid(NULL)
  AND NOT public.pulse_index_weights_valid('[]'::jsonb)
  AND NOT public.pulse_index_weights_valid('{}'::jsonb)
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{},"extra":{}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.5,"expressed_strain":0.5},"topics":{}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.4,"expressed_strain":0.3,"agency_hopefulness":0.3,"consistency":0.0},"topics":{}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":-0.1,"expressed_strain":0.6,"agency_hopefulness":0.5},"topics":{}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.5,"expressed_strain":0.5,"agency_hopefulness":0.5},"topics":{}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":{"connection":0.5,"expressed_strain":0.5,"consistency":0.0}}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":{"connection":0.6,"expressed_strain":0.6}}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":{"connection":-0.2,"expressed_strain":1.2,"agency_hopefulness":0.0}}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":{"connection":"1.0"}}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":{}}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"bad":1}}'::jsonb
  )
  AND NOT public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"   ":{"connection":1.0}}}'::jsonb
  )
  AND public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{"custom-topic":{"connection":0.5,"expressed_strain":0.5}}}'::jsonb
  )
  AND public.pulse_index_weights_valid(
    '{"fallback":{"connection":0.3333333333,"expressed_strain":0.3333333333,"agency_hopefulness":0.3333333334},"topics":{}}'::jsonb
  )
);

SELECT pg_temp.assert_fails(
  'pulse_index_methods CHECK rejects malformed weights_json',
  $$INSERT INTO public.pulse_index_methods (
      version, dimensions_json, weights_json, confidence_method, rationale,
      active, published_at
    )
    SELECT
      'v-bad-weights-check',
      dimensions_json,
      '{"fallback":{"connection":0.5,"expressed_strain":0.5,"agency_hopefulness":0.5},"topics":{}}'::jsonb,
      confidence_method,
      rationale,
      false,
      now()
    FROM public.pulse_index_methods
    WHERE version = 'v1'$$,
  '23514'
);

-- ---------------------------------------------------------------------------
-- 2. Table contract and privileges
-- ---------------------------------------------------------------------------

SELECT pg_temp.assert_true(
  'pulse_index_snapshots exposes only rounded contributor count (no raw k)',
  (
    SELECT array_agg(column_name::text ORDER BY ordinal_position) = ARRAY[
      'id',
      'period_key',
      'region_code',
      'dimensions_json',
      'weights_version',
      'weights_json',
      'confidence_bands_json',
      'contributor_count_rounded',
      'published_at'
    ]
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'pulse_index_snapshots'
  )
  AND NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'pulse_index_snapshots'
      AND column_name IN ('contributor_count', 'contributor_count_raw', 'raw_k')
  )
);

SELECT pg_temp.assert_fails(
  'snapshots reject invalid period_key format via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-53', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_true(
  'pulse_index_is_valid_period_key rejects impossible ISO weeks and NULL',
  public.pulse_index_is_valid_period_key('2026-W53')
    AND public.pulse_index_is_valid_period_key('2025-W52')
    AND NOT public.pulse_index_is_valid_period_key('2025-W53')
    AND NOT public.pulse_index_is_valid_period_key('0000-W01')
    AND NOT public.pulse_index_is_valid_period_key('2026-W00')
    AND NOT public.pulse_index_is_valid_period_key('2026-W54')
    AND NOT public.pulse_index_is_valid_period_key('2026-53')
    AND NOT public.pulse_index_is_valid_period_key(NULL)
);
SELECT pg_temp.assert_fails(
  'snapshots reject impossible 2025-W53 via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2025-W53', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject impossible 0000-W01 via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '0000-W01', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject ZZ region_code via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'ZZ',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject unrounded dimension score via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'GLOBAL',
      '{"consistency":52,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject confidence band width below 5 via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":45,"high":45},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject sub-threshold or unrounded contributor_count_rounded via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      15, now()
    )$$,
  '23514'
);
SELECT pg_temp.assert_fails(
  'snapshots reject unrounded contributor_count_rounded (22) via CHECK',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      22, now()
    )$$,
  '23514'
);

SELECT pg_temp.assert_true(
  'privilege matrix: anon denied; authenticated SELECT-only; service_role writes',
  NOT has_table_privilege('anon', 'public.pulse_index_methods', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.pulse_index_snapshots', 'SELECT')
    AND has_table_privilege('authenticated', 'public.pulse_index_methods', 'SELECT')
    AND has_table_privilege('authenticated', 'public.pulse_index_snapshots', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_methods', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_methods', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_methods', 'DELETE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_snapshots', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_snapshots', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_index_snapshots', 'DELETE')
    AND has_table_privilege('service_role', 'public.pulse_index_methods', 'SELECT')
    AND has_table_privilege('service_role', 'public.pulse_index_snapshots', 'SELECT')
    AND has_table_privilege('service_role', 'public.pulse_index_snapshots', 'INSERT')
    AND has_table_privilege('service_role', 'public.pulse_index_snapshots', 'UPDATE')
    AND has_table_privilege('service_role', 'public.pulse_index_snapshots', 'DELETE')
);

SELECT pg_temp.assert_true(
  'function grants: service_role executes compute_pulse_index_snapshot; others denied',
  has_function_privilege(
    'service_role',
    'public.compute_pulse_index_snapshot(text,timestamptz)',
    'EXECUTE'
  )
    AND NOT has_function_privilege(
      'anon',
      'public.compute_pulse_index_snapshot(text,timestamptz)',
      'EXECUTE'
    )
    AND NOT has_function_privilege(
      'authenticated',
      'public.compute_pulse_index_snapshot(text,timestamptz)',
      'EXECUTE'
    )
);

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);

SELECT pg_temp.assert_fails(
  'anon denied SELECT on pulse_index_methods',
  'SELECT 1 FROM public.pulse_index_methods',
  '42501'
);
SELECT pg_temp.assert_fails(
  'anon denied SELECT on pulse_index_snapshots',
  'SELECT 1 FROM public.pulse_index_snapshots',
  '42501'
);
SELECT pg_temp.assert_fails(
  'anon denied EXECUTE compute_pulse_index_snapshot',
  $$SELECT public.compute_pulse_index_snapshot('2026-W52', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$,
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

SELECT pg_temp.assert_true(
  'authenticated can SELECT method rows',
  (SELECT count(*) = 1 FROM public.pulse_index_methods WHERE version = 'v1')
);
SELECT pg_temp.assert_fails(
  'authenticated denied INSERT on pulse_index_methods',
  $$INSERT INTO public.pulse_index_methods (
      version, dimensions_json, weights_json, confidence_method, rationale, active, published_at
    ) VALUES (
      'v-test', '{}'::jsonb, '{}'::jsonb, 'x', 'x', true, now()
    )$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied UPDATE on pulse_index_methods',
  $$UPDATE public.pulse_index_methods SET rationale = 'x' WHERE version = 'v1'$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied DELETE on pulse_index_methods',
  'DELETE FROM public.pulse_index_methods WHERE version = ''v1''',
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied INSERT on pulse_index_snapshots',
  $$INSERT INTO public.pulse_index_snapshots (
      period_key, region_code, dimensions_json, weights_version, weights_json,
      confidence_bands_json, contributor_count_rounded, published_at
    ) VALUES (
      '2026-W52', 'GLOBAL',
      '{"consistency":0,"connection":0,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
      'v1', '{}'::jsonb,
      '{"consistency":{"low":0,"high":5},"connection":{"low":0,"high":5},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
      20, now()
    )$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied UPDATE on pulse_index_snapshots',
  $$UPDATE public.pulse_index_snapshots SET contributor_count_rounded = 20$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied DELETE on pulse_index_snapshots',
  'DELETE FROM public.pulse_index_snapshots WHERE region_code IS NOT NULL',
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated denied EXECUTE compute_pulse_index_snapshot',
  $$SELECT public.compute_pulse_index_snapshot('2026-W52', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$,
  '42501'
);

RESET ROLE;

SET LOCAL ROLE service_role;
SELECT pg_temp.assert_true(
  'service_role can SELECT pulses index tables',
  (SELECT count(*) = 1 FROM public.pulse_index_methods WHERE version = 'v1')
    AND (SELECT count(*) >= 0 FROM public.pulse_index_snapshots)
);
SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 2b. Server-side method validation before writing snapshots
-- ---------------------------------------------------------------------------

INSERT INTO public.pulse_index_methods (
  version, dimensions_json, weights_json, confidence_method, rationale,
  active, published_at
)
SELECT
  'v-bad-confidence',
  dimensions_json,
  weights_json,
  'unsupported_confidence_method',
  rationale,
  true,
  TIMESTAMPTZ '2027-01-01T00:00:00Z'
FROM public.pulse_index_methods
WHERE version = 'v1';

SELECT pg_temp.assert_fails_containing(
  'compute rejects unsupported confidence_method before writing snapshots',
  $$SELECT public.compute_pulse_index_snapshot(
      '2026-W52',
      TIMESTAMPTZ '2026-12-30T12:00:00Z'
    )$$,
  '22023',
  'confidence_method'
);

SELECT pg_temp.assert_true(
  'no snapshot rows written when active method confidence_method is unsupported',
  (SELECT count(*) = 0 FROM public.pulse_index_snapshots)
);

DELETE FROM public.pulse_index_methods WHERE version = 'v-bad-confidence';

-- Temporarily drop the table CHECK so we can exercise the function's own
-- weights guard against a malformed active method row.
ALTER TABLE public.pulse_index_methods
  DROP CONSTRAINT pulse_index_methods_weights_valid;

INSERT INTO public.pulse_index_methods (
  version, dimensions_json, weights_json, confidence_method, rationale,
  active, published_at
)
SELECT
  'v-bad-weights-compute',
  dimensions_json,
  '{"fallback":{"connection":0.5,"expressed_strain":0.5,"agency_hopefulness":0.5},"topics":{}}'::jsonb,
  'contributor_mean_95ci_min5',
  rationale,
  true,
  TIMESTAMPTZ '2027-01-02T00:00:00Z'
FROM public.pulse_index_methods
WHERE version = 'v1';

SELECT pg_temp.assert_fails_containing(
  'compute rejects malformed active-method weights before writing snapshots',
  $$SELECT public.compute_pulse_index_snapshot(
      '2026-W52',
      TIMESTAMPTZ '2026-12-30T12:00:00Z'
    )$$,
  '22023',
  'weights_json'
);

SELECT pg_temp.assert_true(
  'no snapshot rows written when active method weights are malformed',
  (SELECT count(*) = 0 FROM public.pulse_index_snapshots)
);

DELETE FROM public.pulse_index_methods WHERE version = 'v-bad-weights-compute';

ALTER TABLE public.pulse_index_methods
  ADD CONSTRAINT pulse_index_methods_weights_valid
  CHECK (public.pulse_index_weights_valid(weights_json));

-- ---------------------------------------------------------------------------
-- 3. k = 19 (50 writings) suppressed; k = 20 emitted; rerun idempotent
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_created timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  -- 19 distinct contributors across 50 writings in US-CA.
  FOR i IN 1..50 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('10000000-0000-4000-8000', ((i - 1) % 19) + 1),
      pg_temp.test_uuid('11000000-0000-4000-8000', i),
      ARRAY['technology']::text[],
      'US-CA',
      v_created
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  '19 distinct contributors (50 writings) produce no US or GLOBAL snapshot row',
  (SELECT count(*) = 0 FROM public.pulse_index_snapshots)
);

DO $$
BEGIN
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('10000000-0000-4000-8000', 20),
    pg_temp.test_uuid('11000000-0000-4000-8000', 51),
    ARRAY['technology']::text[],
    'US-CA',
    TIMESTAMPTZ '2026-12-23T12:00:00Z'
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  '20 distinct contributors emit GLOBAL and US rows with rounded count 20',
  (SELECT count(*) = 2 FROM public.pulse_index_snapshots)
    AND (
      SELECT contributor_count_rounded = 20
        AND weights_version = 'v1'
        AND dimensions_json ?& ARRAY[
          'consistency', 'connection', 'expressed_strain', 'agency_hopefulness'
        ]
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'US'
    )
    AND (
      SELECT contributor_count_rounded = 20
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'GLOBAL'
    )
);

CREATE TEMP TABLE _index_before_idempotent AS
SELECT
  period_key,
  region_code,
  dimensions_json,
  weights_version,
  weights_json,
  confidence_bands_json,
  contributor_count_rounded,
  published_at
FROM public.pulse_index_snapshots;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'rerun is idempotent: same row count and values, no duplicates',
  (SELECT count(*) = 2 FROM public.pulse_index_snapshots)
    AND NOT EXISTS (
      SELECT period_key, region_code, dimensions_json, weights_version,
             weights_json, confidence_bands_json, contributor_count_rounded,
             published_at
      FROM _index_before_idempotent
      EXCEPT
      SELECT period_key, region_code, dimensions_json, weights_version,
             weights_json, confidence_bands_json, contributor_count_rounded,
             published_at
      FROM public.pulse_index_snapshots
    )
    AND NOT EXISTS (
      SELECT period_key, region_code, dimensions_json, weights_version,
             weights_json, confidence_bands_json, contributor_count_rounded,
             published_at
      FROM public.pulse_index_snapshots
      EXCEPT
      SELECT period_key, region_code, dimensions_json, weights_version,
             weights_json, confidence_bands_json, contributor_count_rounded,
             published_at
      FROM _index_before_idempotent
    )
);

DROP TABLE _index_before_idempotent;

-- ---------------------------------------------------------------------------
-- 4. ZZ excluded from country rows but included in GLOBAL
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_created timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('12000000-0000-4000-8000', i),
      pg_temp.test_uuid('13000000-0000-4000-8000', i),
      ARRAY['health']::text[],
      'ZZ-ZZ',
      v_created
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'ZZ never gets a country row but its 20 contributors count in GLOBAL',
  (SELECT count(*) = 1 FROM public.pulse_index_snapshots)
    AND NOT EXISTS (
      SELECT 1 FROM public.pulse_index_snapshots WHERE region_code = 'ZZ'
    )
    AND (
      SELECT contributor_count_rounded = 20
      FROM public.pulse_index_snapshots
      WHERE region_code = 'GLOBAL'
    )
);

-- ---------------------------------------------------------------------------
-- 5. Fixture scoring parity:
--    - US: contributor_equal_k20_mixed_topics (10 relationships/prior-active,
--      10 economy/no-prior) -> dims 50/50/35/15, bands fixture, count 20
--    - BR: contributor_count_k23_rounds_to_25 -> dims 0/100/0/0, bands 0-5,
--      95-100, 0-5, 0-5, count 25
--    - GLOBAL: 43 contributors -> rounded 45
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  v_prior timestamptz := TIMESTAMPTZ '2026-12-16T12:00:00Z';
  i integer;
BEGIN
  -- US-CA: 10 relationships with prior W51 activity.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('20000000-0000-4000-8000', i),
      pg_temp.test_uuid('21000000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'US-CA',
      v_target
    );
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('20000000-0000-4000-8000', i),
      pg_temp.test_uuid('21100000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'US-CA',
      v_prior
    );
  END LOOP;

  -- US-CA: 10 economy with no prior activity.
  FOR i IN 11..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('20000000-0000-4000-8000', i),
      pg_temp.test_uuid('21000000-0000-4000-8000', i),
      ARRAY['economy']::text[],
      'US-CA',
      v_target
    );
  END LOOP;

  -- BR-SP: 23 relationships with no prior activity.
  FOR i IN 1..23 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('22000000-0000-4000-8000', i),
      pg_temp.test_uuid('23000000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'BR-SP',
      v_target
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'fixture scoring vector US matches expected dimensions, bands, and rounded count',
  (
    SELECT
      dimensions_json = '{"consistency":50,"connection":50,"expressed_strain":35,"agency_hopefulness":15}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":30,"high":70},
        "connection":{"low":30,"high":70},
        "expressed_strain":{"low":20,"high":50},
        "agency_hopefulness":{"low":10,"high":20}
      }'::jsonb
      AND contributor_count_rounded = 20
      AND weights_version = 'v1'
      AND weights_json = (
        SELECT weights_json FROM public.pulse_index_methods WHERE version = 'v1'
      )
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'US'
  )
);

SELECT pg_temp.assert_true(
  'fixture scoring vector BR matches expected dimensions, bands, and 23 -> 25 count',
  (
    SELECT
      dimensions_json = '{"consistency":0,"connection":100,"expressed_strain":0,"agency_hopefulness":0}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":95,"high":100},
        "expressed_strain":{"low":0,"high":5},
        "agency_hopefulness":{"low":0,"high":5}
      }'::jsonb
      AND contributor_count_rounded = 25
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'BR'
  )
);

SELECT pg_temp.assert_true(
  'GLOBAL combines all 43 distinct contributors and rounds count to 45',
  (
    SELECT contributor_count_rounded = 45
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'GLOBAL'
  )
);

-- Authenticated RLS read policy on populated snapshot rows (not an empty table).
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config(
  'request.jwt.claim.sub',
  '20000000-0000-4000-8000-000000000001',
  true
);
SELECT pg_temp.assert_true(
  'authenticated SELECT sees all populated published snapshot rows',
  (
    SELECT count(*) = 3
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
  )
);
RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5b. Unknown-topic fallback rounding and confidence-band clipping
--     - NZ: 20 contributors under an unmapped topic -> fallback vector
--       (33.333... -> rounded 35) and min-width bands 35-40
--     - MX: 1 relationships + 19 economy -> connection 100 vs 0, mean 5 ->
--       clipped band 0-15
--     - AR: 19 relationships + 1 economy -> connection mean 95 ->
--       clipped band 85-100
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('24000000-0000-4000-8000', i),
      pg_temp.test_uuid('25000000-0000-4000-8000', i),
      ARRAY['unmapped-topic']::text[],
      'NZ-AUK',
      v_target
    );
  END LOOP;

  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('26000000-0000-4000-8000', i),
      pg_temp.test_uuid('27000000-0000-4000-8000', i),
      ARRAY[
        CASE WHEN i = 1 THEN 'relationships' ELSE 'economy' END
      ]::text[],
      'MX-CMX',
      v_target
    );
  END LOOP;

  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('28000000-0000-4000-8000', i),
      pg_temp.test_uuid('29000000-0000-4000-8000', i),
      ARRAY[
        CASE WHEN i = 20 THEN 'economy' ELSE 'relationships' END
      ]::text[],
      'AR-C',
      v_target
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'unmapped topic uses fallback vector and scores round 33.333 -> 35 with 35-40 min-width bands',
  (
    SELECT
      dimensions_json = '{"consistency":0,"connection":35,"expressed_strain":35,"agency_hopefulness":35}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":35,"high":40},
        "expressed_strain":{"low":35,"high":40},
        "agency_hopefulness":{"low":35,"high":40}
      }'::jsonb
      AND contributor_count_rounded = 20
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'NZ'
  )
);

SELECT pg_temp.assert_true(
  'low confidence endpoint clips to 0 (MX connection band 0-15)',
  (
    SELECT confidence_bands_json->'connection' = '{"low":0,"high":15}'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'MX'
  )
);

SELECT pg_temp.assert_true(
  'high confidence endpoint clips to 100 (AR connection band 85-100)',
  (
    SELECT confidence_bands_json->'connection' = '{"low":85,"high":100}'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'AR'
  )
);

-- ---------------------------------------------------------------------------
-- 5c. Contributor-equal vs writing-weighted means (prolific contributor)
--     19 single-writing relationships contributors + 1 contributor with
--     relationships + economy + technology writings.
--     Contributor-equal -> connection 95 / strain 0 / agency 0.
--     A writing-weighted mean would instead give 90 / 5 / 5.
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('70000000-0000-4000-8000', i),
      pg_temp.test_uuid('71000000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'IE-DUB',
      v_target
    );
  END LOOP;

  -- Prolific contributor 20: three target-week writings of different topics.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 20),
    pg_temp.test_uuid('71000000-0000-4000-8000', 20),
    ARRAY['relationships']::text[],
    'IE-DUB',
    v_target
  );
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 20),
    pg_temp.test_uuid('71000000-0000-4000-8000', 21),
    ARRAY['economy']::text[],
    'IE-DUB',
    v_target
  );
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('70000000-0000-4000-8000', 20),
    pg_temp.test_uuid('71000000-0000-4000-8000', 22),
    ARRAY['technology']::text[],
    'IE-DUB',
    v_target
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'contributor-equal scoring resists prolific-writing skew (IE and GLOBAL: 95/0/0, not 90/5/5)',
  (
    SELECT
      dimensions_json = '{"consistency":0,"connection":95,"expressed_strain":0,"agency_hopefulness":0}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":90,"high":100},
        "expressed_strain":{"low":0,"high":5},
        "agency_hopefulness":{"low":0,"high":5}
      }'::jsonb
      AND contributor_count_rounded = 20
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'IE'
  )
  AND (
    SELECT
      dimensions_json = '{"consistency":0,"connection":95,"expressed_strain":0,"agency_hopefulness":0}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":90,"high":100},
        "expressed_strain":{"low":0,"high":5},
        "agency_hopefulness":{"low":0,"high":5}
      }'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'GLOBAL'
  )
);

-- ---------------------------------------------------------------------------
-- 5d. Single writing with two distinct canonical topics averages both topics
--     equally: relationships + economy -> 50 / 35 / 15.
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('72000000-0000-4000-8000', i),
      pg_temp.test_uuid('73000000-0000-4000-8000', i),
      ARRAY['relationships', 'economy']::text[],
      'FR-IDF',
      v_target
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'two-topic single writing yields writing-mean 50/35/15 for FR and GLOBAL with expected bands',
  (
    SELECT
      dimensions_json = '{"consistency":0,"connection":50,"expressed_strain":35,"agency_hopefulness":15}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":50,"high":55},
        "expressed_strain":{"low":35,"high":40},
        "agency_hopefulness":{"low":15,"high":20}
      }'::jsonb
      AND contributor_count_rounded = 20
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'FR'
  )
  AND (
    SELECT
      dimensions_json = '{"consistency":0,"connection":50,"expressed_strain":35,"agency_hopefulness":15}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":50,"high":55},
        "expressed_strain":{"low":35,"high":40},
        "agency_hopefulness":{"low":15,"high":20}
      }'::jsonb
      AND contributor_count_rounded = 20
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'GLOBAL'
  )
);

-- ---------------------------------------------------------------------------
-- 5e. Zero-canonical-topic writings contribute the fallback vector to their
--     contributor's mean (empty array and array-of-NULL topic_ids).
--     20 contributors x [relationships writing, zero-topic writing] ->
--     (1 + 1/3)/2 = 66.67 -> connection 65; (0 + 1/3)/2 = 16.67 -> 15/15.
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  v_empty_topics text[];
  i integer;
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('74000000-0000-4000-8000', i),
      pg_temp.test_uuid('75000000-0000-4000-8000', (2 * i) - 1),
      ARRAY['relationships']::text[],
      'NL-AMS',
      v_target
    );

    IF i <= 10 THEN
      v_empty_topics := ARRAY[]::text[];
    ELSE
      v_empty_topics := ARRAY[NULL]::text[];
    END IF;

    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('74000000-0000-4000-8000', i),
      pg_temp.test_uuid('75000000-0000-4000-8000', 2 * i),
      v_empty_topics,
      'NL-AMS',
      v_target
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'empty/NULL topic_ids writes contribute fallback into contributor mean (NL and GLOBAL 65/15/15)',
  (
    SELECT
      dimensions_json = '{"consistency":0,"connection":65,"expressed_strain":15,"agency_hopefulness":15}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":65,"high":70},
        "expressed_strain":{"low":15,"high":20},
        "agency_hopefulness":{"low":15,"high":20}
      }'::jsonb
      AND contributor_count_rounded = 20
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'NL'
  )
  AND (
    SELECT
      dimensions_json = '{"consistency":0,"connection":65,"expressed_strain":15,"agency_hopefulness":15}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":65,"high":70},
        "expressed_strain":{"low":15,"high":20},
        "agency_hopefulness":{"low":15,"high":20}
      }'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'GLOBAL'
  )
);

-- ---------------------------------------------------------------------------
-- 5f. Exact nearest-5 half-away SQL rounding boundary vectors
--     40 contributors per country: m relationships (100) + rest economy (0):
--     m=5 -> 12.5 -> 15; m=15 -> 37.5 -> 40; m=25 -> 62.5 -> 65;
--     m=39 -> 97.5 -> 100. SE also has 5 prior-active contributors ->
--     consistency 5/40 = 12.5 -> 15.
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  v_prior timestamptz := TIMESTAMPTZ '2026-12-16T12:00:00Z';
  i integer;
BEGIN
  FOR i IN 1..40 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('76000000-0000-4000-8000', i),
      pg_temp.test_uuid('77000000-0000-4000-8000', i),
      ARRAY[CASE WHEN i <= 5 THEN 'relationships' ELSE 'economy' END]::text[],
      'SE-AB',
      v_target
    );
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('76200000-0000-4000-8000', i),
      pg_temp.test_uuid('77200000-0000-4000-8000', i),
      ARRAY[CASE WHEN i <= 15 THEN 'relationships' ELSE 'economy' END]::text[],
      'NO-03',
      v_target
    );
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('76400000-0000-4000-8000', i),
      pg_temp.test_uuid('77400000-0000-4000-8000', i),
      ARRAY[CASE WHEN i <= 25 THEN 'relationships' ELSE 'economy' END]::text[],
      'DK-84',
      v_target
    );
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('76600000-0000-4000-8000', i),
      pg_temp.test_uuid('77600000-0000-4000-8000', i),
      ARRAY[CASE WHEN i <= 39 THEN 'relationships' ELSE 'economy' END]::text[],
      'FI-18',
      v_target
    );
  END LOOP;

  FOR i IN 1..5 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('76000000-0000-4000-8000', i),
      pg_temp.test_uuid('79100000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'SE-AB',
      v_prior
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'SQL nearest-5 half-away rounding matches boundary vectors: 12.5->15, 37.5->40, 62.5->65, 97.5->100',
  (
    SELECT
      dimensions_json->>'connection' = '15'
      AND dimensions_json->>'consistency' = '15'
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'SE'
  )
    AND (
      SELECT dimensions_json->>'connection' = '40'
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'NO'
    )
    AND (
      SELECT dimensions_json->>'connection' = '65'
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'DK'
    )
    AND (
      SELECT dimensions_json->>'connection' = '100'
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'FI'
    )
);

-- ---------------------------------------------------------------------------
-- 6. Consistency: prior 3 complete weeks, same region for country, any region
--    for GLOBAL, 4 weeks ago excluded
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z'; -- W52
  v_w51 timestamptz := TIMESTAMPTZ '2026-12-16T12:00:00Z';    -- prior week
  v_w50 timestamptz := TIMESTAMPTZ '2026-12-09T12:00:00Z';    -- 2 weeks prior
  v_w49 timestamptz := TIMESTAMPTZ '2026-12-02T12:00:00Z';    -- 3 weeks prior
  v_w48 timestamptz := TIMESTAMPTZ '2026-11-25T12:00:00Z';    -- 4 weeks prior
  i integer;
BEGIN
  -- 20 target-week contributors in CA-ON.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('30000000-0000-4000-8000', i),
      pg_temp.test_uuid('31000000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'CA-ON',
      v_target
    );
  END LOOP;

  -- 1..10 active in prior week W51 in same region (CA country counts).
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('30000000-0000-4000-8000', i),
      pg_temp.test_uuid('31100000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'CA-ON',
      v_w51
    );
  END LOOP;

  -- 11..12 active 4 weeks ago (W48) in same region -> MUST NOT count.
  FOR i IN 11..12 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('30000000-0000-4000-8000', i),
      pg_temp.test_uuid('31300000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'CA-ON',
      v_w48
    );
  END LOOP;

  -- 13..14 active 2 weeks ago (W50) in another region -> GLOBAL counts, CA does not.
  FOR i IN 13..14 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('30000000-0000-4000-8000', i),
      pg_temp.test_uuid('31200000-0000-4000-8000', i),
      ARRAY['relationships']::text[],
      'GB-LND',
      v_w50
    );
  END LOOP;

  -- 15 active 3 weeks ago (W49) in same region -> counts for both CA and GLOBAL.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('30000000-0000-4000-8000', 15),
    pg_temp.test_uuid('31100000-0000-4000-8000', 15),
    ARRAY['relationships']::text[],
    'CA-ON',
    v_w49
  );

  -- 16 active prior week W51 in another subdivision of the same country
  -- (CA-BC) -> counts for country CA consistency (cross-subdivision country
  -- scope) and GLOBAL.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('30000000-0000-4000-8000', 16),
    pg_temp.test_uuid('31400000-0000-4000-8000', 16),
    ARRAY['relationships']::text[],
    'CA-BC',
    v_w51
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'country consistency counts 12/20 including cross-subdivision CA-BC prior (W51 + W49) = 60, band 40-80',
  (
    SELECT
      dimensions_json->>'consistency' = '60'
      AND confidence_bands_json->'consistency' = '{"low":40,"high":80}'::jsonb
      AND dimensions_json->>'connection' = '100'
      AND confidence_bands_json->'connection' = '{"low":95,"high":100}'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'CA'
  )
);

SELECT pg_temp.assert_true(
  'GLOBAL consistency counts 14/20 (same country + other region) = 70, band 50-90',
  (
    SELECT
      dimensions_json->>'consistency' = '70'
      AND confidence_bands_json->'consistency' = '{"low":50,"high":90}'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'GLOBAL'
  )
);

-- ---------------------------------------------------------------------------
-- 7. Contentious writes excluded and alias/canonical topics merged once
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  -- DE: 19 valid active contributors.
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('40000000-0000-4000-8000', i),
      pg_temp.test_uuid('41000000-0000-4000-8000', i),
      ARRAY['identity']::text[],
      'DE-BE',
      v_target
    );
  END LOOP;

  -- Soft-deleted 20th contributor.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('40000000-0000-4000-8000', 20),
    pg_temp.test_uuid('41000000-0000-4000-8000', 20),
    ARRAY['identity']::text[],
    'DE-BE',
    v_target,
    1,
    1,
    v_target,
    false
  );

  -- Flagged classification 21st contributor.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('40000000-0000-4000-8000', 21),
    pg_temp.test_uuid('41000000-0000-4000-8000', 21),
    ARRAY['identity']::text[],
    'DE-BE',
    v_target,
    1,
    1,
    NULL,
    true
  );

  -- Stale revision classification 22nd contributor (writing rev 2, class rev 1).
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('40000000-0000-4000-8000', 22),
    pg_temp.test_uuid('41000000-0000-4000-8000', 22),
    ARRAY['identity']::text[],
    'DE-BE',
    v_target,
    2,
    1,
    NULL,
    false
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'soft-deleted, flagged, and stale-revision writes excluded: DE and GLOBAL absent at k=19',
  (SELECT count(*) = 0 FROM public.pulse_index_snapshots)
);

DO $$
BEGIN
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('40000000-0000-4000-8000', 23),
    pg_temp.test_uuid('41000000-0000-4000-8000', 23),
    ARRAY['identity']::text[],
    'DE-BE',
    TIMESTAMPTZ '2026-12-23T12:00:00Z'
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  '20 valid active contributors emit DE and GLOBAL rows after excluding contaminants',
  (SELECT count(*) = 2 FROM public.pulse_index_snapshots)
    AND (
      SELECT contributor_count_rounded = 20
      FROM public.pulse_index_snapshots
      WHERE region_code = 'DE'
    )
);

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_target timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  i integer;
BEGIN
  INSERT INTO public.pulse_topics (id, label, active, alias_of, version)
  VALUES
    ('old-index-mh-v2', 'Old Mental Health V2', false, 'mental-health', 3),
    ('old-index-mh-v1', 'Old Mental Health V1', false, 'old-index-mh-v2', 3);

  -- 1..10 under an alias chain.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('50000000-0000-4000-8000', i),
      pg_temp.test_uuid('51000000-0000-4000-8000', i),
      ARRAY['old-index-mh-v1']::text[],
      'CA-ON',
      v_target
    );
  END LOOP;

  -- 11..19 under both an alias and the canonical root in one writing.
  FOR i IN 11..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('50000000-0000-4000-8000', i),
      pg_temp.test_uuid('51000000-0000-4000-8000', i),
      ARRAY['old-index-mh-v2', 'mental-health']::text[],
      'CA-ON',
      v_target
    );
  END LOOP;

  -- Contributor 20 writes twice under two aliases of the same canonical root.
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('50000000-0000-4000-8000', 20),
    pg_temp.test_uuid('51000000-0000-4000-8000', 20),
    ARRAY['old-index-mh-v1']::text[],
    'CA-ON',
    v_target
  );
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('50000000-0000-4000-8000', 20),
    pg_temp.test_uuid('51000000-0000-4000-8000', 21),
    ARRAY['mental-health']::text[],
    'CA-ON',
    v_target
  );
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  '2026-W52',
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'alias chain resolves to canonical topic weights and merged contributors count once (CA k=20)',
  (
    SELECT
      contributor_count_rounded = 20
      AND dimensions_json = '{"consistency":0,"connection":0,"expressed_strain":60,"agency_hopefulness":40}'::jsonb
      AND confidence_bands_json = '{
        "consistency":{"low":0,"high":5},
        "connection":{"low":0,"high":5},
        "expressed_strain":{"low":60,"high":65},
        "agency_hopefulness":{"low":40,"high":45}
      }'::jsonb
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
      AND region_code = 'CA'
  )
);

-- ---------------------------------------------------------------------------
-- 8. Default period picks latest complete week; boundaries; invalid periods
-- ---------------------------------------------------------------------------

SELECT pg_temp.reset_pulse_index_data();

DO $$
DECLARE
  v_w52 timestamptz := TIMESTAMPTZ '2026-12-23T12:00:00Z';
  v_w52_start timestamptz := TIMESTAMPTZ '2026-12-21T00:00:00Z';
  v_w53_start timestamptz := TIMESTAMPTZ '2026-12-28T00:00:00Z';
  v_w51_end timestamptz := TIMESTAMPTZ '2026-12-20T23:59:59Z';
  i integer;
BEGIN
  -- W52: 19 mid-week contributors + 1 exactly at week start (inclusive).
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('60000000-0000-4000-8000', i),
      pg_temp.test_uuid('61000000-0000-4000-8000', i),
      ARRAY['community']::text[],
      'US-CA',
      v_w52
    );
  END LOOP;
  PERFORM pg_temp.seed_writing(
    pg_temp.test_uuid('60000000-0000-4000-8000', 20),
    pg_temp.test_uuid('61000000-0000-4000-8000', 20),
    ARRAY['community']::text[],
    'US-CA',
    v_w52_start
  );

  -- W51 boundary (just before W52 start): must not count in W52.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('64000000-0000-4000-8000', i),
      pg_temp.test_uuid('65000000-0000-4000-8000', i),
      ARRAY['community']::text[],
      'US-CA',
      v_w51_end
    );
  END LOOP;

  -- W53 (exactly at next Monday 00:00 UTC, current partial week): must not count
  -- in W52 and default must not select W53 on 2026-12-30.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.seed_writing(
      pg_temp.test_uuid('62000000-0000-4000-8000', i),
      pg_temp.test_uuid('63000000-0000-4000-8000', i),
      ARRAY['community']::text[],
      'US-CA',
      v_w53_start
    );
  END LOOP;
END;
$$;

SELECT public.compute_pulse_index_snapshot(
  NULL,
  TIMESTAMPTZ '2026-12-30T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'default period selects latest complete week 2026-W52 (excludes current W53 and W51 boundary)',
  (
    SELECT count(*) = 2
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
  )
    AND NOT EXISTS (
      SELECT 1 FROM public.pulse_index_snapshots WHERE period_key = '2026-W53'
    )
    AND (
      SELECT contributor_count_rounded = 20
      FROM public.pulse_index_snapshots
      WHERE period_key = '2026-W52'
        AND region_code = 'US'
    )
);

-- Default at exact week end 2026-12-28T00:00:00Z is also complete W52.
SELECT public.compute_pulse_index_snapshot(
  NULL,
  TIMESTAMPTZ '2026-12-28T00:00:00Z'
);

SELECT pg_temp.assert_true(
  'default period at exact week end still selects W52 and remains idempotent',
  (
    SELECT count(*) = 2
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W52'
  )
);

-- Explicit valid 2026-W53 (53-week ISO year) once complete.
SELECT public.compute_pulse_index_snapshot(
  '2026-W53',
  TIMESTAMPTZ '2027-01-06T12:00:00Z'
);

SELECT pg_temp.assert_true(
  'explicit valid 2026-W53 accepted after week completion and emits 20-contributor rows',
  (
    SELECT count(*) = 2
    FROM public.pulse_index_snapshots
    WHERE period_key = '2026-W53'
      AND contributor_count_rounded = 20
  )
);

SELECT pg_temp.assert_invalid_period_key(
  'rejects malformed period format',
  $$SELECT public.compute_pulse_index_snapshot('2026-53', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects week 00',
  $$SELECT public.compute_pulse_index_snapshot('2026-W00', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects week 54',
  $$SELECT public.compute_pulse_index_snapshot('2026-W54', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects week 53 in 52-week ISO year 2025',
  $$SELECT public.compute_pulse_index_snapshot('2025-W53', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects current incomplete week',
  $$SELECT public.compute_pulse_index_snapshot('2026-W53', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects future week',
  $$SELECT public.compute_pulse_index_snapshot('2027-W01', TIMESTAMPTZ '2026-12-30T12:00:00Z')$$
);
SELECT pg_temp.assert_invalid_period_key(
  'rejects week still incomplete relative to p_now',
  $$SELECT public.compute_pulse_index_snapshot('2026-W52', TIMESTAMPTZ '2026-12-23T12:00:00Z')$$
);

ROLLBACK;

\echo 'PASS: 008_pulse_index.sql'
