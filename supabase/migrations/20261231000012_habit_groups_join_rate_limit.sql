-- Spec 005: make counted Habit Groups join failures commit their rate-limit state.
--
-- PostgreSQL rolls back a transaction when a function raises after inserting an
-- attempt.  The successful HTTP shape remains unchanged. Counted join outcomes
-- now return {"ok":false,"error_code":"..."} with HTTP 200; the Flutter gateway
-- maps that envelope back to GroupException so public client behavior is stable.
-- Authentication and malformed-input failures still use the existing P0001 path
-- because they occur before an attempt is counted.

BEGIN;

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
  DELETE FROM public.habit_group_join_attempts a
    WHERE a.user_id=v_user_id AND a.window_start<=v_now-interval '10 minutes';
  SELECT COALESCE(sum(a.attempt_count),0) INTO v_attempts
    FROM public.habit_group_join_attempts a
    WHERE a.user_id=v_user_id AND a.window_start>v_now-interval '10 minutes';
  IF v_attempts>=10 THEN
    RETURN jsonb_build_object('ok',false,'error_code','rate_limited');
  END IF;
  INSERT INTO public.habit_group_join_attempts(user_id,window_start,attempt_count)
  VALUES(v_user_id,v_now,1)
  ON CONFLICT(user_id,window_start)
  DO UPDATE SET attempt_count=public.habit_group_join_attempts.attempt_count+1;

  SELECT i.group_id INTO v_invite_group_id FROM public.habit_group_invites i WHERE i.code=v_code;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok',false,'error_code','invite_not_found');
  END IF;
  SELECT * INTO v_group FROM public.habit_groups g WHERE g.id=v_invite_group_id AND g.deleted_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok',false,'error_code','invite_not_found');
  END IF;
  SELECT * INTO v_invite FROM public.habit_group_invites i WHERE i.code=v_code FOR UPDATE;
  IF NOT FOUND THEN
    RETURN jsonb_build_object('ok',false,'error_code','invite_not_found');
  END IF;
  IF v_invite.revoked_at IS NOT NULL OR v_invite.expires_at<=v_now THEN
    RETURN jsonb_build_object('ok',false,'error_code','invite_expired');
  END IF;
  SELECT * INTO v_member FROM public.habit_group_members m
    WHERE m.group_id=v_group.id AND m.user_id=v_user_id AND m.left_at IS NULL;
  IF FOUND THEN RETURN jsonb_build_object('group_id',v_group.id::text,'member_id',v_member.id::text); END IF;
  IF NOT public._habit_group_is_linkable_habit(v_user_id,v_habit_id) THEN
    RETURN jsonb_build_object('ok',false,'error_code','habit_not_linkable');
  END IF;
  v_display_handle:=v_profile.display_handle;
  IF v_display_handle IS NULL OR char_length(btrim(v_display_handle)) NOT BETWEEN 1 AND 64 OR v_display_handle<>btrim(v_display_handle) THEN
    RAISE EXCEPTION 'internal_error' USING ERRCODE='P0001';
  END IF;
  SELECT count(*) INTO v_member_count FROM public.habit_group_members m
    WHERE m.group_id=v_group.id AND m.left_at IS NULL;
  IF v_member_count>=v_group.max_members THEN
    RETURN jsonb_build_object('ok',false,'error_code','group_full');
  END IF;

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

REVOKE ALL ON FUNCTION public.join_habit_group(text,text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.join_habit_group(text,text,text,text) TO authenticated;

COMMIT;
