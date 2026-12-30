-- Spec 005 (G3): Habit Groups management and invite RPCs.
--
-- Companion ADR: 015 (group check-ins are derived from a linked personal habit).
--
-- Scope (G3 only):
--   create_habit_group, join_habit_group, set_habit_group_link,
--   leave_habit_group, update_habit_group, create_habit_group_invite,
--   revoke_habit_group_invite.
--
-- Out of scope (G4): groups_pull, the check_ins -> habit_group_checkins
-- projection trigger, claim merge, and cloud deletion.
--
-- Every public RPC is `authenticated`, SECURITY DEFINER, SET search_path = '',
-- calls public._sync_require_auth_context(key) first (same auth/device checks as
-- sync_push/sync_pull), and reads `display_handle` from public.profiles (never
-- from caller input). Direct table writes remain denied by G1 privileges/RLS.
--
-- Error codes: shared sync codes (auth_required, account_merged,
-- device_key_not_bound, invalid_payload, internal_error) plus group codes
-- (invite_not_found, invite_expired, group_full, habit_not_linkable,
-- not_member, not_owner, rate_limited). Errors use P0001 so existing client
-- error mapping applies.
--
-- Stable return JSON contracts:
--   create_habit_group        -> {"group_id": text, "member_id": text}
--   join_habit_group          -> {"group_id": text, "member_id": text}
--   set_habit_group_link      -> {"group_id": text, "habit_id": text}
--   leave_habit_group         -> {"group_id": text, "left": true,
--                                 "deleted": boolean,
--                                 "new_owner_user_id": text|null}
--   update_habit_group        -> {"group_id": text, "updated_at": ISO-8601 UTC}
--   create_habit_group_invite -> {"code": text, "group_id": text,
--                                 "expires_at": ISO-8601 UTC}
--   revoke_habit_group_invite -> {"code": text, "revoked_at": ISO-8601 UTC}
--
-- Concurrency:
--   * join_habit_group takes a transaction-scoped advisory lock keyed by the
--     caller (serializes same-user attempts/idempotency) and then locks the
--     group row FOR UPDATE (serializes capacity checks across users), so two
--     concurrent joins for the last place cannot exceed max_members.
--   * leave/update/invite/revoke/link all lock the group row first, keeping a
--     single lock order and avoiding deadlocks with concurrent joins/leaves.
--
-- Privacy: no columns or FKs reference Pulse tables; personal habit titles,
-- IDs, and notes never appear in any returned group payload, and other
-- members' links are never read or returned here.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Internal helpers (not callable by PUBLIC, anon, authenticated)
-- ---------------------------------------------------------------------------

-- Parses a UUID supplied as wire text, raising invalid_payload on malformed
-- values (the RPCs accept group_id as text so PostgREST clients always get
-- the frozen error code instead of a raw 22P02 cast failure).
CREATE OR REPLACE FUNCTION public._habit_group_parse_uuid(p_raw text)
RETURNS uuid
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_uuid uuid;
BEGIN
  IF p_raw IS NULL
    OR p_raw !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  v_uuid := p_raw::uuid;
  RETURN v_uuid;
END;
$$;

-- A linkable habit is the caller's own, present server-side (synced), active
-- (not archived or tombstoned), and not a reflection habit (spec 006).
CREATE OR REPLACE FUNCTION public._habit_group_is_linkable_habit(
  p_user_id uuid,
  p_habit_id text
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.habits AS h
    WHERE h.id = p_habit_id
      AND h.user_id = p_user_id
      AND h.deleted_at IS NULL
      AND h.archived_at IS NULL
      AND h.habit_kind <> 'reflection'
  );
$$;

-- Generates an 8-character Crockford Base32 invite code (32^8 codes).
-- Each code unit is derived from one independent CSPRNG byte from
-- gen_random_uuid(); 256 is divisible by 32, so the mapping is uniform.
CREATE OR REPLACE FUNCTION public._habit_group_generate_invite_code()
RETURNS text
LANGUAGE plpgsql
VOLATILE
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_alphabet CONSTANT text := '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  v_bytes bytea;
  v_code text := '';
  v_i integer;
BEGIN
  v_bytes := pg_catalog.uuid_send(pg_catalog.gen_random_uuid());
  FOR v_i IN 0..7 LOOP
    v_code := v_code || substr(v_alphabet, (get_byte(v_bytes, v_i) % 32) + 1, 1);
  END LOOP;
  RETURN v_code;
END;
$$;

REVOKE ALL ON FUNCTION
  public._habit_group_parse_uuid(text),
  public._habit_group_is_linkable_habit(uuid, text),
  public._habit_group_generate_invite_code()
FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. create_habit_group
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_habit_group(
  key text,
  name text,
  title text,
  frequency text,
  target integer,
  habit_id text,
  local_date text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_name text;
  v_title text;
  v_frequency text;
  v_target integer;
  v_habit_id text;
  v_date date;
  v_display_handle text;
  v_now timestamptz;
  v_group_id uuid;
  v_member_id uuid;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_name := name;
  v_title := title;
  v_frequency := frequency;
  v_target := target;
  v_habit_id := habit_id;

  -- Mirror the schema CHECKs and Dart validators exactly (ASCII btrim)
  IF v_name IS NULL
    OR char_length(btrim(v_name)) NOT BETWEEN 1 AND 48
    OR v_name <> btrim(v_name) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_title IS NULL
    OR char_length(btrim(v_title)) NOT BETWEEN 1 AND 60
    OR v_title <> btrim(v_title) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_frequency IS NULL OR v_frequency NOT IN ('daily', 'weekly') THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_target IS NULL
    OR (v_frequency = 'daily' AND v_target <> 7)
    OR (v_frequency = 'weekly' AND v_target NOT BETWEEN 1 AND 6) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  v_date := public._sync_parse_date(local_date);

  IF NOT public._habit_group_is_linkable_habit(v_user_id, v_habit_id) THEN
    RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE = 'P0001';
  END IF;

  -- display_handle is always server-profile authoritative, never caller input.
  v_display_handle := v_profile.display_handle;
  IF v_display_handle IS NULL
    OR char_length(btrim(v_display_handle)) NOT BETWEEN 1 AND 64
    OR v_display_handle <> btrim(v_display_handle) THEN
    RAISE EXCEPTION 'internal_error' USING ERRCODE = 'P0001';
  END IF;

  v_now := clock_timestamp();
  v_group_id := gen_random_uuid();
  v_member_id := gen_random_uuid();

  INSERT INTO public.habit_groups (
    id, name, shared_habit_title, frequency, weekly_target, max_members,
    created_at, updated_at, deleted_at
  ) VALUES (
    v_group_id, v_name, v_title, v_frequency, v_target, 8,
    v_now, v_now, NULL
  );

  INSERT INTO public.habit_group_members (
    id, group_id, user_id, display_handle, role, joined_at, joined_date
  ) VALUES (
    v_member_id, v_group_id, v_user_id, v_display_handle, 'owner', v_now, v_date
  );

  INSERT INTO public.habit_group_links (
    group_id, user_id, habit_id, created_at, updated_at
  ) VALUES (
    v_group_id, v_user_id, v_habit_id, v_now, v_now
  );

  RETURN jsonb_build_object(
    'group_id', v_group_id::text,
    'member_id', v_member_id::text
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. join_habit_group
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.join_habit_group(
  key text,
  code text,
  habit_id text,
  local_date text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_code text;
  v_habit_id text;
  v_date date;
  v_now timestamptz;
  v_invite_group_id uuid;
  v_invite public.habit_group_invites;
  v_group public.habit_groups;
  v_member public.habit_group_members;
  v_new_member_id uuid;
  v_member_count integer;
  v_display_handle text;
  v_attempts integer;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_code := code;
  v_habit_id := habit_id;

  -- Input validation
  IF v_code IS NULL OR v_code !~ '^[0-9A-HJKMNP-TV-Z]{8}$' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  v_date := public._sync_parse_date(local_date);

  -- Serialize this caller's join attempts (rate limit + idempotency).
  PERFORM pg_advisory_xact_lock(
    hashtextextended('habit_group_join:' || v_user_id::text, 0)
  );

  v_now := clock_timestamp();

  -- Sliding 10-minute rate limit: >10 attempts inside any 10-minute window are
  -- rejected. Rows are keyed (user_id, window_start=attempt timestamp) and
  -- aggregated with attempt_count. The caller advisory lock above serializes
  -- concurrent updates for the same user.
  DELETE FROM public.habit_group_join_attempts AS a
  WHERE a.user_id = v_user_id
    AND a.window_start <= v_now - interval '10 minutes';

  SELECT COALESCE(sum(a.attempt_count), 0) INTO v_attempts
  FROM public.habit_group_join_attempts AS a
  WHERE a.user_id = v_user_id
    AND a.window_start > v_now - interval '10 minutes';

  IF v_attempts >= 10 THEN
    RAISE EXCEPTION 'rate_limited' USING ERRCODE = 'P0001';
  END IF;

  INSERT INTO public.habit_group_join_attempts (
    user_id, window_start, attempt_count
  ) VALUES (
    v_user_id, v_now, 1
  )
  ON CONFLICT (user_id, window_start)
  DO UPDATE SET attempt_count =
    public.habit_group_join_attempts.attempt_count + 1;

  -- Resolve the invite's group, then lock the group row first and re-read the
  -- invite under lock. This shares the group -> invite lock order with revoke
  -- and sees a concurrent revocation that committed while we waited.
  SELECT i.group_id INTO v_invite_group_id
  FROM public.habit_group_invites AS i
  WHERE i.code = v_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_group
  FROM public.habit_groups AS g
  WHERE g.id = v_invite_group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_invite
  FROM public.habit_group_invites AS i
  WHERE i.code = v_code
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  -- Expired or revoked invites both report invite_expired before any
  -- idempotent success, so dead codes are always rejected.
  IF v_invite.revoked_at IS NOT NULL OR v_invite.expires_at <= v_now THEN
    RAISE EXCEPTION 'invite_expired' USING ERRCODE = 'P0001';
  END IF;

  -- Idempotent no-op for callers already active in this group, including when
  -- the group is at capacity; never creates duplicate active memberships.
  SELECT * INTO v_member
  FROM public.habit_group_members AS m
  WHERE m.group_id = v_group.id
    AND m.user_id = v_user_id
    AND m.left_at IS NULL;

  IF FOUND THEN
    RETURN jsonb_build_object(
      'group_id', v_group.id::text,
      'member_id', v_member.id::text
    );
  END IF;

  IF NOT public._habit_group_is_linkable_habit(v_user_id, v_habit_id) THEN
    RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE = 'P0001';
  END IF;

  v_display_handle := v_profile.display_handle;
  IF v_display_handle IS NULL
    OR char_length(btrim(v_display_handle)) NOT BETWEEN 1 AND 64
    OR v_display_handle <> btrim(v_display_handle) THEN
    RAISE EXCEPTION 'internal_error' USING ERRCODE = 'P0001';
  END IF;

  SELECT count(*) INTO v_member_count
  FROM public.habit_group_members AS m
  WHERE m.group_id = v_group.id
    AND m.left_at IS NULL;

  IF v_member_count >= v_group.max_members THEN
    RAISE EXCEPTION 'group_full' USING ERRCODE = 'P0001';
  END IF;

  v_new_member_id := gen_random_uuid();

  INSERT INTO public.habit_group_members (
    id, group_id, user_id, display_handle, role, joined_at, joined_date
  ) VALUES (
    v_new_member_id, v_group.id, v_user_id, v_display_handle, 'member',
    v_now, v_date
  );

  -- Rejoining after leaving reuses the (group_id, user_id) link row.
  INSERT INTO public.habit_group_links (
    group_id, user_id, habit_id, created_at, updated_at
  ) VALUES (
    v_group.id, v_user_id, v_habit_id, v_now, v_now
  )
  ON CONFLICT (group_id, user_id)
  DO UPDATE SET
    habit_id = EXCLUDED.habit_id,
    updated_at = v_now;

  RETURN jsonb_build_object(
    'group_id', v_group.id::text,
    'member_id', v_new_member_id::text
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. set_habit_group_link
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.set_habit_group_link(
  key text,
  group_id text,
  habit_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_group_id uuid;
  v_locked_group_id uuid;
  v_habit_id text;
  v_now timestamptz;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_group_id := public._habit_group_parse_uuid(group_id);

  v_habit_id := habit_id;
  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- Lock group first to serialize with leave/join/update.
  SELECT g.id INTO v_locked_group_id
  FROM public.habit_groups AS g
  WHERE g.id = v_group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  IF v_locked_group_id IS NULL THEN
    RAISE EXCEPTION 'not_member' USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = v_group_id
      AND m.user_id = v_user_id
      AND m.left_at IS NULL
  ) THEN
    RAISE EXCEPTION 'not_member' USING ERRCODE = 'P0001';
  END IF;

  IF NOT public._habit_group_is_linkable_habit(v_user_id, v_habit_id) THEN
    RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE = 'P0001';
  END IF;

  -- Only the caller's link changes; past habit_group_checkins stay untouched.
  v_now := clock_timestamp();
  INSERT INTO public.habit_group_links (
    group_id, user_id, habit_id, created_at, updated_at
  ) VALUES (
    v_group_id, v_user_id, v_habit_id, v_now, v_now
  )
  ON CONFLICT (group_id, user_id)
  DO UPDATE SET
    habit_id = EXCLUDED.habit_id,
    updated_at = v_now;

  RETURN jsonb_build_object(
    'group_id', v_group_id::text,
    'habit_id', v_habit_id
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. leave_habit_group
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.leave_habit_group(
  key text,
  group_id text,
  local_date text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_group_id uuid;
  v_date date;
  v_group public.habit_groups;
  v_member public.habit_group_members;
  v_next public.habit_group_members;
  v_now timestamptz;
  v_deleted boolean := false;
  v_new_owner_user_id uuid := NULL;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_group_id := public._habit_group_parse_uuid(group_id);
  v_date := public._sync_parse_date(local_date);

  SELECT * INTO v_group
  FROM public.habit_groups AS g
  WHERE g.id = v_group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_member' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_member
  FROM public.habit_group_members AS m
  WHERE m.group_id = v_group_id
    AND m.user_id = v_user_id
    AND m.left_at IS NULL
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_member' USING ERRCODE = 'P0001';
  END IF;

  IF v_date < v_member.joined_date THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  v_now := clock_timestamp();

  UPDATE public.habit_group_members AS m
  SET left_at = v_now,
      left_date = v_date
  WHERE m.id = v_member.id;

  -- The group's check-in history stays, and so does the caller's own link row
  -- so later personal check-in changes can still resolve historical dates.
  -- Rejoining upserts the link row if the member chooses another habit.

  IF v_member.role = 'owner' THEN
    -- Ownership passes to the longest-standing active member (joined_at, id).
    SELECT * INTO v_next
    FROM public.habit_group_members AS m
    WHERE m.group_id = v_group_id
      AND m.left_at IS NULL
      AND m.user_id <> v_user_id
    ORDER BY m.joined_at ASC, m.id ASC
    LIMIT 1
    FOR UPDATE;

    IF FOUND THEN
      UPDATE public.habit_group_members AS m
      SET role = 'owner'
      WHERE m.id = v_next.id;
      v_new_owner_user_id := v_next.user_id;
    ELSE
      -- No other active member: an empty group is deleted (cascades rows).
      DELETE FROM public.habit_groups AS g
      WHERE g.id = v_group_id;
      v_deleted := true;
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'group_id', v_group_id::text,
    'left', true,
    'deleted', v_deleted,
    'new_owner_user_id', CASE
      WHEN v_new_owner_user_id IS NULL THEN NULL
      ELSE v_new_owner_user_id::text
    END
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. update_habit_group
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.update_habit_group(
  key text,
  group_id text,
  name text,
  title text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_group_id uuid;
  v_locked_group_id uuid;
  v_name text;
  v_title text;
  v_now timestamptz;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_group_id := public._habit_group_parse_uuid(group_id);

  SELECT g.id INTO v_locked_group_id
  FROM public.habit_groups AS g
  WHERE g.id = v_group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  -- Owner-only; non-members and non-owners both get not_owner.
  IF v_locked_group_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = v_group_id
      AND m.user_id = v_user_id
      AND m.left_at IS NULL
      AND m.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0001';
  END IF;

  v_name := name;
  v_title := title;

  IF v_name IS NULL
    OR char_length(btrim(v_name)) NOT BETWEEN 1 AND 48
    OR v_name <> btrim(v_name) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_title IS NULL
    OR char_length(btrim(v_title)) NOT BETWEEN 1 AND 60
    OR v_title <> btrim(v_title) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- Frequency and weekly_target are immutable once created.
  v_now := clock_timestamp();
  UPDATE public.habit_groups AS g
  SET name = v_name,
      shared_habit_title = v_title,
      updated_at = v_now
  WHERE g.id = v_group_id
  RETURNING g.updated_at INTO v_now;

  RETURN jsonb_build_object(
    'group_id', v_group_id::text,
    'updated_at', public._sync_format_utc(v_now)
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 7. create_habit_group_invite
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.create_habit_group_invite(
  key text,
  group_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_group_id uuid;
  v_locked_group_id uuid;
  v_now timestamptz;
  v_expires_at timestamptz;
  v_code text;
  v_inserted_code text;
  v_try integer;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_group_id := public._habit_group_parse_uuid(group_id);

  SELECT g.id INTO v_locked_group_id
  FROM public.habit_groups AS g
  WHERE g.id = v_group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  IF v_locked_group_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = v_group_id
      AND m.user_id = v_user_id
      AND m.left_at IS NULL
      AND m.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0001';
  END IF;

  v_now := clock_timestamp();
  v_expires_at := v_now + interval '7 days';
  v_code := NULL;

  -- Retry on the vanishingly unlikely code collision.
  FOR v_try IN 1..10 LOOP
    v_inserted_code := NULL;
    v_code := public._habit_group_generate_invite_code();

    INSERT INTO public.habit_group_invites (
      code, group_id, created_by, expires_at, revoked_at, created_at
    ) VALUES (
      v_code, v_group_id, v_user_id, v_expires_at, NULL, v_now
    )
    ON CONFLICT (code) DO NOTHING
    RETURNING code INTO v_inserted_code;

    IF v_inserted_code IS NOT NULL THEN
      EXIT;
    END IF;
    v_code := NULL;
  END LOOP;

  IF v_code IS NULL THEN
    RAISE EXCEPTION 'internal_error' USING ERRCODE = 'P0001';
  END IF;

  RETURN jsonb_build_object(
    'code', v_code,
    'group_id', v_group_id::text,
    'expires_at', public._sync_format_utc(v_expires_at)
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 8. revoke_habit_group_invite
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.revoke_habit_group_invite(
  key text,
  code text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_code text;
  v_invite public.habit_group_invites;
  v_locked_group_id uuid;
  v_now timestamptz;
  v_revoked_at timestamptz;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  v_code := code;
  IF v_code IS NULL OR v_code !~ '^[0-9A-HJKMNP-TV-Z]{8}$' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- Look up the invite to find its group, then lock the group row before the
  -- invite row (consistent lock order with leave/group deletion).
  SELECT * INTO v_invite
  FROM public.habit_group_invites AS i
  WHERE i.code = v_code;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  SELECT g.id INTO v_locked_group_id
  FROM public.habit_groups AS g
  WHERE g.id = v_invite.group_id
    AND g.deleted_at IS NULL
  FOR UPDATE;

  IF v_locked_group_id IS NULL THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_invite
  FROM public.habit_group_invites AS i
  WHERE i.code = v_code
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'invite_not_found' USING ERRCODE = 'P0001';
  END IF;

  -- Only the active owner of the invite's group may revoke.
  IF NOT EXISTS (
    SELECT 1
    FROM public.habit_group_members AS m
    WHERE m.group_id = v_locked_group_id
      AND m.user_id = v_user_id
      AND m.left_at IS NULL
      AND m.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'not_owner' USING ERRCODE = 'P0001';
  END IF;

  -- Revoking an already-revoked code is an idempotent no-op returning the
  -- original revoked_at. A never-revoked expired code cannot be revoked.
  IF v_invite.revoked_at IS NOT NULL THEN
    v_revoked_at := v_invite.revoked_at;
  ELSE
    v_now := clock_timestamp();
    IF v_invite.expires_at <= v_now THEN
      RAISE EXCEPTION 'invite_expired' USING ERRCODE = 'P0001';
    END IF;

    UPDATE public.habit_group_invites AS i
    SET revoked_at = v_now
    WHERE i.code = v_code
    RETURNING i.revoked_at INTO v_revoked_at;
  END IF;

  RETURN jsonb_build_object(
    'code', v_code,
    'revoked_at', public._sync_format_utc(v_revoked_at)
  );
END;
$$;

-- ---------------------------------------------------------------------------
-- 9. Privileges: authenticated only, public RPCs and helpers never public
-- ---------------------------------------------------------------------------

REVOKE ALL ON FUNCTION
  public.create_habit_group(text, text, text, text, integer, text, text),
  public.join_habit_group(text, text, text, text),
  public.set_habit_group_link(text, text, text),
  public.leave_habit_group(text, text, text),
  public.update_habit_group(text, text, text, text),
  public.create_habit_group_invite(text, text),
  public.revoke_habit_group_invite(text, text)
FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION
  public.create_habit_group(text, text, text, text, integer, text, text),
  public.join_habit_group(text, text, text, text),
  public.set_habit_group_link(text, text, text),
  public.leave_habit_group(text, text, text),
  public.update_habit_group(text, text, text, text),
  public.create_habit_group_invite(text, text),
  public.revoke_habit_group_invite(text, text)
TO authenticated;

COMMIT;
