-- Spec 004 H7a: Collective Wellbeing Index backend data contract.
--
-- 1. `public.pulse_index_methods`: versioned, read-only method registry seeded
--    with `v1` (contributor-equal composite, topic -> dimension weights,
--    95% contributor-level confidence bands rounded to nearest 5).
-- 2. `public.pulse_index_snapshots`: weekly complete-UTC-ISO-week snapshots for
--    `GLOBAL` and qualifying countries (`k >= 20` distinct contributors).
-- 3. `public.compute_pulse_index_snapshot(p_period_key, p_now)` (service_role
--    only): computes contributor-equal dimension scores, consistency across
--    the prior three complete ISO weeks, 95% CI bands, nearest-5 rounding, and
--    upserts per (period_key, weights_version) with no raw contributor counts.
-- 4. Guarded weekly `pg_cron` schedule (Monday 01:00 UTC) when pg_cron exists.
--
-- Companion ADRs: 010 (versioned taxonomy + alias), 011 (k >= 20 + nearest-5),
-- 016 (authoritative Collective Wellbeing Index method decisions).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.pulse_index_methods (
  version text PRIMARY KEY CHECK (char_length(btrim(version)) > 0),
  dimensions_json jsonb NOT NULL CHECK (
    jsonb_typeof(dimensions_json) = 'object'
    AND dimensions_json ?& ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]
    AND (dimensions_json - ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]) = '{}'::jsonb
  ),
  weights_json jsonb NOT NULL CHECK (jsonb_typeof(weights_json) = 'object'),
  confidence_method text NOT NULL CHECK (char_length(btrim(confidence_method)) > 0),
  rationale text NOT NULL CHECK (char_length(btrim(rationale)) > 0),
  active boolean NOT NULL DEFAULT true,
  published_at timestamptz NOT NULL
);

-- One row per complete UTC ISO week (`YYYY-Www`) x region (`GLOBAL` or country
-- ISO-2 excluding `ZZ`) x published weights version.
CREATE TABLE IF NOT EXISTS public.pulse_index_snapshots (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  period_key text NOT NULL,
  region_code text NOT NULL CHECK (
    region_code = 'GLOBAL'
    OR (region_code ~ '^[A-Z]{2}$' AND region_code <> 'ZZ')
  ),
  dimensions_json jsonb NOT NULL CHECK (
    jsonb_typeof(dimensions_json) = 'object'
    AND dimensions_json ?& ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]
    AND (dimensions_json - ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]) = '{}'::jsonb
    AND dimensions_json @? '$.consistency ? (@ >= 0 && @ <= 100 && (@ % 5) == 0)'
    AND dimensions_json @? '$.connection ? (@ >= 0 && @ <= 100 && (@ % 5) == 0)'
    AND dimensions_json @? '$.expressed_strain ? (@ >= 0 && @ <= 100 && (@ % 5) == 0)'
    AND dimensions_json @? '$.agency_hopefulness ? (@ >= 0 && @ <= 100 && (@ % 5) == 0)'
  ),
  weights_version text NOT NULL REFERENCES public.pulse_index_methods(version),
  weights_json jsonb NOT NULL CHECK (jsonb_typeof(weights_json) = 'object'),
  confidence_bands_json jsonb NOT NULL CHECK (
    jsonb_typeof(confidence_bands_json) = 'object'
    AND confidence_bands_json ?& ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]
    AND (confidence_bands_json - ARRAY[
      'consistency',
      'connection',
      'expressed_strain',
      'agency_hopefulness'
    ]) = '{}'::jsonb
    AND confidence_bands_json @? '$.consistency ? (@.low >= 0 && @.low <= 100 && @.high >= 0 && @.high <= 100 && (@.low % 5) == 0 && (@.high % 5) == 0 && @.high >= @.low + 5)'
    AND confidence_bands_json @? '$.connection ? (@.low >= 0 && @.low <= 100 && @.high >= 0 && @.high <= 100 && (@.low % 5) == 0 && (@.high % 5) == 0 && @.high >= @.low + 5)'
    AND confidence_bands_json @? '$.expressed_strain ? (@.low >= 0 && @.low <= 100 && @.high >= 0 && @.high <= 100 && (@.low % 5) == 0 && (@.high % 5) == 0 && @.high >= @.low + 5)'
    AND confidence_bands_json @? '$.agency_hopefulness ? (@.low >= 0 && @.low <= 100 && @.high >= 0 && @.high <= 100 && (@.low % 5) == 0 && (@.high % 5) == 0 && @.high >= @.low + 5)'
  ),
  contributor_count_rounded integer NOT NULL CHECK (
    contributor_count_rounded >= 20
    AND contributor_count_rounded % 5 = 0
  ),
  published_at timestamptz NOT NULL,
  UNIQUE (period_key, region_code, weights_version)
);

-- ---------------------------------------------------------------------------
-- 2. Immutable server-side validators
-- ---------------------------------------------------------------------------

-- Validates `YYYY-Www` as a real ISO week for that ISO year (e.g. rejects
-- `2025-W53` and `0000-W01`).
CREATE OR REPLACE FUNCTION public.pulse_index_is_valid_period_key(
  p_period_key text
)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_match text[];
  v_year integer;
  v_week integer;
  v_max_week integer;
BEGIN
  IF p_period_key IS NULL THEN
    RETURN false;
  END IF;

  v_match := regexp_match(p_period_key, '^([0-9]{4})-W([0-9]{2})$');
  IF v_match IS NULL THEN
    RETURN false;
  END IF;

  v_year := v_match[1]::integer;
  v_week := v_match[2]::integer;
  IF v_year < 1 OR v_week < 1 THEN
    RETURN false;
  END IF;

  -- December 28 is always in the last ISO week of its ISO year.
  v_max_week := to_char(make_date(v_year, 12, 28), 'IW')::integer;
  RETURN v_week <= v_max_week;
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_index_is_valid_period_key(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pulse_index_is_valid_period_key(text)
  TO service_role;

-- Validates published index weights (ADR 016):
-- - top-level `fallback` and `topics` objects only;
-- - `fallback` has exactly the three topic-driven dimensions;
-- - every fallback/topic vector uses only topic-driven dimension keys, has
--   non-negative numeric values, and sums to 1.0 within 1e-6;
-- - unknown/custom topic IDs are allowed (non-empty keys).
CREATE OR REPLACE FUNCTION public.pulse_index_weights_valid(
  p_weights jsonb
)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_fallback jsonb;
  v_topics jsonb;
  v_vector jsonb;
  v_key text;
  v_value jsonb;
  v_sum numeric;
BEGIN
  IF p_weights IS NULL OR jsonb_typeof(p_weights) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;

  IF NOT (p_weights ? 'fallback') OR NOT (p_weights ? 'topics') THEN
    RETURN false;
  END IF;

  IF (p_weights - ARRAY['fallback', 'topics']) <> '{}'::jsonb THEN
    RETURN false;
  END IF;

  v_fallback := p_weights -> 'fallback';
  v_topics := p_weights -> 'topics';

  IF jsonb_typeof(v_fallback) IS DISTINCT FROM 'object'
     OR jsonb_typeof(v_topics) IS DISTINCT FROM 'object' THEN
    RETURN false;
  END IF;

  IF (SELECT count(*) FROM jsonb_object_keys(v_fallback)) <> 3
     OR NOT (v_fallback ? 'connection')
     OR NOT (v_fallback ? 'expressed_strain')
     OR NOT (v_fallback ? 'agency_hopefulness') THEN
    RETURN false;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM jsonb_object_keys(v_topics) AS k(key)
    WHERE char_length(btrim(k.key)) = 0
  ) THEN
    RETURN false;
  END IF;

  FOR v_vector IN
    SELECT v_fallback AS vector
    UNION ALL
    SELECT t.value
    FROM jsonb_each(v_topics) AS t(key, value)
  LOOP
    IF jsonb_typeof(v_vector) IS DISTINCT FROM 'object' THEN
      RETURN false;
    END IF;
    IF v_vector = '{}'::jsonb THEN
      RETURN false;
    END IF;

    v_sum := 0;
    FOR v_key, v_value IN
      SELECT e.key, e.value
      FROM jsonb_each(v_vector) AS e(key, value)
    LOOP
      IF v_key NOT IN (
        'connection',
        'expressed_strain',
        'agency_hopefulness'
      ) THEN
        RETURN false;
      END IF;
      IF jsonb_typeof(v_value) IS DISTINCT FROM 'number' THEN
        RETURN false;
      END IF;
      IF (v_value #>> '{}')::numeric < 0 THEN
        RETURN false;
      END IF;
      v_sum := v_sum + (v_value #>> '{}')::numeric;
    END LOOP;

    IF abs(v_sum - 1.0) > 0.000001 THEN
      RETURN false;
    END IF;
  END LOOP;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_index_weights_valid(jsonb)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pulse_index_weights_valid(jsonb)
  TO service_role;

-- ---------------------------------------------------------------------------
-- 3. RLS and deny-by-default privileges
-- ---------------------------------------------------------------------------

ALTER TABLE public.pulse_index_methods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_index_snapshots ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE
  public.pulse_index_methods,
  public.pulse_index_snapshots
  FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE
  public.pulse_index_methods,
  public.pulse_index_snapshots
  TO authenticated;

GRANT ALL ON TABLE
  public.pulse_index_methods,
  public.pulse_index_snapshots
  TO service_role;

DROP POLICY IF EXISTS pulse_index_methods_select_authenticated
  ON public.pulse_index_methods;
CREATE POLICY pulse_index_methods_select_authenticated
  ON public.pulse_index_methods FOR SELECT TO authenticated
  USING (true);

DROP POLICY IF EXISTS pulse_index_snapshots_select_authenticated
  ON public.pulse_index_snapshots;
CREATE POLICY pulse_index_snapshots_select_authenticated
  ON public.pulse_index_snapshots FOR SELECT TO authenticated
  USING (true);

-- ---------------------------------------------------------------------------
-- 4. Server-side method/period constraint locks (idempotent re-apply safe)
-- ---------------------------------------------------------------------------

ALTER TABLE public.pulse_index_methods
  DROP CONSTRAINT IF EXISTS pulse_index_methods_weights_valid;
ALTER TABLE public.pulse_index_methods
  ADD CONSTRAINT pulse_index_methods_weights_valid
  CHECK (public.pulse_index_weights_valid(weights_json));

-- Replace both the original inline format check (on upgraded/local tables)
-- and any prior helper-based constraint before adding the immutable ISO-week
-- validity constraint.
ALTER TABLE public.pulse_index_snapshots
  DROP CONSTRAINT IF EXISTS pulse_index_snapshots_period_key_check;
ALTER TABLE public.pulse_index_snapshots
  DROP CONSTRAINT IF EXISTS pulse_index_snapshots_period_key_valid;
ALTER TABLE public.pulse_index_snapshots
  ADD CONSTRAINT pulse_index_snapshots_period_key_valid
  CHECK (public.pulse_index_is_valid_period_key(period_key));

-- ---------------------------------------------------------------------------
-- 5. Seed published method `v1` (idempotent)
-- ---------------------------------------------------------------------------

INSERT INTO public.pulse_index_methods (
  version,
  dimensions_json,
  weights_json,
  confidence_method,
  rationale,
  active,
  published_at
)
VALUES (
  'v1',
  '{
    "consistency": {
      "label": "Consistency",
      "description": "Share of the week''s contributors who also wrote in the same region (any region for GLOBAL) during at least one of the prior three complete ISO weeks."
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
  }'::jsonb,
  '{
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
  }'::jsonb,
  'contributor_mean_95ci_min5',
  'Self-selected sample of app users; not prevalence, diagnosis, or clinical advice. Scores are contributor-equal aggregates over complete UTC ISO weeks, published only for GLOBAL and countries with at least 20 distinct contributors, rounded to the nearest 5, with 95% contributor-level confidence bands.',
  true,
  TIMESTAMPTZ '2026-12-30T00:00:00Z'
)
ON CONFLICT (version) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 6. Weekly snapshot computation (service_role only)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.compute_pulse_index_snapshot(
  p_period_key text DEFAULT NULL,
  p_now timestamptz DEFAULT now()
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := COALESCE(p_now, now());
  v_period_key text;
  v_match text[];
  v_iso_year integer;
  v_iso_week integer;
  v_week_start date;
  v_week_start_ts timestamptz;
  v_week_end_ts timestamptz;
  v_prior_start_ts timestamptz;
  v_weights_version text;
  v_weights_json jsonb;
  v_confidence_method text;
BEGIN
  IF p_period_key IS NULL THEN
    -- Latest complete UTC ISO week relative to p_now: the week containing the
    -- instant one week ago is always complete.
    v_period_key := to_char(
      (v_now AT TIME ZONE 'UTC') - interval '7 days',
      'IYYY-"W"IW'
    );
  ELSE
    v_period_key := p_period_key;
  END IF;

  IF NOT public.pulse_index_is_valid_period_key(v_period_key) THEN
    RAISE EXCEPTION 'invalid_period_key: expected a valid ISO week YYYY-Www (got %)',
      v_period_key
      USING ERRCODE = '22023';
  END IF;

  v_match := regexp_match(v_period_key, '^([0-9]{4})-W([0-9]{2})$');
  v_iso_year := v_match[1]::integer;
  v_iso_week := v_match[2]::integer;

  -- January 4 is always in ISO week 1; its Monday is the week-1 start.
  v_week_start := date_trunc('week', make_date(v_iso_year, 1, 4))::date
    + ((v_iso_week - 1) * 7);
  v_week_start_ts := (v_week_start::timestamp AT TIME ZONE 'UTC');
  v_week_end_ts := ((v_week_start + 7)::timestamp AT TIME ZONE 'UTC');

  IF to_char(v_week_start_ts AT TIME ZONE 'UTC', 'IYYY-"W"IW') <> v_period_key THEN
    RAISE EXCEPTION 'invalid_period_key: %', v_period_key
      USING ERRCODE = '22023';
  END IF;

  -- Reject current, future, and otherwise incomplete weeks.
  IF v_week_end_ts > v_now THEN
    RAISE EXCEPTION
      'invalid_period_key: % is not a complete week at %',
      v_period_key,
      v_now
      USING ERRCODE = '22023';
  END IF;

  v_prior_start_ts := v_week_start_ts - interval '21 days';

  SELECT m.version, m.weights_json, m.confidence_method
    INTO v_weights_version, v_weights_json, v_confidence_method
    FROM public.pulse_index_methods AS m
   WHERE m.active
   ORDER BY m.published_at DESC, m.version DESC
   LIMIT 1;

  IF v_weights_version IS NULL THEN
    RAISE EXCEPTION 'No active pulse_index_methods row available.'
      USING ERRCODE = 'P0001';
  END IF;

  IF v_confidence_method IS DISTINCT FROM 'contributor_mean_95ci_min5' THEN
    RAISE EXCEPTION
      'Unsupported pulse_index_methods.confidence_method "%" for method %',
      v_confidence_method,
      v_weights_version
      USING ERRCODE = '22023';
  END IF;

  IF NOT public.pulse_index_weights_valid(v_weights_json) THEN
    RAISE EXCEPTION
      'Invalid pulse_index_methods.weights_json for method %',
      v_weights_version
      USING ERRCODE = '22023';
  END IF;

  -- safeupdate-friendly idempotent replace for this (period, weights version).
  DELETE FROM public.pulse_index_snapshots
   WHERE period_key = v_period_key
     AND weights_version = v_weights_version;

  WITH active_writings AS (
    SELECT
      w.id AS writing_id,
      w.author_id,
      w.created_at,
      split_part(c.region_code, '-', 1) AS country_code,
      c.topic_ids
    FROM public.pulse_writings AS w
    INNER JOIN public.pulse_classifications AS c
      ON c.writing_id = w.id
     AND c.revision = w.revision
    WHERE w.deleted_at IS NULL
      AND c.deleted_flag = false
      AND w.created_at >= v_prior_start_ts
      AND w.created_at < v_week_end_ts
  ),
  target_writings AS (
    SELECT writing_id, author_id, country_code, topic_ids
    FROM active_writings
    WHERE created_at >= v_week_start_ts
      AND created_at < v_week_end_ts
  ),
  prior_writings AS (
    SELECT author_id, country_code
    FROM active_writings
    WHERE created_at >= v_prior_start_ts
      AND created_at < v_week_start_ts
  ),
  scope_members AS (
    -- GLOBAL includes every contributor regardless of region; country scopes
    -- exclude unknown (`ZZ`) and malformed codes.
    SELECT 'GLOBAL'::text AS region_code, tw.author_id
      FROM target_writings AS tw
    UNION
    SELECT tw.country_code AS region_code, tw.author_id
      FROM target_writings AS tw
     WHERE tw.country_code ~ '^[A-Z]{2}$'
       AND tw.country_code <> 'ZZ'
  ),
  qualifying_scopes AS (
    SELECT sm.region_code, count(*)::integer AS contributor_count
      FROM scope_members AS sm
     GROUP BY sm.region_code
    HAVING count(*) >= 20
  ),
  prior_scope_members AS (
    SELECT 'GLOBAL'::text AS region_code, pw.author_id
      FROM prior_writings AS pw
    UNION
    SELECT pw.country_code AS region_code, pw.author_id
      FROM prior_writings AS pw
     WHERE pw.country_code ~ '^[A-Z]{2}$'
       AND pw.country_code <> 'ZZ'
  ),
  consistency_contributor_scores AS (
    SELECT
      sm.region_code,
      sm.author_id,
      CASE WHEN pm.author_id IS NULL THEN 0.0 ELSE 100.0 END AS score
    FROM scope_members AS sm
    INNER JOIN qualifying_scopes AS qs
      ON qs.region_code = sm.region_code
    LEFT JOIN prior_scope_members AS pm
      ON pm.region_code = sm.region_code
     AND pm.author_id = sm.author_id
  ),
  consistency_stats AS (
    SELECT
      ccs.region_code,
      avg(ccs.score) AS mean_score,
      coalesce(stddev_samp(ccs.score), 0.0) AS sd_score
    FROM consistency_contributor_scores AS ccs
    GROUP BY ccs.region_code
  ),
  writing_canonical_topics AS (
    -- Canonical topics resolved before scoring; DISTINCT dedupes aliases that
    -- resolve to the same canonical root within one writing (ADR 010).
    SELECT DISTINCT
      tw.writing_id,
      tw.author_id,
      tw.country_code,
      resolved.topic_id
    FROM target_writings AS tw
    CROSS JOIN LATERAL unnest(
      COALESCE(tw.topic_ids, ARRAY[]::text[])
    ) AS raw(topic_id)
    CROSS JOIN LATERAL (
      SELECT public.pulse_resolve_canonical_topic(raw.topic_id) AS topic_id
    ) AS resolved
    WHERE raw.topic_id IS NOT NULL
      AND resolved.topic_id IS NOT NULL
  ),
  writing_topic_weights AS (
    SELECT
      wct.writing_id,
      wct.author_id,
      wct.country_code,
      coalesce(
        v_weights_json -> 'topics' -> wct.topic_id,
        v_weights_json -> 'fallback'
      ) AS weight_vector
    FROM writing_canonical_topics AS wct
  ),
  writing_topic_aggregates AS (
    SELECT
      wtw.writing_id,
      wtw.author_id,
      wtw.country_code,
      count(*)::double precision AS topic_count,
      sum(
        coalesce((wtw.weight_vector ->> 'connection')::double precision, 0.0)
      ) AS connection_sum,
      sum(
        coalesce(
          (wtw.weight_vector ->> 'expressed_strain')::double precision,
          0.0
        )
      ) AS strain_sum,
      sum(
        coalesce(
          (wtw.weight_vector ->> 'agency_hopefulness')::double precision,
          0.0
        )
      ) AS agency_sum
    FROM writing_topic_weights AS wtw
    GROUP BY wtw.writing_id, wtw.author_id, wtw.country_code
  ),
  method_fallback AS (
    SELECT
      coalesce(
        (v_weights_json -> 'fallback' ->> 'connection')::double precision,
        0.0
      ) AS connection,
      coalesce(
        (v_weights_json -> 'fallback' ->> 'expressed_strain')::double precision,
        0.0
      ) AS expressed_strain,
      coalesce(
        (v_weights_json -> 'fallback' ->> 'agency_hopefulness')::double precision,
        0.0
      ) AS agency_hopefulness
  ),
  writing_vectors AS (
    -- Mean of the writing's canonical-topic weight vectors (equal topic
    -- weighting within a writing). A writing with zero canonical topics
    -- (NULL/empty `topic_ids`, or only NULL entries) contributes the method's
    -- equal-split fallback vector rather than being dropped or zeroed.
    SELECT
      tw.writing_id,
      tw.author_id,
      tw.country_code,
      CASE
        WHEN coalesce(wta.topic_count, 0) > 0
          THEN wta.connection_sum / wta.topic_count
        ELSE mf.connection
      END AS connection_vector,
      CASE
        WHEN coalesce(wta.topic_count, 0) > 0
          THEN wta.strain_sum / wta.topic_count
        ELSE mf.expressed_strain
      END AS strain_vector,
      CASE
        WHEN coalesce(wta.topic_count, 0) > 0
          THEN wta.agency_sum / wta.topic_count
        ELSE mf.agency_hopefulness
      END AS agency_vector
    FROM target_writings AS tw
    CROSS JOIN method_fallback AS mf
    LEFT JOIN writing_topic_aggregates AS wta
      ON wta.writing_id = tw.writing_id
     AND wta.author_id = tw.author_id
     AND wta.country_code = tw.country_code
  ),
  scope_writing_vectors AS (
    SELECT
      'GLOBAL'::text AS region_code,
      wv.writing_id,
      wv.author_id,
      wv.connection_vector,
      wv.strain_vector,
      wv.agency_vector
    FROM writing_vectors AS wv
    UNION ALL
    SELECT
      wv.country_code AS region_code,
      wv.writing_id,
      wv.author_id,
      wv.connection_vector,
      wv.strain_vector,
      wv.agency_vector
    FROM writing_vectors AS wv
    WHERE wv.country_code ~ '^[A-Z]{2}$'
      AND wv.country_code <> 'ZZ'
  ),
  contributor_vectors AS (
    -- Contributor-equal: each contributor's vector is the mean of their
    -- qualifying target-week writings (each writing already carries either
    -- its topic-mean vector or the fallback vector).
    SELECT
      swv.region_code,
      swv.author_id,
      avg(swv.connection_vector) AS connection_vector,
      avg(swv.strain_vector) AS strain_vector,
      avg(swv.agency_vector) AS agency_vector
    FROM scope_writing_vectors AS swv
    INNER JOIN qualifying_scopes AS qs
      ON qs.region_code = swv.region_code
    GROUP BY swv.region_code, swv.author_id
  ),
  contributor_dimension_scores AS (
    SELECT
      sm.region_code,
      sm.author_id,
      coalesce(cv.connection_vector, 0.0) * 100.0 AS connection_score,
      coalesce(cv.strain_vector, 0.0) * 100.0 AS expressed_strain_score,
      coalesce(cv.agency_vector, 0.0) * 100.0 AS agency_hopefulness_score
    FROM scope_members AS sm
    INNER JOIN qualifying_scopes AS qs
      ON qs.region_code = sm.region_code
    LEFT JOIN contributor_vectors AS cv
      ON cv.region_code = sm.region_code
     AND cv.author_id = sm.author_id
  ),
  dimension_stats AS (
    SELECT
      cds.region_code,
      avg(cds.connection_score) AS connection_mean,
      coalesce(stddev_samp(cds.connection_score), 0.0) AS connection_sd,
      avg(cds.expressed_strain_score) AS strain_mean,
      coalesce(stddev_samp(cds.expressed_strain_score), 0.0) AS strain_sd,
      avg(cds.agency_hopefulness_score) AS agency_mean,
      coalesce(stddev_samp(cds.agency_hopefulness_score), 0.0) AS agency_sd
    FROM contributor_dimension_scores AS cds
    GROUP BY cds.region_code
  ),
  raw_bands AS (
    SELECT
      qs.region_code,
      qs.contributor_count,
      cs.mean_score AS consistency_mean,
      cs.sd_score AS consistency_sd,
      ds.connection_mean,
      ds.connection_sd,
      ds.strain_mean,
      ds.strain_sd,
      ds.agency_mean,
      ds.agency_sd,
      least(100.0, greatest(0.0,
        cs.mean_score - 1.96 * cs.sd_score / sqrt(qs.contributor_count)
      )) AS consistency_low_raw,
      least(100.0, greatest(0.0,
        cs.mean_score + 1.96 * cs.sd_score / sqrt(qs.contributor_count)
      )) AS consistency_high_raw,
      least(100.0, greatest(0.0,
        ds.connection_mean - 1.96 * ds.connection_sd / sqrt(qs.contributor_count)
      )) AS connection_low_raw,
      least(100.0, greatest(0.0,
        ds.connection_mean + 1.96 * ds.connection_sd / sqrt(qs.contributor_count)
      )) AS connection_high_raw,
      least(100.0, greatest(0.0,
        ds.strain_mean - 1.96 * ds.strain_sd / sqrt(qs.contributor_count)
      )) AS strain_low_raw,
      least(100.0, greatest(0.0,
        ds.strain_mean + 1.96 * ds.strain_sd / sqrt(qs.contributor_count)
      )) AS strain_high_raw,
      least(100.0, greatest(0.0,
        ds.agency_mean - 1.96 * ds.agency_sd / sqrt(qs.contributor_count)
      )) AS agency_low_raw,
      least(100.0, greatest(0.0,
        ds.agency_mean + 1.96 * ds.agency_sd / sqrt(qs.contributor_count)
      )) AS agency_high_raw
    FROM qualifying_scopes AS qs
    INNER JOIN consistency_stats AS cs
      ON cs.region_code = qs.region_code
    INNER JOIN dimension_stats AS ds
      ON ds.region_code = qs.region_code
  ),
  rounded AS (
    SELECT
      rb.region_code,
      rb.contributor_count,
      least(100, greatest(0,
        (round((least(100.0, greatest(0.0, rb.consistency_mean)) / 5.0)::numeric) * 5)::integer
      )) AS consistency_score,
      least(100, greatest(0,
        (round((least(100.0, greatest(0.0, rb.connection_mean)) / 5.0)::numeric) * 5)::integer
      )) AS connection_score,
      least(100, greatest(0,
        (round((least(100.0, greatest(0.0, rb.strain_mean)) / 5.0)::numeric) * 5)::integer
      )) AS strain_score,
      least(100, greatest(0,
        (round((least(100.0, greatest(0.0, rb.agency_mean)) / 5.0)::numeric) * 5)::integer
      )) AS agency_score,
      (round((rb.consistency_low_raw / 5.0)::numeric) * 5)::integer AS consistency_low_r,
      (round((rb.consistency_high_raw / 5.0)::numeric) * 5)::integer AS consistency_high_r,
      (round((rb.connection_low_raw / 5.0)::numeric) * 5)::integer AS connection_low_r,
      (round((rb.connection_high_raw / 5.0)::numeric) * 5)::integer AS connection_high_r,
      (round((rb.strain_low_raw / 5.0)::numeric) * 5)::integer AS strain_low_r,
      (round((rb.strain_high_raw / 5.0)::numeric) * 5)::integer AS strain_high_r,
      (round((rb.agency_low_raw / 5.0)::numeric) * 5)::integer AS agency_low_r,
      (round((rb.agency_high_raw / 5.0)::numeric) * 5)::integer AS agency_high_r
    FROM raw_bands AS rb
  ),
  min_width_bands AS (
    -- Rounded endpoints are multiples of 5, so a width below 5 is exactly 0.
    -- Expand the high endpoint first, then the low endpoint within [0, 100].
    SELECT
      r.region_code,
      r.contributor_count,
      r.consistency_score,
      r.connection_score,
      r.strain_score,
      r.agency_score,
      CASE
        WHEN r.consistency_high_r - r.consistency_low_r >= 5 THEN r.consistency_low_r
        WHEN r.consistency_high_r < 100 THEN r.consistency_low_r
        ELSE r.consistency_low_r - 5
      END AS consistency_low,
      CASE
        WHEN r.consistency_high_r - r.consistency_low_r >= 5 THEN r.consistency_high_r
        WHEN r.consistency_high_r < 100 THEN r.consistency_high_r + 5
        ELSE r.consistency_high_r
      END AS consistency_high,
      CASE
        WHEN r.connection_high_r - r.connection_low_r >= 5 THEN r.connection_low_r
        WHEN r.connection_high_r < 100 THEN r.connection_low_r
        ELSE r.connection_low_r - 5
      END AS connection_low,
      CASE
        WHEN r.connection_high_r - r.connection_low_r >= 5 THEN r.connection_high_r
        WHEN r.connection_high_r < 100 THEN r.connection_high_r + 5
        ELSE r.connection_high_r
      END AS connection_high,
      CASE
        WHEN r.strain_high_r - r.strain_low_r >= 5 THEN r.strain_low_r
        WHEN r.strain_high_r < 100 THEN r.strain_low_r
        ELSE r.strain_low_r - 5
      END AS strain_low,
      CASE
        WHEN r.strain_high_r - r.strain_low_r >= 5 THEN r.strain_high_r
        WHEN r.strain_high_r < 100 THEN r.strain_high_r + 5
        ELSE r.strain_high_r
      END AS strain_high,
      CASE
        WHEN r.agency_high_r - r.agency_low_r >= 5 THEN r.agency_low_r
        WHEN r.agency_high_r < 100 THEN r.agency_low_r
        ELSE r.agency_low_r - 5
      END AS agency_low,
      CASE
        WHEN r.agency_high_r - r.agency_low_r >= 5 THEN r.agency_high_r
        WHEN r.agency_high_r < 100 THEN r.agency_high_r + 5
        ELSE r.agency_high_r
      END AS agency_high
    FROM rounded AS r
  )
  INSERT INTO public.pulse_index_snapshots (
    period_key,
    region_code,
    dimensions_json,
    weights_version,
    weights_json,
    confidence_bands_json,
    contributor_count_rounded,
    published_at
  )
  SELECT
    v_period_key,
    mwb.region_code,
    jsonb_build_object(
      'consistency', mwb.consistency_score,
      'connection', mwb.connection_score,
      'expressed_strain', mwb.strain_score,
      'agency_hopefulness', mwb.agency_score
    ),
    v_weights_version,
    v_weights_json,
    jsonb_build_object(
      'consistency', jsonb_build_object('low', mwb.consistency_low, 'high', mwb.consistency_high),
      'connection', jsonb_build_object('low', mwb.connection_low, 'high', mwb.connection_high),
      'expressed_strain', jsonb_build_object('low', mwb.strain_low, 'high', mwb.strain_high),
      'agency_hopefulness', jsonb_build_object('low', mwb.agency_low, 'high', mwb.agency_high)
    ),
    (((mwb.contributor_count + 2) / 5) * 5)::integer,
    v_now
  FROM min_width_bands AS mwb;
END;
$$;

REVOKE ALL ON FUNCTION public.compute_pulse_index_snapshot(text, timestamptz)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.compute_pulse_index_snapshot(text, timestamptz)
  TO service_role;

-- ---------------------------------------------------------------------------
-- 5. Guarded weekly pg_cron schedule (Monday 01:00 UTC)
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_extension WHERE extname = 'pg_cron'
  ) THEN
    IF EXISTS (
      SELECT 1 FROM cron.job
      WHERE jobname = 'compute-pulse-index-snapshot-weekly'
    ) THEN
      PERFORM cron.unschedule('compute-pulse-index-snapshot-weekly');
    END IF;

    PERFORM cron.schedule(
      'compute-pulse-index-snapshot-weekly',
      '0 1 * * 1',
      $cron$SELECT public.compute_pulse_index_snapshot();$cron$
    );
  END IF;
END;
$$;

COMMIT;
