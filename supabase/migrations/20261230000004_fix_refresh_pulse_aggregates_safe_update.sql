-- Fix `public.refresh_pulse_aggregates()` so PostgREST `service_role` RPC calls
-- work under Supabase's `safeupdate` session guard (`authenticator` role has
-- `session_preload_libraries = supautils, safeupdate`). safeupdate rejects an
-- unbounded `DELETE` without a WHERE clause. All rows in `pulse_aggregates`
-- still need clearing on each refresh, so use an always-true predicate on the
-- NOT NULL primary-key column.
--
-- Behaviour, grants, and signature are unchanged from migration 000003.

BEGIN;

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
  DELETE FROM public.pulse_aggregates
  WHERE topic_id IS NOT NULL;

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

COMMIT;
