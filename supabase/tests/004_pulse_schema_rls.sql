-- S5 SQL/RLS/Catalog verification suite for Social Pulse Core.
-- Executed inside a single transaction that rolls back at the end so local dev
-- databases remain clean after running.

\set ON_ERROR_STOP on

BEGIN;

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

-- ---------------------------------------------------------------------------
-- 1. Seed two auth users and baseline pulse rows (as migration/service role)
-- ---------------------------------------------------------------------------
INSERT INTO auth.users (id, aud, role, email, is_anonymous, created_at, updated_at)
VALUES
  ('aaaa1111-1111-1111-1111-111111111111', 'authenticated', 'authenticated', 'pulse-alice@example.invalid', false, now(), now()),
  ('bbbb2222-2222-2222-2222-222222222222', 'authenticated', 'authenticated', 'pulse-bob@example.invalid', false, now(), now());

INSERT INTO public.pulse_writings (
  id, author_id, question_id, body_ciphertext, body_nonce, cipher_version,
  week_key, revision, created_at, updated_at, deleted_at
) VALUES (
  '00000000-0000-4000-8000-000000000001',
  'aaaa1111-1111-1111-1111-111111111111',
  'q-sr-01',
  'YWxpY2VfY2lwaGVydGV4dA',
  'YWxpY2Vfbm9uY2U',
  1,
  DATE '2026-12-28',
  1,
  TIMESTAMPTZ '2026-12-30T10:00:00Z',
  TIMESTAMPTZ '2026-12-30T10:00:00Z',
  NULL
);

INSERT INTO public.pulse_classifications (
  writing_id, revision, topic_ids, region_code, classified_at, deleted_flag
) VALUES (
  '00000000-0000-4000-8000-000000000001',
  1,
  ARRAY['habits-growth']::text[],
  'US-CA',
  TIMESTAMPTZ '2026-12-30T10:01:00Z',
  false
);

INSERT INTO public.pulse_aggregates (
  topic_id, region_code, region_level, period_key, contributor_count, writing_count, updated_at
) VALUES (
  'habits-growth',
  'US-CA',
  'region',
  '7d',
  25,
  30,
  TIMESTAMPTZ '2026-12-30T10:05:00Z'
);

INSERT INTO public.pulse_rate_limits (
  user_id, window_start, request_count
) VALUES (
  'aaaa1111-1111-1111-1111-111111111111',
  TIMESTAMPTZ '2026-12-30T10:00:00Z',
  1
);

-- Verify trigger assigned positive server_rev
SELECT pg_temp.assert_true(
  'pulse_writings trigger assigns positive server_rev',
  (SELECT server_rev > 0 FROM public.pulse_writings WHERE id = '00000000-0000-4000-8000-000000000001')
);

-- ---------------------------------------------------------------------------
-- 2. Verify initial `en` catalog seed integrity
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'pulse_topics seeded with 12 canonical topics',
  (SELECT count(*) = 12 FROM public.pulse_topics WHERE active = true AND alias_of IS NULL AND version = 1)
);

SELECT pg_temp.assert_true(
  'pulse_questions seeded with 12 en questions (6 self_reflection, 6 societal)',
  (
    SELECT count(*) = 12
      AND count(*) FILTER (WHERE family = 'self_reflection') = 6
      AND count(*) FILTER (WHERE family = 'societal') = 6
    FROM public.pulse_questions
    WHERE locale = 'en' AND active = true AND version = 1
  )
);

-- ---------------------------------------------------------------------------
-- 3. Verify pulse_topics alias_of cycle guard (self-loop, 2-node, 3-node)
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_fails(
  'pulse_topics rejects self-loop on insert',
  $$INSERT INTO public.pulse_topics (id, label, active, alias_of, version)
    VALUES ('test-self', 'Self Loop', false, 'test-self', 2)$$,
  '23514'
);

INSERT INTO public.pulse_topics (id, label, active, alias_of, version)
VALUES
  ('test-a', 'Topic A', true, NULL, 2),
  ('test-b', 'Topic B', false, 'test-a', 2),
  ('test-c', 'Topic C', false, 'test-b', 2);

SELECT pg_temp.assert_fails(
  'pulse_topics rejects self-loop on update',
  $$UPDATE public.pulse_topics SET alias_of = 'test-a' WHERE id = 'test-a'$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'pulse_topics rejects 2-node cycle (a -> b -> a)',
  $$UPDATE public.pulse_topics SET alias_of = 'test-b' WHERE id = 'test-a'$$,
  '23514'
);

SELECT pg_temp.assert_fails(
  'pulse_topics rejects 3-node cycle (a -> c -> b -> a)',
  $$UPDATE public.pulse_topics SET alias_of = 'test-c' WHERE id = 'test-a'$$,
  '23514'
);

-- Retire a topic via valid alias_of to verify pulse_catalog returns it.
INSERT INTO public.pulse_topics (id, label, description, active, alias_of, version)
VALUES ('test-retired', 'Retired Topic', 'Merged into work-purpose', false, 'work-purpose', 2);

-- ---------------------------------------------------------------------------
-- 4. Verify anon role is denied ALL pulse tables and pulse_catalog RPC
-- ---------------------------------------------------------------------------
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claim.role', 'anon', true);
SELECT set_config('request.jwt.claim.sub', '', true);

SELECT pg_temp.assert_fails('anon denied pulse_topics', 'SELECT 1 FROM public.pulse_topics', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_questions', 'SELECT 1 FROM public.pulse_questions', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_writings', 'SELECT 1 FROM public.pulse_writings', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_key_envelopes', 'SELECT 1 FROM public.pulse_key_envelopes', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_classifications', 'SELECT 1 FROM public.pulse_classifications', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_aggregates', 'SELECT 1 FROM public.pulse_aggregates', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_rate_limits', 'SELECT 1 FROM public.pulse_rate_limits', '42501');
SELECT pg_temp.assert_fails('anon denied pulse_catalog RPC', 'SELECT public.pulse_catalog(0, 0)', '42501');

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 5. Verify authenticated owner (alice) permissions, key envelope CRUD,
--    pulse_writings direct-write denial, and pulse_catalog RPC
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'aaaa1111-1111-1111-1111-111111111111', true);

SELECT pg_temp.assert_true(
  'alice sees her own pulse_writing',
  (SELECT count(*) = 1 FROM public.pulse_writings)
);

-- Direct writes on pulse_writings MUST be denied (ADR 013).
SELECT pg_temp.assert_fails(
  'authenticated direct INSERT on pulse_writings denied',
  $$INSERT INTO public.pulse_writings (
      id, author_id, body_ciphertext, body_nonce, week_key, created_at, updated_at
    ) VALUES (
      '00000000-0000-4000-8000-000000000099',
      'aaaa1111-1111-1111-1111-111111111111',
      'Y3Q', 'bm9uY2U', DATE '2026-12-28', now(), now()
    )$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated direct UPDATE on pulse_writings denied',
  $$UPDATE public.pulse_writings SET deleted_at = now()
    WHERE id = '00000000-0000-4000-8000-000000000001'$$,
  '42501'
);

SELECT pg_temp.assert_fails(
  'authenticated direct DELETE on pulse_writings denied',
  $$DELETE FROM public.pulse_writings
    WHERE id = '00000000-0000-4000-8000-000000000001'$$,
  '42501'
);

-- Internal tables denied to authenticated.
SELECT pg_temp.assert_fails('authenticated denied pulse_classifications', 'SELECT 1 FROM public.pulse_classifications', '42501');
SELECT pg_temp.assert_fails('authenticated denied pulse_aggregates', 'SELECT 1 FROM public.pulse_aggregates', '42501');
SELECT pg_temp.assert_fails('authenticated denied pulse_rate_limits', 'SELECT 1 FROM public.pulse_rate_limits', '42501');

-- Catalog tables read-only.
SELECT pg_temp.assert_fails(
  'authenticated direct INSERT on pulse_topics denied',
  $$INSERT INTO public.pulse_topics (id, label, active, version) VALUES ('bad', 'Bad', true, 1)$$,
  '42501'
);
SELECT pg_temp.assert_fails(
  'authenticated direct INSERT on pulse_questions denied',
  $$INSERT INTO public.pulse_questions (id, prompt, family, sort_order, version) VALUES ('bad', 'Bad?', 'societal', 99, 1)$$,
  '42501'
);

-- Owner key envelope SELECT/INSERT/UPDATE works.
INSERT INTO public.pulse_key_envelopes (
  user_id, wrapped_dek_ciphertext, wrapped_dek_nonce, kdf_alg, kdf_params_json, kdf_salt, envelope_version
) VALUES (
  'aaaa1111-1111-1111-1111-111111111111',
  'd3JhcHBlZF9kZWs',
  'ZW52X25vbmNl',
  'argon2id',
  '{"memory_kib":65536,"iterations":3,"parallelism":1}'::jsonb,
  'c2FsdA',
  1
);

UPDATE public.pulse_key_envelopes
SET envelope_version = 2
WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111';

SELECT pg_temp.assert_true(
  'alice can read and update her own pulse_key_envelope',
  (SELECT envelope_version = 2 FROM public.pulse_key_envelopes WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111')
);

SELECT pg_temp.assert_fails(
  'alice cannot insert pulse_key_envelope for bob',
  $$INSERT INTO public.pulse_key_envelopes (
      user_id, wrapped_dek_ciphertext, wrapped_dek_nonce, kdf_alg, kdf_params_json, kdf_salt
    ) VALUES (
      'bbbb2222-2222-2222-2222-222222222222',
      'eA', 'eQ', 'argon2id', '{}'::jsonb, 'eg'
    )$$,
  '42501'
);

-- pulse_catalog(0, 0) returns all seeded questions and topics (plus test topics).
SELECT pg_temp.assert_true(
  'pulse_catalog(0, 0) returns questions and topics with version metadata',
  (
    SELECT
      jsonb_array_length(res->'questions') = 12
      AND jsonb_array_length(res->'topics') = 16
      AND (res->>'questions_version')::int = 1
      AND (res->>'topics_version')::int = 2
    FROM (SELECT public.pulse_catalog(0, 0) AS res) s
  )
);

-- pulse_catalog(max_v, max_v) returns empty arrays.
SELECT pg_temp.assert_true(
  'pulse_catalog(max_v, max_v) returns empty arrays',
  (
    SELECT
      jsonb_array_length(res->'questions') = 0
      AND jsonb_array_length(res->'topics') = 0
    FROM (SELECT public.pulse_catalog(1, 2) AS res) s
  )
);

-- pulse_catalog(1, 1) includes retired topic with alias_of.
SELECT pg_temp.assert_true(
  'pulse_catalog(1, 1) includes retired topic with alias_of',
  (
    SELECT EXISTS (
      SELECT 1
      FROM jsonb_array_elements(public.pulse_catalog(1, 1)->'topics') AS t
      WHERE t->>'id' = 'test-retired'
        AND (t->>'active')::boolean = false
        AND t->>'alias_of' = 'work-purpose'
    )
  )
);

-- Verify synced_at is UTC ISO-8601 ending in Z (required by Dart PulseQuestion/PulseTopic.fromJson).
SELECT pg_temp.assert_true(
  'pulse_catalog emits UTC ISO-8601 synced_at ending in Z',
  (
    SELECT
      (public.pulse_catalog(0, 0)->'questions'->0->>'synced_at') ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$'
      AND (public.pulse_catalog(0, 0)->'topics'->0->>'synced_at') ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$'
  )
);

RESET ROLE;

-- ---------------------------------------------------------------------------
-- 6. Verify another authenticated user (bob) sees 0 rows of alice's data
-- ---------------------------------------------------------------------------
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.role', 'authenticated', true);
SELECT set_config('request.jwt.claim.sub', 'bbbb2222-2222-2222-2222-222222222222', true);

SELECT pg_temp.assert_true(
  'bob sees 0 rows on pulse_writings',
  (SELECT count(*) = 0 FROM public.pulse_writings)
);

SELECT pg_temp.assert_true(
  'bob sees 0 rows on pulse_key_envelopes',
  (SELECT count(*) = 0 FROM public.pulse_key_envelopes)
);

UPDATE public.pulse_key_envelopes
SET envelope_version = 99
WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111';

RESET ROLE;

SELECT pg_temp.assert_true(
  'bob update did not affect alice pulse_key_envelope',
  (SELECT envelope_version = 2 FROM public.pulse_key_envelopes WHERE user_id = 'aaaa1111-1111-1111-1111-111111111111')
);

-- ---------------------------------------------------------------------------
-- 7. Explicit privilege matrix assertions
-- ---------------------------------------------------------------------------
SELECT pg_temp.assert_true(
  'pulse_writings grants SELECT-only to authenticated',
  has_table_privilege('authenticated', 'public.pulse_writings', 'SELECT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_writings', 'INSERT')
    AND NOT has_table_privilege('authenticated', 'public.pulse_writings', 'UPDATE')
    AND NOT has_table_privilege('authenticated', 'public.pulse_writings', 'DELETE')
);

SELECT pg_temp.assert_true(
  'pulse_catalog execute revoked from anon and granted to authenticated',
  NOT has_function_privilege('anon', 'public.pulse_catalog(integer, integer)', 'EXECUTE')
    AND has_function_privilege('authenticated', 'public.pulse_catalog(integer, integer)', 'EXECUTE')
);

ROLLBACK;

\echo 'PASS: 004_pulse_schema_rls.sql'
