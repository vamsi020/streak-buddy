-- Spec 005 (G1): Habit Groups schema, membership-scoped RLS, and privileges.
--
-- Companion ADR: 015 (group check-ins are derived from a linked personal habit).
--
-- Scope: six additive tables, their constraints/indexes and RLS policies only.
-- Out of scope (G3/G4): all group RPCs, the check_ins projection trigger,
-- groups_pull, claim merge, and cloud deletion. All group RPCs added later must
-- be `authenticated`, `SECURITY DEFINER`, `SET search_path = ''`, use the same
-- device checks as sync_push (`public._sync_require_auth_context`), and take
-- `display_handle` from `public.profiles`, never from the caller.
--
-- Privacy: zero columns or FKs referencing Pulse tables; personal habit title,
-- ID, and notes never appear in any group table. `habit_group_links` is readable
-- only by its own user, `habit_group_invites` only by the active group owner,
-- and `habit_group_join_attempts` only by service_role.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Tables (no references to any Pulse table, no personal habit details)
-- ---------------------------------------------------------------------------

CREATE TABLE public.habit_groups (
  id uuid PRIMARY KEY,
  name text NOT NULL
    CHECK (char_length(btrim(name)) BETWEEN 1 AND 48 AND name = btrim(name)),
  shared_habit_title text NOT NULL
    CHECK (
      char_length(btrim(shared_habit_title)) BETWEEN 1 AND 60
      AND shared_habit_title = btrim(shared_habit_title)
    ),
  frequency text NOT NULL CHECK (frequency IN ('daily', 'weekly')),
  weekly_target integer NOT NULL,
  max_members integer NOT NULL DEFAULT 8 CHECK (max_members = 8),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  CONSTRAINT habit_groups_weekly_target_check CHECK (
    (frequency = 'daily' AND weekly_target = 7)
    OR (frequency = 'weekly' AND weekly_target BETWEEN 1 AND 6)
  )
);

CREATE TABLE public.habit_group_members (
  id uuid PRIMARY KEY,
  group_id uuid NOT NULL REFERENCES public.habit_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  -- Pseudonymous display handle copied from the server profile by RPC only.
  display_handle text NOT NULL
    CHECK (
      char_length(btrim(display_handle)) BETWEEN 1 AND 64
      AND display_handle = btrim(display_handle)
    ),
  role text NOT NULL CHECK (role IN ('owner', 'member')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  joined_date date NOT NULL,
  left_at timestamptz NULL,
  left_date date NULL,
  CONSTRAINT habit_group_members_left_pair_check CHECK (
    (left_at IS NULL) = (left_date IS NULL)
    AND (left_date IS NULL OR left_date >= joined_date)
  )
);

-- One active membership row per (group_id, user_id); rejoining adds a row.
CREATE UNIQUE INDEX idx_habit_group_members_one_active
  ON public.habit_group_members (group_id, user_id)
  WHERE left_at IS NULL;

-- At most one active owner per group (ownership passes before the old owner leaves).
CREATE UNIQUE INDEX idx_habit_group_members_one_active_owner
  ON public.habit_group_members (group_id)
  WHERE left_at IS NULL AND role = 'owner';

CREATE INDEX idx_habit_group_members_active_user
  ON public.habit_group_members (user_id, joined_at)
  WHERE left_at IS NULL;

CREATE INDEX idx_habit_group_members_group_joined
  ON public.habit_group_members (group_id, joined_at, id);

-- Own links only: habit_id is a client UUID validated by the linkable-habit
-- check in G3 RPCs (own, synced, active, not a reflection habit). Intentionally
-- no FK to public.habits and no stored habit title, description, or notes.
CREATE TABLE public.habit_group_links (
  group_id uuid NOT NULL REFERENCES public.habit_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  habit_id text NOT NULL CHECK (char_length(habit_id) BETWEEN 1 AND 128),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, user_id)
);

-- Server cache derived by the G4 check_ins projection trigger (ADR 015).
-- tombstoned by deleted_at on undo; never written by clients.
CREATE TABLE public.habit_group_checkins (
  group_id uuid NOT NULL REFERENCES public.habit_groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  local_date date NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now(),
  deleted_at timestamptz NULL,
  PRIMARY KEY (group_id, user_id, local_date)
);

CREATE INDEX idx_habit_group_checkins_group_date_active
  ON public.habit_group_checkins (group_id, local_date)
  WHERE deleted_at IS NULL;

-- 8-char Crockford Base32 (excludes I, L, O, U), 7-day revocable invite.
CREATE TABLE public.habit_group_invites (
  code text PRIMARY KEY CHECK (code ~ '^[0-9A-HJKMNP-TV-Z]{8}$'),
  group_id uuid NOT NULL REFERENCES public.habit_groups(id) ON DELETE CASCADE,
  created_by uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX idx_habit_group_invites_group ON public.habit_group_invites (group_id);
CREATE INDEX idx_habit_group_invites_created_by
  ON public.habit_group_invites (created_by);

-- Rate-limit counter (>10 join attempts per 10 minutes); service_role only.
CREATE TABLE public.habit_group_join_attempts (
  user_id uuid NOT NULL REFERENCES public.profiles(user_id) ON DELETE CASCADE,
  window_start timestamptz NOT NULL,
  attempt_count integer NOT NULL DEFAULT 1 CHECK (attempt_count > 0),
  PRIMARY KEY (user_id, window_start)
);

-- ---------------------------------------------------------------------------
-- 2. SECURITY DEFINER membership helpers (avoid RLS policy recursion)
-- ---------------------------------------------------------------------------

-- Returns true only when auth.uid() has an active membership row in p_group_id.
CREATE OR REPLACE FUNCTION public._habit_group_is_active_member(p_group_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = p_group_id
      AND m.user_id = auth.uid()
      AND m.left_at IS NULL
  );
$$;

-- Returns true only when auth.uid() is the active owner of p_group_id.
CREATE OR REPLACE FUNCTION public._habit_group_is_owner(p_group_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = p_group_id
      AND m.user_id = auth.uid()
      AND m.left_at IS NULL
      AND m.role = 'owner'
  );
$$;

REVOKE ALL ON FUNCTION
  public._habit_group_is_active_member(uuid),
  public._habit_group_is_owner(uuid)
FROM PUBLIC, anon, authenticated;

-- RLS policy expressions run with the caller's privileges, so `authenticated`
-- needs EXECUTE on these STABLE SECURITY DEFINER boolean helpers. They only
-- answer membership/ownership for auth.uid() and expose no other rows.
GRANT EXECUTE ON FUNCTION
  public._habit_group_is_active_member(uuid),
  public._habit_group_is_owner(uuid)
TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. RLS and deny-by-default privileges (RPC/trigger writes only)
-- ---------------------------------------------------------------------------

ALTER TABLE public.habit_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_group_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_group_checkins ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_group_invites ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.habit_group_join_attempts ENABLE ROW LEVEL SECURITY;

-- Supabase local grants ALL on new relations by default: revoke first, then
-- grant SELECT-only where membership/ownership allows reads.
REVOKE ALL ON TABLE
  public.habit_groups,
  public.habit_group_members,
  public.habit_group_links,
  public.habit_group_checkins,
  public.habit_group_invites,
  public.habit_group_join_attempts
FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE
  public.habit_groups,
  public.habit_group_members,
  public.habit_group_links,
  public.habit_group_checkins,
  public.habit_group_invites
TO authenticated;

-- Active members read their group, all of its member rows (including left rows
-- so history can determine required members), and its active/tombstoned
-- check-in dates. Non-members read nothing.
CREATE POLICY habit_groups_select_active_member
  ON public.habit_groups FOR SELECT TO authenticated
  USING (
    deleted_at IS NULL
    AND public._habit_group_is_active_member(id)
  );

CREATE POLICY habit_group_members_select_active_member
  ON public.habit_group_members FOR SELECT TO authenticated
  USING (public._habit_group_is_active_member(group_id));

CREATE POLICY habit_group_checkins_select_active_member
  ON public.habit_group_checkins FOR SELECT TO authenticated
  USING (public._habit_group_is_active_member(group_id));

-- Only the link's own user can read it; never visible to other group members.
CREATE POLICY habit_group_links_select_own
  ON public.habit_group_links FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

-- Only the active group owner reads invites (including revoked ones).
CREATE POLICY habit_group_invites_select_owner
  ON public.habit_group_invites FOR SELECT TO authenticated
  USING (public._habit_group_is_owner(group_id));

-- habit_group_join_attempts intentionally has no policy for anon/authenticated
-- and no table privileges beyond service_role: rate-limit state is internal.

COMMIT;
