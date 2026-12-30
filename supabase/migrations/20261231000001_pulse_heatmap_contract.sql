-- Spec 004 H1: Freeze the heatmap contract and canonical-topic aggregation.
--
-- 1. Re-creates `public.refresh_pulse_aggregates(timestamptz)` with an explicit
--    canonical-topic grouping step (`pulse_resolve_canonical_topic`) before
--    contributor/writing counting (ADR 010). Semantics, signature, and grants
--    remain identical to migrations 000003/000004 and are now regression-locked
--    by dedicated alias/merge vectors; the safeupdate-friendly
--    `DELETE ... WHERE topic_id IS NOT NULL` and the differencing-safe residual
--    country rollup are preserved verbatim.
-- 2. Adds `public.public_pulse_heatmap_trend` (`security_barrier = true`) for
--    global topic-drill-down trends: distinct contributors per canonical topic
--    x UTC ISO week, k >= 20, nearest-5 rounded counts only, readable solely by
--    `service_role` (Edge Function). `public_pulse_heatmap` is unchanged.
--
-- Companion ADRs: 010 (versioned taxonomy + alias), 011 (heatmap privacy
-- thresholds, rounding, and rollup hierarchy).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Atomic canonical-topic aggregate recomputation (service_role only)
-- ---------------------------------------------------------------------------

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
  -- safeupdate-friendly predicate: clears all rows without an unbounded
  -- DELETE (migration 000004 regression lock).
  DELETE FROM public.pulse_aggregates
  WHERE topic_id IS NOT NULL;

  WITH canonical_topic_rows AS (
    -- Resolve every raw topic ID to its canonical root BEFORE any counting
    -- (ADR 010). DISTINCT collapses a writing that carries both an alias and
    -- its canonical root into a single (writing, author, canonical topic) row,
    -- and lets one contributor writing under multiple retired aliases count
    -- once for the canonical topic.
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
      FROM canonical_topic_rows
    UNION ALL
    SELECT topic_id, author_id, writing_id, region_code, '30d'::text AS period_key
      FROM canonical_topic_rows
     WHERE created_at >= v_now - interval '30 days'
    UNION ALL
    SELECT topic_id, author_id, writing_id, region_code, '7d'::text AS period_key
      FROM canonical_topic_rows
     WHERE created_at >= v_now - interval '7 days'
    UNION ALL
    SELECT
      topic_id,
      author_id,
      writing_id,
      region_code,
      to_char(created_at AT TIME ZONE 'UTC', 'IYYY-"W"IW') AS period_key
      FROM canonical_topic_rows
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
-- 2. Global topic-trend view (service_role only; k >= 20 + nearest-5)
-- ---------------------------------------------------------------------------

-- Global distinct contributors per canonical topic x UTC ISO week.
-- - Same active/non-deleted + matching-revision classification filters as
--   `refresh_pulse_aggregates()`.
-- - Deduplicated per (writing_id, author_id, canonical topic), then counted
--   globally with count(DISTINCT author_id), so a contributor writing in two
--   regions or under both an alias and its canonical root counts once.
-- - Emits only groups with >= 20 distinct contributors and only rounded columns.
-- - The caller (drill-down query) limits results to complete ISO weeks; this
--   view buckets every writing into its UTC ISO week key.
CREATE OR REPLACE VIEW public.public_pulse_heatmap_trend
WITH (security_barrier = true)
AS
WITH canonical_topic_rows AS (
  SELECT DISTINCT
    w.id AS writing_id,
    w.author_id,
    public.pulse_resolve_canonical_topic(raw_topic.topic_id) AS topic_id,
    to_char(w.created_at AT TIME ZONE 'UTC', 'IYYY-"W"IW') AS period_key
  FROM public.pulse_writings AS w
  INNER JOIN public.pulse_classifications AS c
    ON c.writing_id = w.id
   AND c.revision = w.revision
  CROSS JOIN LATERAL unnest(c.topic_ids) AS raw_topic(topic_id)
  WHERE w.deleted_at IS NULL
    AND c.deleted_flag = false
    AND raw_topic.topic_id IS NOT NULL
),
global_week_counts AS (
  SELECT
    topic_id,
    period_key,
    count(DISTINCT author_id)::integer AS contributor_count,
    count(DISTINCT writing_id)::integer AS writing_count
  FROM canonical_topic_rows
  GROUP BY topic_id, period_key
)
SELECT
  topic_id,
  period_key,
  (((contributor_count + 2) / 5) * 5)::integer AS contributor_count_rounded,
  (((writing_count + 2) / 5) * 5)::integer AS writing_count_rounded
FROM global_week_counts
WHERE contributor_count >= 20;

-- Deny-by-default: never grant to PUBLIC, anon, or authenticated; service_role
-- (Edge Function) is the only SELECT-only grantee (default privileges may have
-- granted wider write privileges to service_role, so revoke those too).
REVOKE ALL ON TABLE public.public_pulse_heatmap_trend
  FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT ON TABLE public.public_pulse_heatmap_trend
  TO service_role;

COMMIT;
