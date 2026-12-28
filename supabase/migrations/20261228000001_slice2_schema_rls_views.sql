-- Slice 2 (S2-3): Supabase PostgreSQL schema, triggers, RLS, and sanitized public views.
-- Sync RPCs (sync_push/sync_pull/claim_account_merge) belong to S2-4/S2-5.
-- Edge Functions (bind-device-identity/claim-account/delete-cloud-account) belong to S2-6.

-- ---------------------------------------------------------------------------
-- 1. Monotonic server revision sequence and trigger functions
-- ---------------------------------------------------------------------------

CREATE SEQUENCE IF NOT EXISTS public.sync_rev_seq
  AS bigint
  START WITH 1
  INCREMENT BY 1
  NO MAXVALUE
  NO CYCLE;

REVOKE ALL ON SEQUENCE public.sync_rev_seq FROM PUBLIC, anon, authenticated;

-- Assigns a unique, monotonically increasing server_rev on every insert or update.
CREATE OR REPLACE FUNCTION public.bump_server_rev()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = ''
AS $$
BEGIN
  NEW.server_rev := nextval('public.sync_rev_seq');
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.bump_server_rev() FROM PUBLIC, anon, authenticated;

-- Creates a default anonymous profile row whenever a new auth.users row is inserted.
CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.profiles (
    user_id,
    visibility_tier,
    created_at,
    updated_at
  )
  VALUES (
    NEW.id,
    'anonymous',
    now(),
    now()
  )
  ON CONFLICT (user_id) DO NOTHING;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.handle_new_auth_user() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Tables (no cross-table FKs between sync entity tables; user_id only)
-- ---------------------------------------------------------------------------

-- 2.1 profiles
CREATE TABLE public.profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  visibility_tier text NOT NULL DEFAULT 'anonymous'
    CHECK (visibility_tier IN ('anonymous', 'public')),
  primary_device_key text NULL,
  display_handle text NULL,
  anonymous_id text NULL,
  public_key_fingerprint text NULL,
  merged_into_user_id uuid NULL REFERENCES public.profiles(user_id),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  server_rev bigint NOT NULL
);

CREATE INDEX idx_profiles_user_server_rev
  ON public.profiles (user_id, server_rev);

-- 2.2 device_identities
CREATE TABLE public.device_identities (
  public_key_b64 text PRIMARY KEY
    CHECK (char_length(public_key_b64) = 43),
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  anonymous_id text NOT NULL CHECK (char_length(btrim(anonymous_id)) > 0),
  public_key_fingerprint text NOT NULL CHECK (char_length(btrim(public_key_fingerprint)) > 0),
  display_handle text NOT NULL CHECK (char_length(btrim(display_handle)) > 0),
  is_primary boolean NOT NULL DEFAULT false,
  revoked_at timestamptz NULL,
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  server_rev bigint NOT NULL
);

-- At most one active (non-revoked) primary device per user.
CREATE UNIQUE INDEX idx_device_identities_one_active_primary
  ON public.device_identities (user_id)
  WHERE is_primary = true AND revoked_at IS NULL;

CREATE INDEX idx_device_identities_user_server_rev
  ON public.device_identities (user_id, server_rev);

-- 2.3 habits (constraints mirror lib/domain/models/habit_validation.dart)
CREATE TABLE public.habits (
  id text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 128),
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  title text NOT NULL
    CHECK (char_length(btrim(title)) BETWEEN 1 AND 60 AND title = btrim(title)),
  description text NULL
    CHECK (
      description IS NULL
      OR (
        char_length(description) <= 200
        AND char_length(btrim(description)) > 0
        AND description = btrim(description)
      )
    ),
  icon_key text NOT NULL
    CHECK (
      icon_key IN (
        'flame', 'run', 'book', 'water', 'meditate', 'gym',
        'code', 'sleep', 'bike', 'walk', 'music', 'journal'
      )
    ),
  color_key text NOT NULL
    CHECK (
      color_key IN (
        'ember', 'ocean', 'forest', 'sunset', 'violet', 'slate'
      )
    ),
  frequency_type text NOT NULL
    CHECK (frequency_type IN ('daily', 'weekly')),
  target_days_per_week integer NOT NULL,
  rest_days_per_week integer NOT NULL,
  initial_shields integer NOT NULL DEFAULT 1
    CHECK (initial_shields BETWEEN 0 AND 3),
  shields_remaining integer NOT NULL DEFAULT 1
    CHECK (shields_remaining BETWEEN 0 AND 3),
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  archived_at timestamptz NULL,
  deleted_at timestamptz NULL,
  server_rev bigint NOT NULL,
  CONSTRAINT habits_target_days_check CHECK (
    (frequency_type = 'daily' AND target_days_per_week = 7)
    OR (frequency_type = 'weekly' AND target_days_per_week BETWEEN 1 AND 6)
  ),
  CONSTRAINT habits_rest_days_check CHECK (
    rest_days_per_week = 7 - target_days_per_week
  )
);

CREATE INDEX idx_habits_user_server_rev
  ON public.habits (user_id, server_rev);

CREATE INDEX idx_habits_active_by_user
  ON public.habits (user_id)
  WHERE deleted_at IS NULL AND archived_at IS NULL;

-- 2.4 habit_pause_periods
CREATE TABLE public.habit_pause_periods (
  id text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 128),
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  habit_id text NOT NULL CHECK (char_length(habit_id) BETWEEN 1 AND 128),
  start_date date NOT NULL,
  end_date date NULL,
  started_at timestamptz NOT NULL,
  ended_at timestamptz NULL,
  created_at timestamptz NOT NULL,
  deleted_at timestamptz NULL,
  server_rev bigint NOT NULL,
  CONSTRAINT habit_pause_periods_date_order_check
    CHECK (end_date IS NULL OR end_date >= start_date)
);

CREATE INDEX idx_habit_pause_periods_user_server_rev
  ON public.habit_pause_periods (user_id, server_rev);

-- 2.5 check_ins (sync identity is (user_id, habit_id, local_date))
CREATE TABLE public.check_ins (
  id text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 128),
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  habit_id text NOT NULL CHECK (char_length(habit_id) BETWEEN 1 AND 128),
  local_date date NOT NULL,
  note text NULL
    CHECK (
      note IS NULL
      OR (
        char_length(note) <= 280
        AND char_length(btrim(note)) > 0
        AND note = btrim(note)
      )
    ),
  created_at timestamptz NOT NULL,
  updated_at timestamptz NOT NULL,
  deleted_at timestamptz NULL,
  server_rev bigint NOT NULL,
  UNIQUE (user_id, habit_id, local_date)
);

CREATE INDEX idx_check_ins_user_server_rev
  ON public.check_ins (user_id, server_rev);

-- 2.6 shield_usages (sync identity is (user_id, habit_id, covered_date))
CREATE TABLE public.shield_usages (
  id text PRIMARY KEY CHECK (char_length(id) BETWEEN 1 AND 128),
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  habit_id text NOT NULL CHECK (char_length(habit_id) BETWEEN 1 AND 128),
  covered_date date NOT NULL,
  reason text NOT NULL CHECK (reason IN ('missed_day', 'missed_week')),
  created_at timestamptz NOT NULL,
  deleted_at timestamptz NULL,
  server_rev bigint NOT NULL,
  UNIQUE (user_id, habit_id, covered_date)
);

CREATE INDEX idx_shield_usages_user_server_rev
  ON public.shield_usages (user_id, server_rev);

-- 2.7 badge_unlocks (catalog keys mirror lib/domain/badges/badge_catalog.dart)
CREATE TABLE public.badge_unlocks (
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  badge_id text NOT NULL CHECK (
    badge_id IN (
      'first_checkin',
      'streak_3',
      'streak_7',
      'streak_14',
      'streak_30',
      'streak_100',
      'shield_saver'
    )
  ),
  habit_id text NULL CHECK (habit_id IS NULL OR char_length(habit_id) BETWEEN 1 AND 128),
  unlocked_at timestamptz NOT NULL,
  server_rev bigint NOT NULL,
  PRIMARY KEY (user_id, badge_id)
);

CREATE INDEX idx_badge_unlocks_user_server_rev
  ON public.badge_unlocks (user_id, server_rev);

-- 2.8 sync_events (internal idempotency ledger; no client access)
CREATE TABLE public.sync_events (
  event_id text PRIMARY KEY CHECK (char_length(event_id) BETWEEN 1 AND 128),
  user_id uuid NOT NULL,
  entity_type text NOT NULL CHECK (
    entity_type IN (
      'habit',
      'habit_pause_period',
      'check_in',
      'shield_usage',
      'badge_unlock',
      'profile'
    )
  ),
  entity_id text NOT NULL CHECK (char_length(entity_id) BETWEEN 1 AND 128),
  result_status text NOT NULL CHECK (result_status IN ('applied', 'duplicate', 'rejected')),
  result_payload jsonb NULL,
  applied_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_sync_events_user_applied_at
  ON public.sync_events (user_id, applied_at);

-- 2.9 claim_merges (internal claim idempotency/audit; no client access)
CREATE TABLE public.claim_merges (
  idempotency_key text PRIMARY KEY CHECK (char_length(idempotency_key) BETWEEN 1 AND 128),
  source_user_id uuid NULL,
  target_user_id uuid NOT NULL,
  device_public_key text NOT NULL CHECK (char_length(device_public_key) BETWEEN 1 AND 128),
  status text NOT NULL,
  result jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz NULL
);

CREATE INDEX idx_claim_merges_target_user_id
  ON public.claim_merges (target_user_id);

-- ---------------------------------------------------------------------------
-- 3. Triggers
-- ---------------------------------------------------------------------------

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW
  EXECUTE FUNCTION public.handle_new_auth_user();

CREATE TRIGGER trg_profiles_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.profiles
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_device_identities_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.device_identities
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_habits_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.habits
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_habit_pause_periods_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.habit_pause_periods
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_check_ins_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.check_ins
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_shield_usages_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.shield_usages
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

CREATE TRIGGER trg_badge_unlocks_bump_server_rev
  BEFORE INSERT OR UPDATE ON public.badge_unlocks
  FOR EACH ROW
  EXECUTE FUNCTION public.bump_server_rev();

-- ---------------------------------------------------------------------------
-- 4. Row Level Security and privileges (RPC-only writes; default deny anon)
-- ---------------------------------------------------------------------------

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_identities ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_pause_periods ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.check_ins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shield_usages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.badge_unlocks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.claim_merges ENABLE ROW LEVEL SECURITY;

-- Revoke all client privileges on internal tables.
REVOKE ALL ON TABLE public.sync_events, public.claim_merges
  FROM PUBLIC, anon, authenticated;

-- Revoke direct write and default privileges on all 7 user-facing tables.
REVOKE ALL ON TABLE
  public.profiles,
  public.device_identities,
  public.habits,
  public.habit_pause_periods,
  public.check_ins,
  public.shield_usages,
  public.badge_unlocks
  FROM PUBLIC, anon, authenticated;

-- Grant SELECT-only to authenticated (includes anonymous Supabase Auth users).
GRANT SELECT ON TABLE
  public.profiles,
  public.device_identities,
  public.habits,
  public.habit_pause_periods,
  public.check_ins,
  public.shield_usages,
  public.badge_unlocks
  TO authenticated;

-- Owner-only SELECT policies for authenticated users.
CREATE POLICY profiles_select_own
  ON public.profiles FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY device_identities_select_own
  ON public.device_identities FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY habits_select_own
  ON public.habits FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY habit_pause_periods_select_own
  ON public.habit_pause_periods FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY check_ins_select_own
  ON public.check_ins FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY shield_usages_select_own
  ON public.shield_usages FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

CREATE POLICY badge_unlocks_select_own
  ON public.badge_unlocks FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- ---------------------------------------------------------------------------
-- 5. Sanitized public views (ADR 007; signed-in users only, security_barrier)
-- ---------------------------------------------------------------------------

-- Deliberately NOT security_invoker so signed-in users can read whitelisted
-- pseudonym fields across public owners while base tables stay owner-only.
CREATE VIEW public.public_profiles
WITH (security_barrier = true) AS
SELECT
  p.display_handle,
  p.anonymous_id,
  p.created_at
FROM public.profiles AS p
WHERE p.visibility_tier = 'public'
  AND p.merged_into_user_id IS NULL;

CREATE VIEW public.public_habits
WITH (security_barrier = true) AS
SELECT
  h.id AS habit_id,
  p.display_handle,
  h.title,
  h.icon_key,
  h.color_key,
  h.frequency_type,
  h.target_days_per_week
FROM public.habits AS h
INNER JOIN public.profiles AS p
  ON p.user_id = h.user_id
WHERE p.visibility_tier = 'public'
  AND p.merged_into_user_id IS NULL
  AND h.deleted_at IS NULL
  AND h.archived_at IS NULL;

REVOKE ALL ON public.public_profiles, public.public_habits FROM PUBLIC, anon;
GRANT SELECT ON public.public_profiles, public.public_habits TO authenticated;
