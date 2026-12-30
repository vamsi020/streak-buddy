-- Social Pulse Core (S5): Supabase tables, RLS, cycle-guard trigger,
-- initial `en` catalog seed, and `pulse_catalog` RPC.
--
-- Companion ADRs: 008 (write-only thoughts), 010 (versioned taxonomy + alias),
-- 011 (aggregate privacy foundation), 013 (dedicated pulse RPC writes).
--
-- Out of scope here: `pulse_push`/`pulse_pull` (S6), `classify-pulse-writing`
-- (S7), `refresh_pulse_aggregates()` / `public_pulse_heatmap` (S8).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Monotonic server revision sequence & trigger functions
-- ---------------------------------------------------------------------------

CREATE SEQUENCE IF NOT EXISTS public.pulse_server_rev_seq
  AS bigint
  START WITH 1
  INCREMENT BY 1
  NO MAXVALUE
  NO CYCLE;

REVOKE ALL ON SEQUENCE public.pulse_server_rev_seq FROM PUBLIC, anon, authenticated;

-- Assigns a unique, monotonically increasing server_rev on pulse_writings writes.
CREATE OR REPLACE FUNCTION public.bump_pulse_server_rev()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.server_rev := nextval('public.pulse_server_rev_seq');
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.bump_pulse_server_rev() FROM PUBLIC, anon, authenticated;

-- Rejects self-loops and multi-node cycles in pulse_topics.alias_of (ADR 010).
CREATE OR REPLACE FUNCTION public.guard_pulse_topics_alias_cycle()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
DECLARE
  v_has_cycle boolean;
BEGIN
  IF NEW.alias_of IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.alias_of = NEW.id THEN
    RAISE EXCEPTION 'pulse_topics alias_of self-loop is not allowed for topic "%"', NEW.id
      USING ERRCODE = '23514';
  END IF;

  WITH RECURSIVE alias_chain (id, alias_of, depth) AS (
    SELECT t.id, t.alias_of, 1
    FROM public.pulse_topics AS t
    WHERE t.id = NEW.alias_of

    UNION ALL

    SELECT parent.id, parent.alias_of, c.depth + 1
    FROM alias_chain AS c
    INNER JOIN public.pulse_topics AS parent
      ON parent.id = c.alias_of
    WHERE c.alias_of IS NOT NULL
      AND c.depth < 100
  )
  SELECT EXISTS (
    SELECT 1
    FROM alias_chain
    WHERE id = NEW.id OR alias_of = NEW.id
  )
  INTO v_has_cycle;

  IF v_has_cycle THEN
    RAISE EXCEPTION 'pulse_topics alias_of cycle detected for topic "%"', NEW.id
      USING ERRCODE = '23514';
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.guard_pulse_topics_alias_cycle() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Tables
-- ---------------------------------------------------------------------------

-- 2.1 pulse_topics (server-managed versioned editorial taxonomy; ADR 010)
CREATE TABLE public.pulse_topics (
  id text PRIMARY KEY CHECK (char_length(btrim(id)) > 0),
  label text NOT NULL CHECK (char_length(btrim(label)) > 0),
  description text NULL,
  active boolean NOT NULL DEFAULT true,
  alias_of text NULL REFERENCES public.pulse_topics(id),
  version integer NOT NULL CHECK (version >= 1),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TRIGGER trg_pulse_topics_guard_alias_cycle
  BEFORE INSERT OR UPDATE OF alias_of ON public.pulse_topics
  FOR EACH ROW
  EXECUTE FUNCTION public.guard_pulse_topics_alias_cycle();

-- 2.2 pulse_questions (server-managed question pool)
CREATE TABLE public.pulse_questions (
  id text PRIMARY KEY CHECK (char_length(btrim(id)) > 0),
  prompt text NOT NULL CHECK (char_length(btrim(prompt)) > 0),
  family text NOT NULL CHECK (family IN ('self_reflection', 'societal')),
  default_topic_id text NULL REFERENCES public.pulse_topics(id),
  locale text NOT NULL DEFAULT 'en' CHECK (char_length(btrim(locale)) > 0),
  active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL,
  version integer NOT NULL CHECK (version >= 1),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_pulse_questions_active_sort
  ON public.pulse_questions (active, sort_order);

-- 2.3 pulse_writings (owner-only encrypted writings; RPC-only writes per ADR 013)
CREATE TABLE public.pulse_writings (
  id uuid PRIMARY KEY,
  author_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  question_id text NULL REFERENCES public.pulse_questions(id),
  body_ciphertext text NOT NULL,
  body_nonce text NOT NULL,
  cipher_version integer NOT NULL DEFAULT 1 CHECK (cipher_version >= 1),
  week_key date NOT NULL,
  revision integer NOT NULL DEFAULT 1 CHECK (revision >= 1),
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  deleted_at timestamptz NULL,
  server_rev bigint NOT NULL
);

CREATE INDEX idx_pulse_writings_author_server_rev
  ON public.pulse_writings (author_id, server_rev);

CREATE INDEX idx_pulse_writings_author_week_deleted
  ON public.pulse_writings (author_id, week_key, deleted_at);

CREATE TRIGGER trg_pulse_writings_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.pulse_writings
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_pulse_server_rev();

-- 2.4 pulse_key_envelopes (client-wrapped recovery DEK envelope; ADR 009)
CREATE TABLE public.pulse_key_envelopes (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  wrapped_dek_ciphertext text NOT NULL,
  wrapped_dek_nonce text NOT NULL,
  kdf_alg text NOT NULL,
  kdf_params_json jsonb NOT NULL,
  kdf_salt text NOT NULL,
  envelope_version integer NOT NULL DEFAULT 1 CHECK (envelope_version >= 1),
  updated_at timestamptz NOT NULL DEFAULT now()
);

-- 2.5 pulse_classifications (internal; service_role only)
CREATE TABLE public.pulse_classifications (
  writing_id uuid NOT NULL REFERENCES public.pulse_writings(id) ON DELETE CASCADE,
  revision integer NOT NULL CHECK (revision >= 1),
  topic_ids text[] NOT NULL,
  region_code text NOT NULL,
  classified_at timestamptz NOT NULL,
  deleted_flag boolean NOT NULL DEFAULT false,
  PRIMARY KEY (writing_id, revision)
);

-- 2.6 pulse_aggregates (internal; service_role only; ADR 011)
CREATE TABLE public.pulse_aggregates (
  topic_id text NOT NULL,
  region_code text NOT NULL,
  region_level text NOT NULL CHECK (region_level IN ('region', 'country')),
  period_key text NOT NULL,
  contributor_count integer NOT NULL,
  writing_count integer NOT NULL,
  updated_at timestamptz NOT NULL,
  PRIMARY KEY (topic_id, region_code, period_key)
);

-- 2.7 pulse_rate_limits (internal; service_role only)
CREATE TABLE public.pulse_rate_limits (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  window_start timestamptz NOT NULL,
  request_count integer NOT NULL,
  PRIMARY KEY (user_id, window_start)
);

-- ---------------------------------------------------------------------------
-- 3. Row Level Security and deny-by-default privileges
-- ---------------------------------------------------------------------------

ALTER TABLE public.pulse_topics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_questions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_writings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_key_envelopes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_classifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_aggregates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pulse_rate_limits ENABLE ROW LEVEL SECURITY;

-- Deny-by-default: revoke all inherited privileges before explicit minimal grants.
REVOKE ALL ON TABLE
  public.pulse_topics,
  public.pulse_questions,
  public.pulse_writings,
  public.pulse_key_envelopes,
  public.pulse_classifications,
  public.pulse_aggregates,
  public.pulse_rate_limits
  FROM PUBLIC, anon, authenticated;

-- Read-only catalog grants for authenticated users.
GRANT SELECT ON TABLE
  public.pulse_topics,
  public.pulse_questions
  TO authenticated;

CREATE POLICY pulse_topics_select_authenticated
  ON public.pulse_topics FOR SELECT TO authenticated
  USING (true);

CREATE POLICY pulse_questions_select_authenticated
  ON public.pulse_questions FOR SELECT TO authenticated
  USING (true);

-- Owner-only SELECT on pulse_writings; NO direct INSERT/UPDATE/DELETE grants (ADR 013).
GRANT SELECT ON TABLE public.pulse_writings TO authenticated;

CREATE POLICY pulse_writings_select_own
  ON public.pulse_writings FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = author_id);

-- Owner-only SELECT, INSERT, UPDATE on pulse_key_envelopes (ADR 009).
GRANT SELECT, INSERT, UPDATE ON TABLE public.pulse_key_envelopes TO authenticated;

CREATE POLICY pulse_key_envelopes_select_own
  ON public.pulse_key_envelopes FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY pulse_key_envelopes_insert_own
  ON public.pulse_key_envelopes FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

CREATE POLICY pulse_key_envelopes_update_own
  ON public.pulse_key_envelopes FOR UPDATE TO authenticated
  USING ((SELECT auth.uid()) = user_id)
  WITH CHECK ((SELECT auth.uid()) = user_id);

-- Note: pulse_classifications, pulse_aggregates, and pulse_rate_limits have
-- NO grants or policies for anon or authenticated (service_role only).

-- ---------------------------------------------------------------------------
-- 4. Incremental catalog RPC (authenticated only)
-- ---------------------------------------------------------------------------

-- Returns questions and topics with version > since_v, including retired topics
-- (active = false, alias_of IS NOT NULL) so clients resolve alias chains offline.
CREATE OR REPLACE FUNCTION public.pulse_catalog(
  p_questions_since_v integer DEFAULT 0,
  p_topics_since_v integer DEFAULT 0
)
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'questions', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', q.id,
          'prompt', q.prompt,
          'family', q.family,
          'default_topic_id', q.default_topic_id,
          'locale', q.locale,
          'active', q.active,
          'sort_order', q.sort_order,
          'version', q.version,
          'synced_at', to_char(q.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
        )
        ORDER BY q.sort_order, q.id
      )
      FROM public.pulse_questions AS q
      WHERE q.version > COALESCE(p_questions_since_v, 0)
    ), '[]'::jsonb),
    'topics', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', t.id,
          'label', t.label,
          'description', t.description,
          'active', t.active,
          'alias_of', t.alias_of,
          'version', t.version,
          'synced_at', to_char(t.updated_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"')
        )
        ORDER BY t.id
      )
      FROM public.pulse_topics AS t
      WHERE t.version > COALESCE(p_topics_since_v, 0)
    ), '[]'::jsonb),
    'questions_version', COALESCE((SELECT max(version) FROM public.pulse_questions), 0),
    'topics_version', COALESCE((SELECT max(version) FROM public.pulse_topics), 0)
  );
$$;

REVOKE ALL ON FUNCTION public.pulse_catalog(integer, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pulse_catalog(integer, integer) TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. Initial `en` catalog seed (idempotent; mirrored in assets/pulse/catalog.json)
-- ---------------------------------------------------------------------------

INSERT INTO public.pulse_topics (id, label, description, active, alias_of, version, updated_at)
VALUES
  ('work-purpose', 'Work & Purpose', 'Career, meaning, ambition, and daily work life', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('relationships', 'Relationships', 'Family, friendships, intimacy, and connection', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('mental-health', 'Mental Health', 'Emotional wellbeing, stress, anxiety, and resilience', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('community', 'Community', 'Belonging, neighborhood ties, and civic participation', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('technology', 'Technology', 'Digital habits, AI, social media, and attention', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('economy', 'Economy', 'Cost of living, financial security, and opportunity', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('climate', 'Climate & Environment', 'Weather, sustainability, and ecological shifts', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('identity', 'Identity', 'Values, self-understanding, culture, and life transitions', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('habits-growth', 'Habits & Growth', 'Routines, discipline, learning, and personal momentum', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('rest-balance', 'Rest & Balance', 'Sleep, recovery, boundaries, and slowing down', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('health', 'Physical Health', 'Energy, movement, nutrition, and caring for the body', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('society-culture', 'Society & Culture', 'Shared norms, public conversation, and generational change', true, NULL, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.pulse_questions (id, prompt, family, default_topic_id, locale, active, sort_order, version, updated_at)
VALUES
  ('q-sr-01', 'What small routine anchored your week, even on the hard days?', 'self_reflection', 'habits-growth', 'en', true, 1, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-sr-02', 'Where do you feel most drained right now, and what kind of rest would actually help?', 'self_reflection', 'rest-balance', 'en', true, 2, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-sr-03', 'What thought kept returning to you this week, and what might it be trying to tell you?', 'self_reflection', 'mental-health', 'en', true, 3, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-sr-04', 'Who made you feel understood recently, or where are you longing for deeper connection?', 'self_reflection', 'relationships', 'en', true, 4, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-sr-05', 'When did your effort feel genuinely meaningful this week?', 'self_reflection', 'work-purpose', 'en', true, 5, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-sr-06', 'What value are you trying to live closer to right now?', 'self_reflection', 'identity', 'en', true, 6, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-01', 'How is technology or constant connectivity changing the way you pay attention to life?', 'societal', 'technology', 'en', true, 7, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-02', 'What makes a neighborhood or community feel trustworthy and supportive to you?', 'societal', 'community', 'en', true, 8, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-03', 'How are everyday economic pressures shaping the choices you and the people around you make?', 'societal', 'economy', 'en', true, 9, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-04', 'Where are you noticing environmental or climate changes in your daily surroundings?', 'societal', 'climate', 'en', true, 10, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-05', 'What makes it easier—or harder—to stay physically well in the world you live in?', 'societal', 'health', 'en', true, 11, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z'),
  ('q-soc-06', 'What unspoken expectation in your culture or generation feels ready to evolve?', 'societal', 'society-culture', 'en', true, 12, 1, TIMESTAMPTZ '2026-12-30T00:00:00Z')
ON CONFLICT (id) DO NOTHING;

COMMIT;
