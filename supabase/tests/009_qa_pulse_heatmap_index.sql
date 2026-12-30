-- Independent black-box SQL/RLS suite for Spec 004
-- (Social Pulse global heatmap, topic trends, Collective Wellbeing Index).
--
-- Sources: spec 004, ADRs 010/011/016, and the frozen public fixtures:
--   test/fixtures/pulse_suppression_vectors.json
--   test/fixtures/pulse_heatmap_response_vectors.json
--   test/fixtures/pulse_index_vectors.json
--
-- Every scenario runs inside its own transaction and ends with ROLLBACK so no
-- demo/seed data is reset or persisted. Fixed UTC clock: 2026-12-30T12:00:00Z
-- (latest complete ISO week 2026-W52, matching the fixtures).

CREATE OR REPLACE FUNCTION pg_temp.qa_assert(p_cond boolean, p_msg text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'QA ASSERTION FAILED: %', p_msg;
  END IF;
END $$;

CREATE OR REPLACE FUNCTION pg_temp.qa_reset_pulse()
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  DELETE FROM public.pulse_index_snapshots;
  DELETE FROM public.pulse_aggregates;
  DELETE FROM public.pulse_classifications;
  DELETE FROM public.pulse_writings;
END $$;

CREATE OR REPLACE FUNCTION pg_temp.qa_seed_writing(
  p_author text,
  p_wid text,
  p_topics text[],
  p_region text,
  p_week_key date,
  p_created timestamptz
) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO auth.users(id) VALUES (md5(p_author)::uuid)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.pulse_writings(
    id, author_id, body_ciphertext, body_nonce, week_key, revision,
    created_at, updated_at
  ) VALUES (
    md5(p_wid)::uuid, md5(p_author)::uuid, 'qa-cipher', 'qa-nonce',
    p_week_key, 1, p_created, p_created
  ) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.pulse_classifications(
    writing_id, revision, topic_ids, region_code, classified_at, deleted_flag
  ) VALUES (
    md5(p_wid)::uuid, 1, p_topics, p_region, p_created, false
  );
END $$;

-- Creates a two-hop alias chain: <prefix>-v1 -> <prefix>-v2 -> rest-balance.
CREATE OR REPLACE FUNCTION pg_temp.qa_seed_alias_chain(p_prefix text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  INSERT INTO public.pulse_topics(
    id, label, description, active, alias_of, version, updated_at
  ) VALUES (
    p_prefix || '-v2', 'QA Alias V2', 'QA alias row', false,
    'rest-balance', 1, now()
  ) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.pulse_topics(
    id, label, description, active, alias_of, version, updated_at
  ) VALUES (
    p_prefix || '-v1', 'QA Alias V1', 'QA alias row', false,
    p_prefix || '-v2', 1, now()
  ) ON CONFLICT (id) DO NOTHING;
END $$;

-- ===========================================================================
-- Scenario A: heatmap view suppression, rounding, rollup, alias merge,
-- global trend distinct contributors, privacy-column/security grants.
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();
SELECT pg_temp.qa_seed_alias_chain('qa-rest');

DO $$
DECLARE
  i int;
  a text;
  w text;
  ts timestamptz := TIMESTAMPTZ '2026-12-29 12:00:00+00';
  wk date := DATE '2026-12-28';
BEGIN
  -- k=19 distinct contributors with 50 writings -> suppressed (not 20 writings).
  FOR i IN 1..50 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-tech-author-' || (((i - 1) % 19) + 1),
      'qa-tech-writing-' || i,
      ARRAY['technology'],
      'US-CA',
      wk,
      ts
    );
  END LOOP;

  -- k=20 region cell emitted.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-gb-author-' || i,
      'qa-gb-writing-' || i,
      ARRAY['community'],
      'GB-LND',
      wk,
      ts
    );
  END LOOP;

  -- k=23 region cell -> nearest-5 rounding to 25.
  FOR i IN 1..23 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-climate-author-' || i,
      'qa-climate-writing-' || i,
      ARRAY['climate'],
      'IN-MH',
      wk,
      ts
    );
  END LOOP;

  -- Emitted IN-MH economy cell (20) must not join the residual IN remainder.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-in-mh-econ-author-' || i,
      'qa-in-mh-econ-writing-' || i,
      ARRAY['economy'],
      'IN-MH',
      wk,
      ts
    );
  END LOOP;
  -- Suppressed IN-KA (12) + IN-DL (10) roll into IN country remainder (22 -> 20).
  FOR i IN 1..12 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-in-ka-econ-author-' || i,
      'qa-in-ka-econ-writing-' || i,
      ARRAY['economy'],
      'IN-KA',
      wk,
      ts
    );
  END LOOP;
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-in-dl-econ-author-' || i,
      'qa-in-dl-econ-writing-' || i,
      ARRAY['economy'],
      'IN-DL',
      wk,
      ts
    );
  END LOOP;

  -- Alias merge: 10 canonical + 10 alias writers (split over two alias hops)
  -- plus one writing tagged with both alias and canonical = 20 distinct
  -- contributors / 21 writings in CA-ON. Without canonical resolution neither
  -- the canonical nor alias topic reaches k=20 and no row is emitted.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-alias-author-' || i,
      'qa-alias-writing-c-' || i,
      ARRAY['rest-balance'],
      'CA-ON',
      wk,
      ts
    );
  END LOOP;
  FOR i IN 11..15 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-alias-author-' || i,
      'qa-alias-writing-a1-' || i,
      ARRAY['qa-rest-v1'],
      'CA-ON',
      wk,
      ts
    );
  END LOOP;
  FOR i IN 16..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-alias-author-' || i,
      'qa-alias-writing-a2-' || i,
      ARRAY['qa-rest-v2'],
      'CA-ON',
      wk,
      ts
    );
  END LOOP;
  PERFORM pg_temp.qa_seed_writing(
    'qa-alias-author-1',
    'qa-alias-writing-both',
    ARRAY['qa-rest-v1', 'rest-balance'],
    'CA-ON',
    wk,
    ts
  );

  -- Global trend fixture scenario: 15 US-CA + 15 US-NY with 10 shared
  -- contributors = 20 distinct global contributors, 30 writings (2026-W52).
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-health-overlap-' || i,
      'qa-health-ca-overlap-' || i,
      ARRAY['health'],
      'US-CA',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
    PERFORM pg_temp.qa_seed_writing(
      'qa-health-overlap-' || i,
      'qa-health-ny-overlap-' || i,
      ARRAY['health'],
      'US-NY',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
  END LOOP;
  FOR i in 1..5 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-health-ca-only-' || i,
      'qa-health-ca-only-writing-' || i,
      ARRAY['health'],
      'US-CA',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
    PERFORM pg_temp.qa_seed_writing(
      'qa-health-ny-only-' || i,
      'qa-health-ny-only-writing-' || i,
      ARRAY['health'],
      'US-NY',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
  END LOOP;
END $$;

SELECT public.refresh_pulse_aggregates(TIMESTAMPTZ '2026-12-30 12:00:00+00');

DO $$
DECLARE
  n int;
  r record;
BEGIN
  -- k=19 / 50 writings suppressed in region and country remainder.
  SELECT count(*) INTO n FROM public.public_pulse_heatmap
  WHERE topic_id = 'technology' AND period_key = '7d'
    AND region_code IN ('US-CA', 'US');
  PERFORM pg_temp.qa_assert(n = 0,
    '19 distinct contributors with 50 writings must emit no region or country row');

  -- k=20 emitted.
  SELECT * INTO r FROM public.public_pulse_heatmap
  WHERE topic_id = 'community' AND region_code = 'GB-LND' AND period_key = '7d';
  PERFORM pg_temp.qa_assert(FOUND, 'k=20 region cell must be emitted');
  PERFORM pg_temp.qa_assert(r.region_level = 'region', 'GB-LND must be region level');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, 'GB-LND contributors 20');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 20, 'GB-LND writings 20');

  -- k=23 -> 25 nearest-5 rounding.
  SELECT * INTO r FROM public.public_pulse_heatmap
  WHERE topic_id = 'climate' AND region_code = 'IN-MH' AND period_key = '7d';
  PERFORM pg_temp.qa_assert(FOUND, 'k=23 region cell must be emitted');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 25, '23 contributors round to 25');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 25, '23 writings round to 25');

  -- Residual country rollup excludes the emitted region.
  SELECT * INTO r FROM public.public_pulse_heatmap
  WHERE topic_id = 'economy' AND region_code = 'IN' AND period_key = '7d';
  PERFORM pg_temp.qa_assert(FOUND, 'IN country remainder (12 + 10 = 22) must be emitted');
  PERFORM pg_temp.qa_assert(r.region_level = 'country', 'IN remainder must be country level');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, '22 contributors round to 20');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 20, '22 writings round to 20');

  SELECT count(*) INTO n FROM public.public_pulse_heatmap
  WHERE topic_id = 'economy' AND period_key = '7d' AND region_code = 'IN-MH';
  PERFORM pg_temp.qa_assert(n = 1, 'emitted IN-MH economy cell present alongside remainder');
  SELECT count(*) INTO n FROM public.public_pulse_heatmap
  WHERE topic_id = 'economy' AND period_key = '7d' AND region_code IN ('IN-KA', 'IN-DL');
  PERFORM pg_temp.qa_assert(n = 0, 'sub-threshold IN-KA/IN-DL cells must be absent');
  SELECT count(*) INTO n FROM public.public_pulse_heatmap
  WHERE topic_id = 'economy' AND period_key = '7d' AND region_code LIKE 'IN%';
  PERFORM pg_temp.qa_assert(n = 2, 'IN economy has only region + remainder rows');

  -- Alias chain resolves to canonical rest-balance and counts once.
  SELECT * INTO r FROM public.public_pulse_heatmap
  WHERE topic_id = 'rest-balance' AND region_code = 'CA-ON' AND period_key = '7d';
  PERFORM pg_temp.qa_assert(FOUND, 'merged alias contributors must emit canonical row');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, 'merged alias contributors count once (20)');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 20, '21 merged writings round to 20');
  SELECT count(*) INTO n FROM public.public_pulse_heatmap
  WHERE topic_id IN ('qa-rest-v1', 'qa-rest-v2') AND period_key = '7d';
  PERFORM pg_temp.qa_assert(n = 0, 'alias topic IDs must not surface as separate rows');

  -- Global trend counts distinct contributors across two regions once.
  SELECT * INTO r FROM public.public_pulse_heatmap_trend
  WHERE topic_id = 'health' AND period_key = '2026-W52';
  PERFORM pg_temp.qa_assert(FOUND, 'global trend row for health 2026-W52 must exist');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, '20 distinct global contributors (not 30)');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 30, '30 global writings round to 30');

  -- Trend view applies the same k>=20 threshold and nearest-5 rounding.
  SELECT count(*) INTO n FROM public.public_pulse_heatmap_trend
  WHERE topic_id = 'technology' AND period_key = '2026-W53';
  PERFORM pg_temp.qa_assert(n = 0, 'k=19 topic trend week must be suppressed');
  SELECT * INTO r FROM public.public_pulse_heatmap_trend
  WHERE topic_id = 'climate' AND period_key = '2026-W53';
  PERFORM pg_temp.qa_assert(FOUND, 'k=23 climate trend week must be emitted');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 25, 'trend 23 contributors round to 25');
  PERFORM pg_temp.qa_assert(r.writing_count_rounded = 25, 'trend 23 writings round to 25');

  -- No raw count columns exposed by either view.
  SELECT count(*) INTO n FROM information_schema.columns
  WHERE table_schema = 'public'
    AND table_name IN ('public_pulse_heatmap', 'public_pulse_heatmap_trend')
    AND column_name IN ('contributor_count', 'writing_count');
  PERFORM pg_temp.qa_assert(n = 0, 'views must not expose raw contributor_count/writing_count');

  SELECT count(*) INTO n FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'public_pulse_heatmap'
    AND column_name IN ('contributor_count_rounded', 'writing_count_rounded');
  PERFORM pg_temp.qa_assert(n = 2, 'rounded count columns must exist on heatmap view');

  -- security_barrier view option.
  SELECT count(*) INTO n FROM pg_class
  WHERE relnamespace = 'public'::regnamespace
    AND relname IN ('public_pulse_heatmap', 'public_pulse_heatmap_trend')
    AND coalesce(array_to_string(reloptions, ','), '') LIKE '%security_barrier=true%';
  PERFORM pg_temp.qa_assert(n = 2, 'both heatmap views must be security_barrier');
END $$;

-- Grant / RLS assertions for views, index tables, and RPC execute privileges.
DO $$
DECLARE
  n int;
  t text;
  svc_ok boolean;
  anon_ok boolean;
  auth_ok boolean;
BEGIN
  -- Heatmap view: authenticated SELECT only; anon denied.
  PERFORM pg_temp.qa_assert(
    has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'SELECT'),
    'authenticated may SELECT public_pulse_heatmap');
  PERFORM pg_temp.qa_assert(
    NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap', 'DELETE'),
    'authenticated must not write public_pulse_heatmap');
  PERFORM pg_temp.qa_assert(
    NOT has_table_privilege('anon', 'public.public_pulse_heatmap', 'SELECT')
    AND NOT has_table_privilege('anon', 'public.public_pulse_heatmap', 'INSERT')
    AND NOT has_table_privilege('anon', 'public.public_pulse_heatmap', 'UPDATE')
    AND NOT has_table_privilege('anon', 'public.public_pulse_heatmap', 'DELETE'),
    'anon must have zero privileges on public_pulse_heatmap');

  -- Trend view: service_role SELECT only.
  PERFORM pg_temp.qa_assert(
    has_table_privilege('service_role', 'public.public_pulse_heatmap_trend', 'SELECT'),
    'service_role may SELECT public_pulse_heatmap_trend');
  PERFORM pg_temp.qa_assert(
    NOT has_table_privilege('authenticated', 'public.public_pulse_heatmap_trend', 'SELECT'),
    'authenticated must not SELECT public_pulse_heatmap_trend');
  PERFORM pg_temp.qa_assert(
    NOT has_table_privilege('anon', 'public.public_pulse_heatmap_trend', 'SELECT'),
    'anon must not SELECT public_pulse_heatmap_trend');

  -- Index tables: RLS enabled, authenticated read-only, anon denied,
  -- service_role can write.
  SELECT count(*) INTO n FROM pg_class
  WHERE relnamespace = 'public'::regnamespace
    AND relname IN ('pulse_index_methods', 'pulse_index_snapshots')
    AND relrowsecurity;
  PERFORM pg_temp.qa_assert(n = 2, 'both index tables must have RLS enabled');

  SELECT count(*) INTO n FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename IN ('pulse_index_methods', 'pulse_index_snapshots')
    AND cmd = 'SELECT'
    AND 'authenticated' = ANY(roles)
    AND qual = 'true';
  PERFORM pg_temp.qa_assert(n = 2, 'both index tables need authenticated SELECT true policies');

  FOREACH t IN ARRAY ARRAY['pulse_index_methods', 'pulse_index_snapshots'] LOOP
    PERFORM pg_temp.qa_assert(
      has_table_privilege('authenticated', 'public.' || t, 'SELECT'),
      'authenticated SELECT on ' || t);
    PERFORM pg_temp.qa_assert(
      NOT has_table_privilege('authenticated', 'public.' || t, 'INSERT')
      AND NOT has_table_privilege('authenticated', 'public.' || t, 'UPDATE')
      AND NOT has_table_privilege('authenticated', 'public.' || t, 'DELETE'),
      'authenticated writes denied on ' || t);
    PERFORM pg_temp.qa_assert(
      NOT has_table_privilege('anon', 'public.' || t, 'SELECT')
      AND NOT has_table_privilege('anon', 'public.' || t, 'INSERT')
      AND NOT has_table_privilege('anon', 'public.' || t, 'UPDATE')
      AND NOT has_table_privilege('anon', 'public.' || t, 'DELETE'),
      'anon denied on ' || t);
    PERFORM pg_temp.qa_assert(
      has_table_privilege('service_role', 'public.' || t, 'SELECT')
      AND has_table_privilege('service_role', 'public.' || t, 'INSERT')
      AND has_table_privilege('service_role', 'public.' || t, 'UPDATE')
      AND has_table_privilege('service_role', 'public.' || t, 'DELETE'),
      'service_role read/write on ' || t);
  END LOOP;

  -- Service-role-only execute on the two aggregate RPCs.
  SELECT count(*) = 2 AND bool_and(has_function_privilege('service_role', p.oid, 'EXECUTE'))
  INTO svc_ok
  FROM pg_proc p
  WHERE p.pronamespace = 'public'::regnamespace
    AND p.proname IN ('compute_pulse_index_snapshot', 'refresh_pulse_aggregates');
  SELECT count(*) = 2 AND bool_and(NOT has_function_privilege('anon', p.oid, 'EXECUTE'))
  INTO anon_ok
  FROM pg_proc p
  WHERE p.pronamespace = 'public'::regnamespace
    AND p.proname IN ('compute_pulse_index_snapshot', 'refresh_pulse_aggregates');
  SELECT count(*) = 2 AND bool_and(NOT has_function_privilege('authenticated', p.oid, 'EXECUTE'))
  INTO auth_ok
  FROM pg_proc p
  WHERE p.pronamespace = 'public'::regnamespace
    AND p.proname IN ('compute_pulse_index_snapshot', 'refresh_pulse_aggregates');
  PERFORM pg_temp.qa_assert(svc_ok, 'service_role may execute aggregate RPCs');
  PERFORM pg_temp.qa_assert(anon_ok, 'anon must not execute aggregate RPCs');
  PERFORM pg_temp.qa_assert(auth_ok, 'authenticated must not execute aggregate RPCs');

  -- Actual role switches: anon denied; authenticated read allowed.
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM 1 FROM public.public_pulse_heatmap LIMIT 1;
    RAISE EXCEPTION 'anon SELECT on public_pulse_heatmap unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RESET ROLE;

  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO n FROM public.public_pulse_heatmap;
  RESET ROLE;
  PERFORM pg_temp.qa_assert(n > 0,
    'authenticated SELECT on public_pulse_heatmap must return seeded rows');

  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO n FROM public.pulse_index_methods WHERE version = 'v1';
  RESET ROLE;
  PERFORM pg_temp.qa_assert(n = 1, 'authenticated must read seeded v1 method');

  SET LOCAL ROLE authenticated;
  BEGIN
    INSERT INTO public.pulse_index_methods
    SELECT 'qa-hack', dimensions_json, weights_json, confidence_method, rationale,
           active, published_at
    FROM public.pulse_index_methods WHERE version = 'v1';
    RAISE EXCEPTION 'authenticated INSERT on pulse_index_methods unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RESET ROLE;
END $$;

-- Method v1 fixture parity.
DO $$
DECLARE
  m public.pulse_index_methods%ROWTYPE;
  bad int;
BEGIN
  SELECT * INTO m FROM public.pulse_index_methods WHERE version = 'v1';
  PERFORM pg_temp.qa_assert(FOUND, 'v1 method row must be seeded');
  PERFORM pg_temp.qa_assert(m.active, 'v1 method must be active');
  PERFORM pg_temp.qa_assert(
    m.confidence_method = 'contributor_mean_95ci_min5',
    'v1 confidence_method must be contributor_mean_95ci_min5');
  PERFORM pg_temp.qa_assert(
    m.published_at = TIMESTAMPTZ '2026-12-30 00:00:00+00',
    'v1 published_at must be 2026-12-30T00:00:00Z');
  PERFORM pg_temp.qa_assert(
    (SELECT count(*) FROM jsonb_object_keys(m.dimensions_json)) = 4,
    'v1 method must have exactly four dimensions');
  PERFORM pg_temp.qa_assert(
    m.dimensions_json->'consistency'->>'label' = 'Consistency'
    AND m.dimensions_json->'connection'->>'label' = 'Connection'
    AND m.dimensions_json->'expressed_strain'->>'label' = 'Expressed strain'
    AND m.dimensions_json->'agency_hopefulness'->>'label' = 'Agency & hopefulness',
    'v1 dimension labels must match fixture');
  PERFORM pg_temp.qa_assert(
    m.dimensions_json->'consistency'->>'description' LIKE '%prior three complete ISO weeks%',
    'v1 consistency description must explain prior three complete ISO weeks');
  PERFORM pg_temp.qa_assert(
    (SELECT bool_and(
       (k = 'consistency' OR k = 'connection' OR k = 'expressed_strain'
        OR k = 'agency_hopefulness') AND length(trim(v)) > 0)
     FROM jsonb_each_text(m.dimensions_json) AS e(k, v)
    ) IS TRUE,
    'v1 dimension keys/descriptions must be valid');
  PERFORM pg_temp.qa_assert(
    m.rationale ILIKE '%self-selected%'
    AND m.rationale ILIKE '%not prevalence%'
    AND m.rationale ILIKE '%clinical%',
    'v1 rationale must carry non-diagnostic caveats');

  PERFORM pg_temp.qa_assert(
    (SELECT count(*) FROM jsonb_object_keys(m.weights_json->'topics')) = 12,
    'v1 weights must define 12 canonical topics');
  PERFORM pg_temp.qa_assert(
    (m.weights_json->'topics'->'relationships'->>'connection')::numeric = 1.0,
    'relationships -> connection weight');
  PERFORM pg_temp.qa_assert(
    (m.weights_json->'topics'->'community'->>'connection')::numeric = 0.7
    AND (m.weights_json->'topics'->'community'->>'agency_hopefulness')::numeric = 0.3,
    'community weights');
  PERFORM pg_temp.qa_assert(
    (m.weights_json->'topics'->'economy'->>'expressed_strain')::numeric = 0.7
    AND (m.weights_json->'topics'->'economy'->>'agency_hopefulness')::numeric = 0.3,
    'economy weights');
  PERFORM pg_temp.qa_assert(
    (m.weights_json->'topics'->'technology'->>'connection')::numeric = 0.3
    AND (m.weights_json->'topics'->'technology'->>'expressed_strain')::numeric = 0.4
    AND (m.weights_json->'topics'->'technology'->>'agency_hopefulness')::numeric = 0.3,
    'technology weights');
  PERFORM pg_temp.qa_assert(
    abs(
      (m.weights_json->'fallback'->>'connection')::numeric
      + (m.weights_json->'fallback'->>'expressed_strain')::numeric
      + (m.weights_json->'fallback'->>'agency_hopefulness')::numeric - 1.0
    ) < 1e-6,
    'fallback weights sum to 1');
  PERFORM pg_temp.qa_assert(
    (m.weights_json->'fallback'->>'consistency') IS NULL,
    'fallback must not contain consistency');

  SELECT count(*) INTO bad
  FROM jsonb_each(m.weights_json->'topics') AS t(k, v)
  WHERE abs((SELECT sum(x::numeric) FROM jsonb_each_text(v) AS w(d, x)) - 1.0) > 1e-6;
  PERFORM pg_temp.qa_assert(bad = 0, 'every v1 topic weight vector must sum to 1');
END $$;

ROLLBACK;

-- ===========================================================================
-- Scenario B1: index job k>=20 thresholds, contributor-equal mixed scoring,
-- consistency prior-3-weeks, nearest-5 rounding, bands, weights echo,
-- idempotent rerun, no raw count columns.
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();

DO $$
DECLARE
  i int;
BEGIN
  -- US: fixture contributor_equal_k20_mixed_topics (10 relationships prior
  -- active, 10 economy not prior active). One extra W48 activity is outside
  -- the prior three complete ISO weeks (W49-W51) and must not count.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b1-us-' || i,
      'qa-b1-us-curr-' || i,
      ARRAY['relationships'],
      'US-CA',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
    IF i <= 5 THEN
      PERFORM pg_temp.qa_seed_writing(
        'qa-b1-us-' || i,
        'qa-b1-us-prior49-' || i,
        ARRAY['relationships'],
        'US-CA',
        DATE '2026-11-30',
        TIMESTAMPTZ '2026-12-02 12:00:00+00'
      );
    ELSE
      PERFORM pg_temp.qa_seed_writing(
        'qa-b1-us-' || i,
        'qa-b1-us-prior51-' || i,
        ARRAY['relationships'],
        'US-CA',
        DATE '2026-12-14',
        TIMESTAMPTZ '2026-12-16 12:00:00+00'
      );
    END IF;
  END LOOP;
  FOR i IN 11..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b1-us-' || i,
      'qa-b1-us-curr-' || i,
      ARRAY['economy'],
      'US-CA',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
  END LOOP;
  -- Author 11 active in W48 (four weeks back) -> outside prior 3 weeks.
  PERFORM pg_temp.qa_seed_writing(
    'qa-b1-us-11',
    'qa-b1-us-prior48-11',
    ARRAY['relationships'],
    'US-CA',
    DATE '2026-11-23',
    TIMESTAMPTZ '2026-11-25 12:00:00+00'
  );

  -- Country CA has only k=19 distinct contributors -> no snapshot row.
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b1-ca-' || i,
      'qa-b1-ca-curr-' || i,
      ARRAY['relationships'],
      'CA-ON',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
  END LOOP;

  -- Country BR k=23 (all relationships, no prior) -> rounded 25.
  FOR i IN 1..23 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b1-br-' || i,
      'qa-b1-br-curr-' || i,
      ARRAY['relationships'],
      'BR-SP',
      DATE '2026-12-21',
      TIMESTAMPTZ '2026-12-23 12:00:00+00'
    );
  END LOOP;
END $$;

SELECT public.compute_pulse_index_snapshot(
  NULL, TIMESTAMPTZ '2026-12-30 12:00:00+00'
);

DO $$
DECLARE
  r record;
  n int;
  m_weights jsonb;
BEGIN
  SELECT weights_json INTO m_weights
  FROM public.pulse_index_methods WHERE version = 'v1';

  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'US';
  PERFORM pg_temp.qa_assert(FOUND, 'US k=20 snapshot row must exist');
  PERFORM pg_temp.qa_assert(r.weights_version = 'v1', 'US snapshot weights_version v1');
  PERFORM pg_temp.qa_assert(r.weights_json = m_weights, 'US snapshot echoes weights_json');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, 'US contributor_count_rounded 20');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":50,"connection":50,"expressed_strain":35,"agency_hopefulness":15}'::jsonb,
    'US contributor-equal mixed-topic scores must match fixture');
  PERFORM pg_temp.qa_assert(
    r.confidence_bands_json = '{"consistency":{"low":30,"high":70},"connection":{"low":30,"high":70},"expressed_strain":{"low":20,"high":50},"agency_hopefulness":{"low":10,"high":20}}'::jsonb,
    'US confidence bands must match fixture');
  PERFORM pg_temp.qa_assert(r.published_at IS NOT NULL, 'US snapshot published_at set');

  SELECT count(*) INTO n FROM public.pulse_index_snapshots
  WHERE region_code = 'CA' AND period_key = '2026-W52';
  PERFORM pg_temp.qa_assert(n = 0, 'k=19 country CA must emit no snapshot row');

  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'BR';
  PERFORM pg_temp.qa_assert(FOUND, 'BR k=23 snapshot row must exist');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 25, '23 rounds to 25');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":0,"connection":100,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
    'BR all-relationships scores');
  PERFORM pg_temp.qa_assert(
    r.confidence_bands_json = '{"consistency":{"low":0,"high":5},"connection":{"low":95,"high":100},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
    'BR confidence bands with min 5 width');

  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'GLOBAL';
  PERFORM pg_temp.qa_assert(FOUND, 'GLOBAL row must exist when global k>=20');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 60,
    'GLOBAL distinct contributors 20+19+23=62 rounds to 60');
  PERFORM pg_temp.qa_assert(r.weights_version = 'v1' AND r.weights_json = m_weights,
    'GLOBAL echoes weights version/json');

  SELECT count(*) INTO n FROM public.pulse_index_snapshots WHERE period_key = '2026-W52';
  PERFORM pg_temp.qa_assert(n = 3, 'only GLOBAL, US and BR rows for 2026-W52');

  -- Every snapshot: nearest-5 scores/endpoints, min 5-width bands, rounded k.
  SELECT count(*) INTO n FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52'
    AND NOT (
      (dimensions_json->>'consistency')::int BETWEEN 0 AND 100
      AND (dimensions_json->>'connection')::int BETWEEN 0 AND 100
      AND (dimensions_json->>'expressed_strain')::int BETWEEN 0 AND 100
      AND (dimensions_json->>'agency_hopefulness')::int BETWEEN 0 AND 100
      AND (dimensions_json->>'consistency')::int % 5 = 0
      AND (dimensions_json->>'connection')::int % 5 = 0
      AND (dimensions_json->>'expressed_strain')::int % 5 = 0
      AND (dimensions_json->>'agency_hopefulness')::int % 5 = 0
      AND (confidence_bands_json->'consistency'->>'low')::int % 5 = 0
      AND (confidence_bands_json->'consistency'->>'high')::int % 5 = 0
      AND (confidence_bands_json->'connection'->>'low')::int % 5 = 0
      AND (confidence_bands_json->'connection'->>'high')::int % 5 = 0
      AND (confidence_bands_json->'expressed_strain'->>'low')::int % 5 = 0
      AND (confidence_bands_json->'expressed_strain'->>'high')::int % 5 = 0
      AND (confidence_bands_json->'agency_hopefulness'->>'low')::int % 5 = 0
      AND (confidence_bands_json->'agency_hopefulness'->>'high')::int % 5 = 0
      AND (confidence_bands_json->'consistency'->>'high')::int - (confidence_bands_json->'consistency'->>'low')::int >= 5
      AND (confidence_bands_json->'connection'->>'high')::int - (confidence_bands_json->'connection'->>'low')::int >= 5
      AND (confidence_bands_json->'expressed_strain'->>'high')::int - (confidence_bands_json->'expressed_strain'->>'low')::int >= 5
      AND (confidence_bands_json->'agency_hopefulness'->>'high')::int - (confidence_bands_json->'agency_hopefulness'->>'low')::int >= 5
      AND contributor_count_rounded >= 20
      AND contributor_count_rounded % 5 = 0
    );
  PERFORM pg_temp.qa_assert(n = 0, 'snapshot scores/bands/counts must obey rounding/range/width rules');

  -- Snapshot table exposes no raw count columns.
  SELECT count(*) INTO n FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'pulse_index_snapshots'
    AND column_name IN ('contributor_count', 'writing_count');
  PERFORM pg_temp.qa_assert(n = 0, 'pulse_index_snapshots must not expose raw count columns');
  SELECT count(*) INTO n FROM information_schema.columns
  WHERE table_schema = 'public' AND table_name = 'pulse_index_snapshots'
    AND column_name = 'contributor_count_rounded';
  PERFORM pg_temp.qa_assert(n = 1, 'contributor_count_rounded column must exist');
END $$;

-- Idempotent rerun with explicit period key keeps exactly one row per key.
SELECT public.compute_pulse_index_snapshot(
  '2026-W52', TIMESTAMPTZ '2026-12-30 12:00:00+00'
);
DO $$
DECLARE n int; d int;
BEGIN
  SELECT count(*), count(DISTINCT (period_key, region_code, weights_version))
  INTO n, d FROM public.pulse_index_snapshots WHERE period_key = '2026-W52';
  PERFORM pg_temp.qa_assert(n = 3 AND d = 3,
    'rerun must upsert idempotently (3 unique rows, no duplicates)');
END $$;

ROLLBACK;

-- ===========================================================================
-- Scenario B2: GLOBAL distinct contributors across regions, cross-region
-- consistency, prior-3-week window boundary, ZZ excluded from country rows.
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();

DO $$
DECLARE
  i int;
  ts timestamptz := TIMESTAMPTZ '2026-12-23 12:00:00+00';
  wk date := DATE '2026-12-21';
BEGIN
  -- 20 ZZ (unknown country) contributors: included in GLOBAL, no ZZ row.
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-zz-' || i,
      'qa-b2-zz-curr-' || i,
      ARRAY['relationships'],
      'ZZ',
      wk,
      ts
    );
  END LOOP;

  -- 10 contributors write in two countries (GB + FR) -> both countries have
  -- 15 contributors (<20) but GLOBAL distinct is 20 for this group.
  -- Their prior-week writing is in a different country (US-CA): GLOBAL
  -- consistency counts any region.
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-overlap-' || i,
      'qa-b2-overlap-gb-' || i,
      ARRAY['relationships'],
      'GB-LND',
      wk,
      ts
    );
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-overlap-' || i,
      'qa-b2-overlap-fr-' || i,
      ARRAY['relationships'],
      'FR-IDF',
      wk,
      ts
    );
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-overlap-' || i,
      'qa-b2-overlap-prior-' || i,
      ARRAY['relationships'],
      'US-CA',
      DATE '2026-12-14',
      TIMESTAMPTZ '2026-12-16 12:00:00+00'
    );
  END LOOP;
  FOR i IN 11..15 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-overlap-' || i,
      'qa-b2-overlap-gb-only-' || i,
      ARRAY['relationships'],
      'GB-LND',
      wk,
      ts
    );
  END LOOP;
  FOR i IN 16..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b2-overlap-' || i,
      'qa-b2-overlap-fr-only-' || i,
      ARRAY['relationships'],
      'FR-IDF',
      wk,
      ts
    );
  END LOOP;
  -- One contributor active only in W48 (outside prior 3 complete weeks).
  PERFORM pg_temp.qa_seed_writing(
    'qa-b2-overlap-11',
    'qa-b2-overlap-prior48-11',
    ARRAY['relationships'],
    'GB-LND',
    DATE '2026-11-23',
    TIMESTAMPTZ '2026-11-25 12:00:00+00'
  );
END $$;

SELECT public.compute_pulse_index_snapshot(
  NULL, TIMESTAMPTZ '2026-12-30 12:00:00+00'
);

DO $$
DECLARE r record; n int;
BEGIN
  SELECT count(*) INTO n FROM public.pulse_index_snapshots;
  PERFORM pg_temp.qa_assert(n = 1, 'only GLOBAL row should emit (countries k<20, ZZ excluded)');

  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'GLOBAL';
  PERFORM pg_temp.qa_assert(FOUND, 'GLOBAL row must exist for 40 distinct contributors');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 40,
    'GLOBAL distinct contributors 40 (not region-summed 50); ZZ included, ZZ row excluded');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":25,"connection":100,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
    'GLOBAL cross-region consistency 10/40 and all-relationships connection 100');
  PERFORM pg_temp.qa_assert(
    r.confidence_bands_json = '{"consistency":{"low":10,"high":40},"connection":{"low":95,"high":100},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
    'GLOBAL 95% CI bands (prior W48 activity excluded from consistency)');

  SELECT count(*) INTO n FROM public.pulse_index_snapshots
  WHERE region_code IN ('ZZ', 'GB', 'FR');
  PERFORM pg_temp.qa_assert(n = 0, 'ZZ/GB/FR must produce no country snapshot rows');
END $$;

ROLLBACK;

-- ===========================================================================
-- Scenario B3: zero-canonical-topic writings use the equal 1/3 fallback in
-- the contributor mean (not dropped, not zeroed).
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();

DO $$
DECLARE
  i int;
  ts timestamptz := TIMESTAMPTZ '2026-12-23 12:00:00+00';
  wk date := DATE '2026-12-21';
  empty_topics text[];
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b3-nl-' || i,
      'qa-b3-nl-rel-' || i,
      ARRAY['relationships'],
      'NL-NH',
      wk,
      ts
    );
    IF i <= 10 THEN
      empty_topics := ARRAY[]::text[];
    ELSE
      empty_topics := ARRAY[NULL::text];
    END IF;
    PERFORM pg_temp.qa_seed_writing(
      'qa-b3-nl-' || i,
      'qa-b3-nl-empty-' || i,
      empty_topics,
      'NL-NH',
      wk,
      ts
    );
  END LOOP;
END $$;

SELECT public.compute_pulse_index_snapshot(
  NULL, TIMESTAMPTZ '2026-12-30 12:00:00+00'
);

DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'NL';
  PERFORM pg_temp.qa_assert(FOUND, 'NL snapshot row must exist');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":0,"connection":65,"expressed_strain":15,"agency_hopefulness":15}'::jsonb,
    'empty/NULL topic classification uses 1/3 fallback in contributor mean');
  PERFORM pg_temp.qa_assert(
    r.confidence_bands_json = '{"consistency":{"low":0,"high":5},"connection":{"low":65,"high":70},"expressed_strain":{"low":15,"high":20},"agency_hopefulness":{"low":15,"high":20}}'::jsonb,
    'fallback confidence bands');
  PERFORM pg_temp.qa_assert(r.contributor_count_rounded = 20, 'NL contributor_count_rounded 20');
END $$;

ROLLBACK;

-- ===========================================================================
-- Scenario B4: contributor-equal vs writing-weighted scoring with one
-- prolific multi-writing contributor (fixture: expected 95/0/0, not 90/5/5).
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();

DO $$
DECLARE
  i int;
  ts timestamptz := TIMESTAMPTZ '2026-12-23 12:00:00+00';
  wk date := DATE '2026-12-21';
BEGIN
  FOR i IN 1..19 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b4-ie-' || i,
      'qa-b4-ie-rel-' || i,
      ARRAY['relationships'],
      'IE-D',
      wk,
      ts
    );
  END LOOP;
  -- Prolific contributor: relationships + economy + technology writings.
  PERFORM pg_temp.qa_seed_writing(
    'qa-b4-ie-20',
    'qa-b4-ie-prolific-rel',
    ARRAY['relationships'],
    'IE-D',
    wk,
    ts
  );
  PERFORM pg_temp.qa_seed_writing(
    'qa-b4-ie-20',
    'qa-b4-ie-prolific-econ',
    ARRAY['economy'],
    'IE-D',
    wk,
    ts
  );
  PERFORM pg_temp.qa_seed_writing(
    'qa-b4-ie-20',
    'qa-b4-ie-prolific-tech',
    ARRAY['technology'],
    'IE-D',
    wk,
    ts
  );
END $$;

SELECT public.compute_pulse_index_snapshot(
  NULL, TIMESTAMPTZ '2026-12-30 12:00:00+00'
);

DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'IE';
  PERFORM pg_temp.qa_assert(FOUND, 'IE snapshot row must exist');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":0,"connection":95,"expressed_strain":0,"agency_hopefulness":0}'::jsonb,
    'contributor-equal scoring must yield 95/0/0, not writing-weighted 90/5/5');
  PERFORM pg_temp.qa_assert(
    r.confidence_bands_json = '{"consistency":{"low":0,"high":5},"connection":{"low":90,"high":100},"expressed_strain":{"low":0,"high":5},"agency_hopefulness":{"low":0,"high":5}}'::jsonb,
    'contributor-equal confidence bands');
END $$;

ROLLBACK;

-- ===========================================================================
-- Scenario B5: index job resolves topic aliases to canonical weights.
-- ===========================================================================
BEGIN;
SELECT pg_temp.qa_reset_pulse();
SELECT pg_temp.qa_seed_alias_chain('qa-idx-rest');

DO $$
DECLARE
  i int;
  ts timestamptz := TIMESTAMPTZ '2026-12-23 12:00:00+00';
  wk date := DATE '2026-12-21';
BEGIN
  FOR i IN 1..20 LOOP
    PERFORM pg_temp.qa_seed_writing(
      'qa-b5-se-' || i,
      'qa-b5-se-alias-' || i,
      ARRAY['qa-idx-rest-v1'],
      'SE-AB',
      wk,
      ts
    );
  END LOOP;
END $$;

SELECT public.compute_pulse_index_snapshot(
  NULL, TIMESTAMPTZ '2026-12-30 12:00:00+00'
);

DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.pulse_index_snapshots
  WHERE period_key = '2026-W52' AND region_code = 'SE';
  PERFORM pg_temp.qa_assert(FOUND, 'SE snapshot row must exist');
  PERFORM pg_temp.qa_assert(
    r.dimensions_json = '{"consistency":0,"connection":0,"expressed_strain":50,"agency_hopefulness":50}'::jsonb,
    'alias topic must resolve to canonical rest-balance weights (50/50 strain/agency)');
END $$;

ROLLBACK;

SELECT '009_qa_pulse_heatmap_index: all black-box SQL assertions passed.' AS result;
