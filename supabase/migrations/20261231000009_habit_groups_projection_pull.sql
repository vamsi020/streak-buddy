-- Spec 005 (G4): ADR 015 check-in projection, link backfill, and groups pull.
--
-- Projection is deliberately best-effort: a failure can never roll back the
-- personal check_in that caused it. Group history is a server-derived cache and
-- never references or mutates Pulse or personal streak/shield state.

BEGIN;

-- Applies one personal check-in identity to all currently active links. The
-- caller is expected to supply a trusted date and timestamp; active rows win
-- over older data while tombstones use the normal newest-write-wins timestamp.
CREATE OR REPLACE FUNCTION public._habit_group_project_check_in(
  p_user_id uuid,
  p_habit_id text,
  p_local_date date,
  p_updated_at timestamptz,
  p_deleted_at timestamptz
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.habit_group_checkins (
    group_id, user_id, local_date, updated_at, deleted_at
  )
  SELECT l.group_id, l.user_id, p_local_date, p_updated_at, p_deleted_at
  FROM public.habit_group_links AS l
  JOIN public.habit_group_members AS m
    ON m.group_id = l.group_id
   AND m.user_id = l.user_id
   AND m.left_at IS NULL
   AND p_local_date >= m.joined_date
  JOIN public.habit_groups AS g
    ON g.id = l.group_id
   AND g.deleted_at IS NULL
  WHERE l.user_id = p_user_id
    AND l.habit_id = p_habit_id
  ON CONFLICT (group_id, user_id, local_date) DO UPDATE
  SET updated_at = GREATEST(
        public.habit_group_checkins.updated_at,
        EXCLUDED.updated_at
      ),
      deleted_at = CASE
        WHEN EXCLUDED.updated_at > public.habit_group_checkins.updated_at THEN
          EXCLUDED.deleted_at
        WHEN EXCLUDED.updated_at < public.habit_group_checkins.updated_at THEN
          public.habit_group_checkins.deleted_at
        WHEN EXCLUDED.deleted_at IS NOT NULL THEN EXCLUDED.deleted_at
        ELSE public.habit_group_checkins.deleted_at
      END;
END;
$$;

-- The trigger handles identity changes (normally rejected by sync, but possible
-- after administrative repair) by tombstoning the old projection before
-- projecting NEW. Every operation is enclosed in the trigger's exception
-- boundary, so projection faults are isolated from the personal write.
CREATE OR REPLACE FUNCTION public._habit_group_project_check_in_trigger()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  BEGIN
    IF TG_OP = 'UPDATE'
       AND (OLD.user_id, OLD.habit_id, OLD.local_date)
           IS DISTINCT FROM (NEW.user_id, NEW.habit_id, NEW.local_date) THEN
      PERFORM public._habit_group_project_check_in(
        OLD.user_id,
        OLD.habit_id,
        OLD.local_date,
        NEW.updated_at,
        COALESCE(NEW.updated_at, NEW.deleted_at, OLD.deleted_at, clock_timestamp())
      );
    END IF;

    PERFORM public._habit_group_project_check_in(
      NEW.user_id,
      NEW.habit_id,
      NEW.local_date,
      NEW.updated_at,
      NEW.deleted_at
    );
    RETURN NEW;
  EXCEPTION WHEN OTHERS THEN
    -- ADR 015 failure-isolation boundary: personal sync remains authoritative.
    RETURN NEW;
  END;
END;
$$;

REVOKE ALL ON FUNCTION
  public._habit_group_project_check_in(uuid, text, date, timestamptz, timestamptz),
  public._habit_group_project_check_in_trigger()
FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS habit_group_project_check_ins
  ON public.check_ins;
CREATE TRIGGER habit_group_project_check_ins
AFTER INSERT OR UPDATE ON public.check_ins
FOR EACH ROW
EXECUTE FUNCTION public._habit_group_project_check_in_trigger();

-- Shared best-effort backfill used when a new link is created or changed. For
-- create/join the caller's local date is passed; set_habit_group_link uses UTC
-- CURRENT_DATE because that RPC has no client-local date parameter.
CREATE OR REPLACE FUNCTION public._habit_group_backfill_link_today(
  p_group_id uuid,
  p_user_id uuid,
  p_local_date date
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_link public.habit_group_links;
  v_check_in public.check_ins;
BEGIN
  SELECT * INTO v_link
  FROM public.habit_group_links
  WHERE group_id = p_group_id AND user_id = p_user_id;

  IF NOT FOUND THEN
    RETURN;
  END IF;

  SELECT * INTO v_check_in
  FROM public.check_ins
  WHERE user_id = p_user_id
    AND habit_id = v_link.habit_id
    AND local_date = p_local_date
    AND deleted_at IS NULL;

  IF FOUND THEN
    PERFORM public._habit_group_project_check_in(
      p_user_id,
      v_link.habit_id,
      p_local_date,
      v_check_in.updated_at,
      NULL
    );
  END IF;
EXCEPTION WHEN OTHERS THEN
  -- Linking must remain successful if optional derived-history backfill fails.
  RETURN;
END;
$$;

REVOKE ALL ON FUNCTION public._habit_group_backfill_link_today(uuid, uuid, date)
  FROM PUBLIC, anon, authenticated;

-- Replace only the three link-writing RPCs, preserving all G3 behavior and
-- return/error contracts while adding the required same-day backfill.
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
  v_profile public.profiles; v_user_id uuid; v_name text; v_title text;
  v_frequency text; v_target integer; v_habit_id text; v_date date;
  v_display_handle text; v_now timestamptz; v_group_id uuid; v_member_id uuid;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;
  v_name := name; v_title := title; v_frequency := frequency;
  v_target := target; v_habit_id := habit_id;
  IF v_name IS NULL OR char_length(btrim(v_name)) NOT BETWEEN 1 AND 48 OR v_name <> btrim(v_name) THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  IF v_title IS NULL OR char_length(btrim(v_title)) NOT BETWEEN 1 AND 60 OR v_title <> btrim(v_title) THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  IF v_frequency IS NULL OR v_frequency NOT IN ('daily','weekly') THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  IF v_target IS NULL OR (v_frequency='daily' AND v_target<>7) OR (v_frequency='weekly' AND v_target NOT BETWEEN 1 AND 6) THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  v_date := public._sync_parse_date(local_date);
  IF NOT public._habit_group_is_linkable_habit(v_user_id,v_habit_id) THEN RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE='P0001'; END IF;
  v_display_handle := v_profile.display_handle;
  IF v_display_handle IS NULL OR char_length(btrim(v_display_handle)) NOT BETWEEN 1 AND 64 OR v_display_handle <> btrim(v_display_handle) THEN RAISE EXCEPTION 'internal_error' USING ERRCODE='P0001'; END IF;
  v_now := clock_timestamp(); v_group_id := gen_random_uuid(); v_member_id := gen_random_uuid();
  INSERT INTO public.habit_groups (id,name,shared_habit_title,frequency,weekly_target,max_members,created_at,updated_at,deleted_at)
  VALUES (v_group_id,v_name,v_title,v_frequency,v_target,8,v_now,v_now,NULL);
  INSERT INTO public.habit_group_members (id,group_id,user_id,display_handle,role,joined_at,joined_date)
  VALUES (v_member_id,v_group_id,v_user_id,v_display_handle,'owner',v_now,v_date);
  INSERT INTO public.habit_group_links (group_id,user_id,habit_id,created_at,updated_at)
  VALUES (v_group_id,v_user_id,v_habit_id,v_now,v_now);
  PERFORM public._habit_group_backfill_link_today(v_group_id,v_user_id,v_date);
  RETURN jsonb_build_object('group_id',v_group_id::text,'member_id',v_member_id::text);
END;
$$;

CREATE OR REPLACE FUNCTION public.join_habit_group(
  key text, code text, habit_id text, local_date text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles; v_user_id uuid; v_code text; v_habit_id text;
  v_date date; v_now timestamptz; v_invite_group_id uuid;
  v_invite public.habit_group_invites; v_group public.habit_groups;
  v_member public.habit_group_members; v_new_member_id uuid;
  v_member_count integer; v_display_handle text; v_attempts integer;
BEGIN
  v_profile := public._sync_require_auth_context(key); v_user_id := v_profile.user_id;
  v_code := code; v_habit_id := habit_id;
  IF v_code IS NULL OR v_code !~ '^[0-9A-HJKMNP-TV-Z]{8}$' THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  v_date := public._sync_parse_date(local_date);
  PERFORM pg_advisory_xact_lock(hashtextextended('habit_group_join:'||v_user_id::text,0));
  v_now := clock_timestamp();
  DELETE FROM public.habit_group_join_attempts a WHERE a.user_id=v_user_id AND a.window_start<=v_now-interval '10 minutes';
  SELECT COALESCE(sum(a.attempt_count),0) INTO v_attempts FROM public.habit_group_join_attempts a WHERE a.user_id=v_user_id AND a.window_start>v_now-interval '10 minutes';
  IF v_attempts>=10 THEN RAISE EXCEPTION 'rate_limited' USING ERRCODE='P0001'; END IF;
  INSERT INTO public.habit_group_join_attempts(user_id,window_start,attempt_count) VALUES(v_user_id,v_now,1)
  ON CONFLICT(user_id,window_start) DO UPDATE SET attempt_count=public.habit_group_join_attempts.attempt_count+1;
  SELECT i.group_id INTO v_invite_group_id FROM public.habit_group_invites i WHERE i.code=v_code;
  IF NOT FOUND THEN RAISE EXCEPTION 'invite_not_found' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_group FROM public.habit_groups g WHERE g.id=v_invite_group_id AND g.deleted_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'invite_not_found' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_invite FROM public.habit_group_invites i WHERE i.code=v_code FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'invite_not_found' USING ERRCODE='P0001'; END IF;
  IF v_invite.revoked_at IS NOT NULL OR v_invite.expires_at<=v_now THEN RAISE EXCEPTION 'invite_expired' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v_member FROM public.habit_group_members m WHERE m.group_id=v_group.id AND m.user_id=v_user_id AND m.left_at IS NULL;
  IF FOUND THEN RETURN jsonb_build_object('group_id',v_group.id::text,'member_id',v_member.id::text); END IF;
  IF NOT public._habit_group_is_linkable_habit(v_user_id,v_habit_id) THEN RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE='P0001'; END IF;
  v_display_handle:=v_profile.display_handle;
  IF v_display_handle IS NULL OR char_length(btrim(v_display_handle)) NOT BETWEEN 1 AND 64 OR v_display_handle<>btrim(v_display_handle) THEN RAISE EXCEPTION 'internal_error' USING ERRCODE='P0001'; END IF;
  SELECT count(*) INTO v_member_count FROM public.habit_group_members m WHERE m.group_id=v_group.id AND m.left_at IS NULL;
  IF v_member_count>=v_group.max_members THEN RAISE EXCEPTION 'group_full' USING ERRCODE='P0001'; END IF;
  v_new_member_id:=gen_random_uuid();
  INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date)
  VALUES(v_new_member_id,v_group.id,v_user_id,v_display_handle,'member',v_now,v_date);
  INSERT INTO public.habit_group_links(group_id,user_id,habit_id,created_at,updated_at)
  VALUES(v_group.id,v_user_id,v_habit_id,v_now,v_now)
  ON CONFLICT(group_id,user_id) DO UPDATE SET habit_id=EXCLUDED.habit_id,updated_at=v_now;
  PERFORM public._habit_group_backfill_link_today(v_group.id,v_user_id,v_date);
  RETURN jsonb_build_object('group_id',v_group.id::text,'member_id',v_new_member_id::text);
END;
$$;

CREATE OR REPLACE FUNCTION public.set_habit_group_link(
  key text, group_id text, habit_id text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
#variable_conflict use_column
DECLARE
  v_profile public.profiles; v_user_id uuid; v_group_id uuid;
  v_locked_group_id uuid; v_habit_id text; v_now timestamptz;
BEGIN
  v_profile:=public._sync_require_auth_context(key); v_user_id:=v_profile.user_id;
  v_group_id:=public._habit_group_parse_uuid(group_id); v_habit_id:=habit_id;
  IF v_habit_id IS NULL OR char_length(v_habit_id) NOT BETWEEN 1 AND 128 THEN RAISE EXCEPTION 'invalid_payload' USING ERRCODE='P0001'; END IF;
  SELECT g.id INTO v_locked_group_id FROM public.habit_groups g WHERE g.id=v_group_id AND g.deleted_at IS NULL FOR UPDATE;
  IF v_locked_group_id IS NULL OR NOT EXISTS(SELECT 1 FROM public.habit_group_members m WHERE m.group_id=v_group_id AND m.user_id=v_user_id AND m.left_at IS NULL) THEN RAISE EXCEPTION 'not_member' USING ERRCODE='P0001'; END IF;
  IF NOT public._habit_group_is_linkable_habit(v_user_id,v_habit_id) THEN RAISE EXCEPTION 'habit_not_linkable' USING ERRCODE='P0001'; END IF;
  v_now:=clock_timestamp();
  INSERT INTO public.habit_group_links(group_id,user_id,habit_id,created_at,updated_at)
  VALUES(v_group_id,v_user_id,v_habit_id,v_now,v_now)
  ON CONFLICT(group_id,user_id) DO UPDATE SET habit_id=EXCLUDED.habit_id,updated_at=v_now;
  PERFORM public._habit_group_backfill_link_today(v_group_id,v_user_id,CURRENT_DATE);
  RETURN jsonb_build_object('group_id',v_group_id::text,'habit_id',v_habit_id);
END;
$$;

REVOKE ALL ON FUNCTION
  public.create_habit_group(text,text,text,text,integer,text,text),
  public.join_habit_group(text,text,text,text),
  public.set_habit_group_link(text,text,text)
FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION
  public.create_habit_group(text,text,text,text,integer,text,text),
  public.join_habit_group(text,text,text,text),
  public.set_habit_group_link(text,text,text)
TO authenticated;

-- Full deterministic membership-scoped snapshot. UUIDs/dates are explicitly
-- text-formatted so JSONB encoding matches the frozen Dart wire contract.
CREATE OR REPLACE FUNCTION public.groups_pull(key text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_groups jsonb;
BEGIN
  v_profile := public._sync_require_auth_context(key);
  v_user_id := v_profile.user_id;

  SELECT COALESCE(jsonb_agg(snapshot ORDER BY (snapshot->'group'->>'id')), '[]'::jsonb)
  INTO v_groups
  FROM (
    SELECT jsonb_build_object(
      'group', jsonb_build_object(
        'id', g.id::text,
        'name', g.name,
        'shared_habit_title', g.shared_habit_title,
        'frequency', g.frequency,
        'weekly_target', g.weekly_target,
        'max_members', g.max_members,
        'created_at', public._sync_format_utc(g.created_at),
        'updated_at', public._sync_format_utc(g.updated_at),
        'deleted_at', CASE WHEN g.deleted_at IS NULL THEN NULL ELSE public._sync_format_utc(g.deleted_at) END
      ),
      'members', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'id', m.id::text, 'group_id', m.group_id::text, 'user_id', m.user_id::text,
          'display_handle', m.display_handle, 'role', m.role,
          'joined_at', public._sync_format_utc(m.joined_at),
          'joined_date', to_char(m.joined_date, 'YYYY-MM-DD'),
          'left_at', CASE WHEN m.left_at IS NULL THEN NULL ELSE public._sync_format_utc(m.left_at) END,
          'left_date', CASE WHEN m.left_date IS NULL THEN NULL ELSE to_char(m.left_date, 'YYYY-MM-DD') END
        ) ORDER BY m.joined_at, m.id::text)
        FROM public.habit_group_members m WHERE m.group_id = g.id
      ), '[]'::jsonb),
      'check_ins', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'group_id', c.group_id::text, 'user_id', c.user_id::text,
          'local_date', to_char(c.local_date, 'YYYY-MM-DD'),
          'updated_at', public._sync_format_utc(c.updated_at),
          'deleted_at', CASE WHEN c.deleted_at IS NULL THEN NULL ELSE public._sync_format_utc(c.deleted_at) END
        ) ORDER BY c.local_date, c.user_id::text)
        FROM public.habit_group_checkins c WHERE c.group_id = g.id
      ), '[]'::jsonb),
      'links', COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'group_id', l.group_id::text, 'user_id', l.user_id::text,
          'habit_id', l.habit_id,
          'created_at', public._sync_format_utc(l.created_at),
          'updated_at', public._sync_format_utc(l.updated_at)
        ) ORDER BY l.group_id::text, l.user_id::text)
        FROM public.habit_group_links l
        WHERE l.group_id = g.id AND l.user_id = v_user_id
      ), '[]'::jsonb),
      'invites', CASE WHEN EXISTS (
        SELECT 1 FROM public.habit_group_members owner_m
        WHERE owner_m.group_id = g.id AND owner_m.user_id = v_user_id
          AND owner_m.left_at IS NULL AND owner_m.role = 'owner'
      ) THEN COALESCE((
        SELECT jsonb_agg(jsonb_build_object(
          'code', i.code, 'group_id', i.group_id::text, 'created_by', i.created_by::text,
          'expires_at', public._sync_format_utc(i.expires_at),
          'revoked_at', CASE WHEN i.revoked_at IS NULL THEN NULL ELSE public._sync_format_utc(i.revoked_at) END,
          'created_at', public._sync_format_utc(i.created_at)
        ) ORDER BY i.created_at, i.code)
        FROM public.habit_group_invites i WHERE i.group_id = g.id
      ), '[]'::jsonb) ELSE '[]'::jsonb END
    ) AS snapshot
    FROM public.habit_groups g
    WHERE g.deleted_at IS NULL
      AND EXISTS (
        SELECT 1 FROM public.habit_group_members own_m
        WHERE own_m.group_id = g.id AND own_m.user_id = v_user_id
          AND own_m.left_at IS NULL
      )
  ) snapshots;

  RETURN jsonb_build_object('groups', v_groups);
END;
$$;

REVOKE ALL ON FUNCTION public.groups_pull(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.groups_pull(text) TO authenticated;

COMMIT;
