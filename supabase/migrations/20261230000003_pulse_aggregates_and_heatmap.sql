-- Social Pulse Core (S8): Canonical topic alias resolver,
-- `refresh_pulse_aggregates()` with residual country rollup (differencing
-- protection), `public_pulse_heatmap` security_barrier view (k >= 20, nearest-5
-- rounding), and guarded hourly `pg_cron` schedule.
--
-- Companion ADRs: 010 (versioned taxonomy + alias), 011 (heatmap privacy
-- thresholds, rounding, and rollup hierarchy).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Cycle-safe canonical topic alias resolver (ADR 010)
-- ---------------------------------------------------------------------------

-- Follows pulse_topics.alias_of chains to the canonical root topic ID.
-- Cycle-safe via visited tracking and a hard depth cap even if the trigger
-- were bypassed.
CREATE OR REPLACE FUNCTION public.pulse_resolve_canonical_topic(p_topic_id text)
RETURNS text
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_current text := p_topic_id;
  v_next text;
  v_visited text[] := ARRAY[]::text[];
BEGIN
  IF p_topic_id IS NULL THEN
    RETURN NULL;
  END IF;

  LOOP
    IF v_current = ANY(v_visited)
       OR COALESCE(array_length(v_visited, 1), 0) >= 100 THEN
      RETURN v_current;
    END IF;

    v_visited := array_append(v_visited, v_current);

    SELECT t.alias_of
      INTO v_next
      FROM public.pulse_topics AS t
     WHERE t.id = v_current;

    EXIT WHEN v_next IS NULL;
    v_current := v_next;
  END LOOP;

  RETURN v_current;
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_resolve_canonical_topic(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.pulse_resolve_canonical_topic(text)
  TO service_role;

-- ---------------------------------------------------------------------------
-- 2. Atomic aggregate recomputation (service_role only; ADR 011)
-- ---------------------------------------------------------------------------

-- Recomputes public.pulse_aggregates atomically within the calling transaction.
--
-- Invariants:
-- - Joins pulse_writings to pulse_classifications on (writing_id, revision) so
--   stale superseded classifications are ignored.
-- - Excludes soft-deleted writings (w.deleted_at IS NOT NULL) and flagged
--   classifications (c.deleted_flag = true).
-- - Resolves retired topic aliases to their canonical root (ADR 010).
-- - Counts distinct contributors (author_id) and distinct writings per
--   (topic_id, region_code, period_key) so prolific authors count once.
-- - Emits rolling windows ('7d', '30d', 'all') and UTC ISO weeks ('IYYY-"W"IW').
-- - Differencing protection: sub-regions with contributor_count >= 20 are
--   emitted at region_level = 'region'. Country rows (region_level = 'country')
--   aggregate ONLY country-only rows plus suppressed sub-regions (< 20), never
--   contributors already emitted at region level.
CREATE OR REPLACE FUNCTION public.refresh_pulse_aggregates(
  p_now timestamptz DEFAULT now()
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := COALESCE(p_now, now());
BEGIN
  DELETE FROM public.pulse_aggregates;

  WITH deduped_base AS (
    SELECT DISTINCT
      w.id AS writing_id,
      w.author_id,
      public.pulse_resolve_canonical_topic(raw_topic.topic_id) AS topic_id,
      c.region_code,
      w.created_at
    FROM public.pulse_writings AS w
    INNER JOIN public.pulse_classifications AS c
      ON c.writing_id = w.id
     AND c.revision = w.revision
    CROSS JOIN LATERAL unnest(c.topic_ids) AS raw_topic(topic_id)
    WHERE w.deleted_at IS NULL
      AND c.deleted_flag = false
      AND raw_topic.topic_id IS NOT NULL
  ),
  expanded_periods AS (
    SELECT topic_id, author_id, writing_id, region_code, 'all'::text AS period_key
      FROM deduped_base
    UNION ALL
    SELECT topic_id, author_id, writing_id, region_code, '30d'::text AS period_key
      FROM deduped_base
     WHERE created_at >= v_now - interval '30 days'
    UNION ALL
    SELECT topic_id, author_id, writing_id, region_code, '7d'::text AS period_key
      FROM deduped_base
     WHERE created_at >= v_now - interval '7 days'
    UNION ALL
    SELECT
      topic_id,
      author_id,
      writing_id,
      region_code,
      to_char(created_at AT TIME ZONE 'UTC', 'IYYY-"W"IW') AS period_key
      FROM deduped_base
  ),
  sub_region_counts AS (
    SELECT
      topic_id,
      region_code,
      period_key,
      count(DISTINCT author_id)::integer AS contributor_count,
      count(DISTINCT writing_id)::integer AS writing_count
    FROM expanded_periods
    WHERE strpos(region_code, '-') > 0
    GROUP BY topic_id, region_code, period_key
  ),
  emitted_regions AS (
    SELECT
      topic_id,
      region_code,
      'region'::text AS region_level,
      period_key,
      contributor_count,
      writing_count
    FROM sub_region_counts
    WHERE contributor_count >= 20
  ),
  residual_country_rows AS (
    SELECT
      ep.topic_id,
      CASE
        WHEN strpos(ep.region_code, '-') > 0 THEN split_part(ep.region_code, '-', 1)
        ELSE ep.region_code
      END AS region_code,
      ep.period_key,
      ep.author_id,
      ep.writing_id
    FROM expanded_periods AS ep
    LEFT JOIN sub_region_counts AS sr
      ON sr.topic_id = ep.topic_id
     AND sr.region_code = ep.region_code
     AND sr.period_key = ep.period_key
    WHERE strpos(ep.region_code, '-') = 0
       OR sr.contributor_count < 20
  ),
  country_counts AS (
    SELECT
      topic_id,
      region_code,
      'country'::text AS region_level,
      period_key,
      count(DISTINCT author_id)::integer AS contributor_count,
      count(DISTINCT writing_id)::integer AS writing_count
    FROM residual_country_rows
    GROUP BY topic_id, region_code, period_key
  )
  INSERT INTO public.pulse_aggregates (
    topic_id,
    region_code,
    region_level,
    period_key,
    contributor_count,
    writing_count,
    updated_at
  )
  SELECT
    topic_id,
    region_code,
    region_level,
    period_key,
    contributor_count,
    writing_count,
    v_now
  FROM emitted_regions
  UNION ALL
  SELECT
    topic_id,
    region_code,
    region_level,
    period_key,
    contributor_count,
    writing_count,
    v_now
  FROM country_counts;
END;
$$;

REVOKE ALL ON FUNCTION public.refresh_pulse_aggregates(timestamptz)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_pulse_aggregates(timestamptz)
  TO service_role;

-- ---------------------------------------------------------------------------
-- 3. Privacy-safe heatmap view (k >= 20, nearest-5 rounding, no raw counts)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE VIEW public.public_pulse_heatmap
WITH (security_barrier = true)
AS
SELECT
  topic_id,
  region_code,
  region_level,
  period_key,
  (((contributor_count + 2) / 5) * 5)::integer AS contributor_count_rounded,
  (((writing_count + 2) / 5) * 5)::integer AS writing_count_rounded,
  updated_at
FROM public.pulse_aggregates
WHERE contributor_count >= 20;

-- Critical (migration 005): revoke inherited Supabase default ALL privileges
-- from PUBLIC, anon, and authenticated before granting SELECT only.
REVOKE ALL ON TABLE public.public_pulse_heatmap
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.public_pulse_heatmap
  TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. Hourly pg_cron refresh (guarded when pg_cron is unavailable locally)
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_extension WHERE extname = 'pg_cron'
  ) THEN
    IF EXISTS (
      SELECT 1 FROM cron.job WHERE jobname = 'refresh-pulse-aggregates-hourly'
    ) THEN
      PERFORM cron.unschedule('refresh-pulse-aggregates-hourly');
    END IF;

    PERFORM cron.schedule(
      'refresh-pulse-aggregates-hourly',
      '0 * * * *',
      $cron$SELECT public.refresh_pulse_aggregates();$cron$
    );
  END IF;
END;
$$;

COMMIT;
