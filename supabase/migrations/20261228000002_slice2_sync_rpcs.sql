-- Slice 2 (S2-4): sync_push and sync_pull SECURITY DEFINER RPCs with SQL merge parity.
-- Implements ADR 004 (RPC-only writes, idempotent FIFO batches, server_rev cursors)
-- and matches lib/domain/sync/sync_merge_rules.dart deterministically.

-- ---------------------------------------------------------------------------
-- 1. Internal helper functions (not callable by PUBLIC, anon, authenticated)
-- ---------------------------------------------------------------------------

-- Formats a timestamptz as UTC ISO-8601 ending in 'Z'.
-- Preserves microseconds when non-zero; otherwise emits 3-digit milliseconds
-- to match Dart DateTime.toUtc().toIso8601String() cleanly.
CREATE OR REPLACE FUNCTION public._sync_format_utc(p_ts timestamptz)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  IF p_ts IS NULL THEN
    RETURN NULL;
  END IF;
  IF (extract(microseconds FROM p_ts)::bigint % 1000) <> 0 THEN
    RETURN to_char(p_ts AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
  END IF;
  RETURN to_char(p_ts AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.MS"Z"');
END;
$$;

-- Trims leading and trailing Unicode whitespace matching Dart String.trim().
CREATE OR REPLACE FUNCTION public._sync_trim_unicode(p_text text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN p_text IS NULL THEN NULL
    ELSE regexp_replace(
      p_text,
      E'^[ \t\n\r\f\v\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]+|[ \t\n\r\f\v\u00A0\u1680\u2000-\u200A\u2028\u2029\u202F\u205F\u3000\uFEFF]+$',
      '',
      'g'
    )
  END;
$$;

CREATE OR REPLACE FUNCTION public._sync_min_lex(p_a text, p_b text)
RETURNS text
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT CASE
    WHEN (p_a COLLATE "C") <= (p_b COLLATE "C") THEN p_a
    ELSE p_b
  END;
$$;

CREATE OR REPLACE FUNCTION public._sync_require_text(p_obj jsonb, p_key text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  IF NOT (p_obj ? p_key) OR jsonb_typeof(p_obj -> p_key) <> 'string' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  RETURN p_obj ->> p_key;
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_optional_text(p_obj jsonb, p_key text)
RETURNS text
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  IF NOT (p_obj ? p_key) OR jsonb_typeof(p_obj -> p_key) = 'null' THEN
    RETURN NULL;
  END IF;
  IF jsonb_typeof(p_obj -> p_key) <> 'string' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  RETURN p_obj ->> p_key;
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_require_int(p_obj jsonb, p_key text)
RETURNS integer
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_num numeric;
BEGIN
  IF NOT (p_obj ? p_key) OR jsonb_typeof(p_obj -> p_key) <> 'number' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  v_num := (p_obj ->> p_key)::numeric;
  IF v_num <> trunc(v_num) OR v_num < -2147483648 OR v_num > 2147483647 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  RETURN v_num::integer;
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_parse_utc_ts(p_raw text)
RETURNS timestamptz
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_ts timestamptz;
BEGIN
  IF p_raw IS NULL OR p_raw !~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  BEGIN
    v_ts := p_raw::timestamptz;
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END;
  RETURN v_ts;
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_require_utc_ts(p_obj jsonb, p_key text)
RETURNS timestamptz
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  RETURN public._sync_parse_utc_ts(public._sync_require_text(p_obj, p_key));
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_optional_utc_ts(p_obj jsonb, p_key text)
RETURNS timestamptz
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_raw text;
BEGIN
  v_raw := public._sync_optional_text(p_obj, p_key);
  IF v_raw IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN public._sync_parse_utc_ts(v_raw);
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_parse_date(p_raw text)
RETURNS date
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_date date;
BEGIN
  IF p_raw IS NULL OR p_raw !~ '^\d{4}-\d{2}-\d{2}$' THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  BEGIN
    v_date := to_date(p_raw, 'YYYY-MM-DD');
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END;
  IF to_char(v_date, 'YYYY-MM-DD') <> p_raw THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;
  RETURN v_date;
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_require_date(p_obj jsonb, p_key text)
RETURNS date
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
  RETURN public._sync_parse_date(public._sync_require_text(p_obj, p_key));
END;
$$;

CREATE OR REPLACE FUNCTION public._sync_optional_date(p_obj jsonb, p_key text)
RETURNS date
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_raw text;
BEGIN
  v_raw := public._sync_optional_text(p_obj, p_key);
  IF v_raw IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN public._sync_parse_date(v_raw);
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Wire JSON serializers
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public._sync_habit_to_json(p_row public.habits)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p_row.id,
    'title', p_row.title,
    'description', p_row.description,
    'icon_key', p_row.icon_key,
    'color_key', p_row.color_key,
    'frequency_type', p_row.frequency_type,
    'target_days_per_week', p_row.target_days_per_week,
    'rest_days_per_week', p_row.rest_days_per_week,
    'initial_shields', p_row.initial_shields,
    'shields_remaining', p_row.shields_remaining,
    'created_at', public._sync_format_utc(p_row.created_at),
    'updated_at', public._sync_format_utc(p_row.updated_at),
    'archived_at', public._sync_format_utc(p_row.archived_at),
    'deleted_at', public._sync_format_utc(p_row.deleted_at)
  );
$$;

CREATE OR REPLACE FUNCTION public._sync_pause_to_json(p_row public.habit_pause_periods)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p_row.id,
    'habit_id', p_row.habit_id,
    'start_date', to_char(p_row.start_date, 'YYYY-MM-DD'),
    'end_date', CASE WHEN p_row.end_date IS NULL THEN NULL ELSE to_char(p_row.end_date, 'YYYY-MM-DD') END,
    'started_at', public._sync_format_utc(p_row.started_at),
    'ended_at', public._sync_format_utc(p_row.ended_at),
    'created_at', public._sync_format_utc(p_row.created_at)
  ) || CASE
    WHEN p_row.deleted_at IS NOT NULL THEN jsonb_build_object('deleted_at', public._sync_format_utc(p_row.deleted_at))
    ELSE '{}'::jsonb
  END;
$$;

CREATE OR REPLACE FUNCTION public._sync_check_in_to_json(p_row public.check_ins)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p_row.id,
    'habit_id', p_row.habit_id,
    'local_date', to_char(p_row.local_date, 'YYYY-MM-DD'),
    'note', p_row.note,
    'created_at', public._sync_format_utc(p_row.created_at),
    'updated_at', public._sync_format_utc(p_row.updated_at),
    'deleted_at', public._sync_format_utc(p_row.deleted_at)
  );
$$;

CREATE OR REPLACE FUNCTION public._sync_shield_to_json(p_row public.shield_usages)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p_row.id,
    'habit_id', p_row.habit_id,
    'covered_date', to_char(p_row.covered_date, 'YYYY-MM-DD'),
    'reason', p_row.reason,
    'created_at', public._sync_format_utc(p_row.created_at)
  ) || CASE
    WHEN p_row.deleted_at IS NOT NULL THEN jsonb_build_object('deleted_at', public._sync_format_utc(p_row.deleted_at))
    ELSE '{}'::jsonb
  END;
$$;

CREATE OR REPLACE FUNCTION public._sync_badge_to_json(p_row public.badge_unlocks)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'badge_id', p_row.badge_id,
    'habit_id', p_row.habit_id,
    'unlocked_at', public._sync_format_utc(p_row.unlocked_at)
  );
$$;

CREATE OR REPLACE FUNCTION public._sync_profile_event_to_json(p_row public.profiles)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'visibility_tier', p_row.visibility_tier,
    'updated_at', public._sync_format_utc(p_row.updated_at)
  );
$$;

CREATE OR REPLACE FUNCTION public._sync_profile_pull_to_json(p_row public.profiles)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'user_id', p_row.user_id::text,
    'visibility_tier', p_row.visibility_tier,
    'display_handle', p_row.display_handle,
    'anonymous_id', p_row.anonymous_id,
    'public_key_fingerprint', p_row.public_key_fingerprint,
    'server_rev', p_row.server_rev
  );
$$;

-- Shared auth + active device binding check for sync_push and sync_pull.
CREATE OR REPLACE FUNCTION public._sync_require_auth_context(p_device_public_key text)
RETURNS public.profiles
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_user_id uuid;
  v_profile public.profiles;
BEGIN
  v_user_id := auth.uid();
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'auth_required' USING ERRCODE = 'P0001';
  END IF;

  SELECT * INTO v_profile
  FROM public.profiles
  WHERE user_id = v_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'auth_required' USING ERRCODE = 'P0001';
  END IF;

  IF v_profile.merged_into_user_id IS NOT NULL THEN
    RAISE EXCEPTION 'account_merged' USING ERRCODE = 'P0001';
  END IF;

  IF p_device_public_key IS NULL OR public._sync_trim_unicode(p_device_public_key) = '' THEN
    RAISE EXCEPTION 'device_key_not_bound' USING ERRCODE = 'P0001';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.device_identities
    WHERE public_key_b64 = p_device_public_key
      AND user_id = v_user_id
      AND revoked_at IS NULL
  ) THEN
    RAISE EXCEPTION 'device_key_not_bound' USING ERRCODE = 'P0001';
  END IF;

  RETURN v_profile;
END;
$$;

-- Revoke direct execution of all internal helper functions.
REVOKE ALL ON FUNCTION
  public._sync_format_utc(timestamptz),
  public._sync_trim_unicode(text),
  public._sync_min_lex(text, text),
  public._sync_require_text(jsonb, text),
  public._sync_optional_text(jsonb, text),
  public._sync_require_int(jsonb, text),
  public._sync_parse_utc_ts(text),
  public._sync_require_utc_ts(jsonb, text),
  public._sync_optional_utc_ts(jsonb, text),
  public._sync_parse_date(text),
  public._sync_require_date(jsonb, text),
  public._sync_optional_date(jsonb, text),
  public._sync_habit_to_json(public.habits),
  public._sync_pause_to_json(public.habit_pause_periods),
  public._sync_check_in_to_json(public.check_ins),
  public._sync_shield_to_json(public.shield_usages),
  public._sync_badge_to_json(public.badge_unlocks),
  public._sync_profile_event_to_json(public.profiles),
  public._sync_profile_pull_to_json(public.profiles),
  public._sync_require_auth_context(text)
FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Public RPC: sync_push
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_push(
  p_device_public_key text,
  p_events jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_batch_len integer;
  v_elem jsonb;
  v_results jsonb := '[]'::jsonb;
  v_high_water bigint := NULL;

  -- Per-event envelope vars
  v_event_id text;
  v_entity_type text;
  v_entity_id text;
  v_operation text;
  v_payload jsonb;
  v_event_created_at timestamptz;
  v_existing_event public.sync_events;
  v_canonical jsonb;
  v_err_code text;
  v_touched_rev bigint;
  v_norm_rev bigint;

  -- Entity scratch vars
  v_h_existing public.habits;
  v_h_saved public.habits;
  v_h_id text;
  v_h_title text;
  v_h_description text;
  v_h_icon_key text;
  v_h_color_key text;
  v_h_freq text;
  v_h_target integer;
  v_h_rest integer;
  v_h_init_shields integer;
  v_h_shields_rem integer;
  v_h_created_at timestamptz;
  v_h_updated_at timestamptz;
  v_h_archived_at timestamptz;
  v_h_deleted_at timestamptz;
  v_h_merged_deleted_at timestamptz;

  v_p_existing public.habit_pause_periods;
  v_p_saved public.habit_pause_periods;
  v_p_id text;
  v_p_habit_id text;
  v_p_start_date date;
  v_p_end_date date;
  v_p_started_at timestamptz;
  v_p_ended_at timestamptz;
  v_p_created_at timestamptz;
  v_p_deleted_at timestamptz;
  v_p_local_closed boolean;
  v_p_inc_closed boolean;
  v_p_merged_end_date date;
  v_p_merged_ended_at timestamptz;
  v_p_merged_deleted_at timestamptz;

  v_c_existing public.check_ins;
  v_c_id_owner public.check_ins;
  v_c_saved public.check_ins;
  v_c_id text;
  v_c_habit_id text;
  v_c_local_date date;
  v_c_note text;
  v_c_created_at timestamptz;
  v_c_updated_at timestamptz;
  v_c_deleted_at timestamptz;
  v_c_winner_note text;
  v_c_winner_deleted_at timestamptz;
  v_c_canon_id text;

  v_s_existing public.shield_usages;
  v_s_id_owner public.shield_usages;
  v_s_saved public.shield_usages;
  v_s_id text;
  v_s_habit_id text;
  v_s_covered_date date;
  v_s_reason text;
  v_s_created_at timestamptz;
  v_s_deleted_at timestamptz;
  v_s_local_mut timestamptz;
  v_s_inc_mut timestamptz;
  v_s_winner_reason text;
  v_s_winner_created_at timestamptz;
  v_s_winner_deleted_at timestamptz;
  v_s_canon_id text;

  v_b_existing public.badge_unlocks;
  v_b_saved public.badge_unlocks;
  v_b_badge_id text;
  v_b_habit_id text;
  v_b_unlocked_at timestamptz;
  v_b_chosen_habit_id text;

  v_pr_tier text;
  v_pr_updated_at timestamptz;
  v_pr_saved public.profiles;
BEGIN
  -- 1. Auth & active device binding checks
  v_profile := public._sync_require_auth_context(p_device_public_key);
  v_user_id := v_profile.user_id;

  -- 2. Batch validation
  IF p_events IS NULL OR jsonb_typeof(p_events) <> 'array' THEN
    RAISE EXCEPTION 'invalid_batch' USING ERRCODE = 'P0001';
  END IF;

  v_batch_len := jsonb_array_length(p_events);
  IF v_batch_len > 100 THEN
    RAISE EXCEPTION 'batch_too_large' USING ERRCODE = 'P0001';
  END IF;

  IF octet_length(p_events::text) > 1048576 THEN
    RAISE EXCEPTION 'batch_too_large' USING ERRCODE = 'P0001';
  END IF;

  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_events)
  LOOP
    IF jsonb_typeof(v_elem) <> 'object' THEN
      RAISE EXCEPTION 'invalid_batch' USING ERRCODE = 'P0001';
    END IF;
  END LOOP;

  -- 3. Ordered per-event savepoint processing
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_events)
  LOOP
    v_event_id := NULL;
    v_canonical := NULL;
    v_touched_rev := NULL;
    v_norm_rev := NULL;

    IF (v_elem ? 'event_id') AND jsonb_typeof(v_elem -> 'event_id') = 'string' THEN
      v_event_id := v_elem ->> 'event_id';
    END IF;

    BEGIN
      -- Validate envelope fields
      IF v_event_id IS NULL OR char_length(v_event_id) < 1 OR char_length(v_event_id) > 128 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      -- Idempotency check in sync_events ledger
      SELECT * INTO v_existing_event
      FROM public.sync_events
      WHERE event_id = v_event_id;

      IF FOUND THEN
        IF v_existing_event.user_id <> v_user_id THEN
          v_results := v_results || jsonb_build_array(jsonb_build_object(
            'event_id', v_event_id,
            'status', 'rejected',
            'error_code', 'ownership_violation',
            'canonical', NULL
          ));
        ELSE
          v_results := v_results || jsonb_build_array(jsonb_build_object(
            'event_id', v_event_id,
            'status', 'duplicate',
            'error_code', NULL,
            'canonical', v_existing_event.result_payload
          ));
        END IF;
        CONTINUE;
      END IF;

      v_entity_type := public._sync_require_text(v_elem, 'entity_type');
      IF v_entity_type NOT IN (
        'habit',
        'habit_pause_period',
        'check_in',
        'shield_usage',
        'badge_unlock',
        'profile'
      ) THEN
        RAISE EXCEPTION 'unsupported_entity' USING ERRCODE = 'P0001';
      END IF;

      v_entity_id := public._sync_require_text(v_elem, 'entity_id');
      IF char_length(v_entity_id) < 1 OR char_length(v_entity_id) > 128 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      v_operation := public._sync_require_text(v_elem, 'operation');
      IF v_operation NOT IN ('upsert', 'delete') THEN
        RAISE EXCEPTION 'invalid_operation' USING ERRCODE = 'P0001';
      END IF;

      IF v_operation = 'delete' AND v_entity_type IN ('badge_unlock', 'profile', 'habit_pause_period') THEN
        RAISE EXCEPTION 'invalid_operation' USING ERRCODE = 'P0001';
      END IF;

      IF NOT (v_elem ? 'payload') OR jsonb_typeof(v_elem -> 'payload') <> 'object' THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;
      v_payload := v_elem -> 'payload';

      v_event_created_at := public._sync_require_utc_ts(v_elem, 'created_at');

      -- -----------------------------------------------------------------
      -- Per-entity merge rules (matches SyncMergeRules identically)
      -- -----------------------------------------------------------------
      IF v_entity_type = 'habit' THEN
        v_h_id := public._sync_require_text(v_payload, 'id');
        IF char_length(v_h_id) < 1 OR char_length(v_h_id) > 128 OR v_h_id <> v_entity_id THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_h_title := public._sync_trim_unicode(public._sync_require_text(v_payload, 'title'));
        IF char_length(v_h_title) < 1 OR char_length(v_h_title) > 60 THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_h_description := public._sync_optional_text(v_payload, 'description');
        IF v_h_description IS NOT NULL THEN
          v_h_description := public._sync_trim_unicode(v_h_description);
          IF v_h_description = '' THEN
            v_h_description := NULL;
          ELSIF char_length(v_h_description) > 200 THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;
        END IF;

        v_h_icon_key := public._sync_require_text(v_payload, 'icon_key');
        v_h_color_key := public._sync_require_text(v_payload, 'color_key');
        v_h_freq := public._sync_require_text(v_payload, 'frequency_type');
        v_h_target := public._sync_require_int(v_payload, 'target_days_per_week');
        v_h_rest := public._sync_require_int(v_payload, 'rest_days_per_week');
        v_h_init_shields := public._sync_require_int(v_payload, 'initial_shields');
        v_h_shields_rem := public._sync_require_int(v_payload, 'shields_remaining');
        v_h_created_at := public._sync_require_utc_ts(v_payload, 'created_at');
        v_h_updated_at := public._sync_require_utc_ts(v_payload, 'updated_at');
        v_h_archived_at := public._sync_optional_utc_ts(v_payload, 'archived_at');
        v_h_deleted_at := public._sync_optional_utc_ts(v_payload, 'deleted_at');

        IF v_operation = 'delete' THEN
          v_h_deleted_at := COALESCE(v_h_deleted_at, v_event_created_at);
        END IF;

        SELECT * INTO v_h_existing
        FROM public.habits
        WHERE id = v_h_id
        FOR UPDATE;

        IF NOT FOUND THEN
          INSERT INTO public.habits (
            id, user_id, title, description, icon_key, color_key,
            frequency_type, target_days_per_week, rest_days_per_week,
            initial_shields, shields_remaining,
            created_at, updated_at, archived_at, deleted_at
          ) VALUES (
            v_h_id, v_user_id, v_h_title, v_h_description, v_h_icon_key, v_h_color_key,
            v_h_freq, v_h_target, v_h_rest,
            v_h_init_shields, v_h_shields_rem,
            v_h_created_at, v_h_updated_at, v_h_archived_at, v_h_deleted_at
          )
          RETURNING * INTO v_h_saved;
          v_touched_rev := v_h_saved.server_rev;
        ELSIF v_h_existing.user_id <> v_user_id THEN
          RAISE EXCEPTION 'ownership_violation' USING ERRCODE = 'P0001';
        ELSE
          v_h_merged_deleted_at := CASE
            WHEN v_h_existing.deleted_at IS NULL THEN v_h_deleted_at
            WHEN v_h_deleted_at IS NULL THEN v_h_existing.deleted_at
            ELSE LEAST(v_h_existing.deleted_at, v_h_deleted_at)
          END;

          IF v_h_updated_at > v_h_existing.updated_at THEN
            UPDATE public.habits
            SET title = v_h_title,
                description = v_h_description,
                icon_key = v_h_icon_key,
                color_key = v_h_color_key,
                frequency_type = v_h_freq,
                target_days_per_week = v_h_target,
                rest_days_per_week = v_h_rest,
                initial_shields = v_h_init_shields,
                shields_remaining = v_h_shields_rem,
                created_at = v_h_created_at,
                updated_at = v_h_updated_at,
                archived_at = v_h_archived_at,
                deleted_at = v_h_merged_deleted_at
            WHERE id = v_h_id
            RETURNING * INTO v_h_saved;
            v_touched_rev := v_h_saved.server_rev;
          ELSIF v_h_merged_deleted_at IS DISTINCT FROM v_h_existing.deleted_at THEN
            UPDATE public.habits
            SET deleted_at = v_h_merged_deleted_at
            WHERE id = v_h_id
            RETURNING * INTO v_h_saved;
            v_touched_rev := v_h_saved.server_rev;
          ELSE
            v_h_saved := v_h_existing;
          END IF;
        END IF;

        -- Normalize any still-open pauses when the merged habit is active.
        IF v_h_saved.archived_at IS NULL THEN
          WITH closed AS (
            UPDATE public.habit_pause_periods
            SET end_date = start_date,
                ended_at = v_h_saved.updated_at
            WHERE user_id = v_user_id
              AND habit_id = v_h_saved.id
              AND deleted_at IS NULL
              AND (end_date IS NULL OR ended_at IS NULL)
            RETURNING server_rev
          )
          SELECT max(server_rev) INTO v_norm_rev FROM closed;

          IF v_norm_rev IS NOT NULL THEN
            v_touched_rev := GREATEST(COALESCE(v_touched_rev, v_norm_rev), v_norm_rev);
          END IF;
        END IF;

        v_canonical := public._sync_habit_to_json(v_h_saved);

      ELSIF v_entity_type = 'habit_pause_period' THEN
        v_p_id := public._sync_require_text(v_payload, 'id');
        IF char_length(v_p_id) < 1 OR char_length(v_p_id) > 128 OR v_p_id <> v_entity_id THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_p_habit_id := public._sync_require_text(v_payload, 'habit_id');
        IF char_length(v_p_habit_id) < 1 OR char_length(v_p_habit_id) > 128 THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_p_start_date := public._sync_require_date(v_payload, 'start_date');
        v_p_end_date := public._sync_optional_date(v_payload, 'end_date');
        v_p_started_at := public._sync_require_utc_ts(v_payload, 'started_at');
        v_p_ended_at := public._sync_optional_utc_ts(v_payload, 'ended_at');
        v_p_created_at := public._sync_require_utc_ts(v_payload, 'created_at');
        v_p_deleted_at := public._sync_optional_utc_ts(v_payload, 'deleted_at');

        IF v_p_end_date IS NOT NULL AND v_p_end_date < v_p_start_date THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        SELECT * INTO v_p_existing
        FROM public.habit_pause_periods
        WHERE id = v_p_id
        FOR UPDATE;

        IF NOT FOUND THEN
          v_p_merged_end_date := v_p_end_date;
          v_p_merged_ended_at := v_p_ended_at;
          v_p_merged_deleted_at := v_p_deleted_at;

          -- Normalize if habit already exists and is active.
          SELECT * INTO v_h_existing
          FROM public.habits
          WHERE id = v_p_habit_id AND user_id = v_user_id;

          IF FOUND
            AND v_h_existing.archived_at IS NULL
            AND v_p_merged_deleted_at IS NULL
            AND (v_p_merged_end_date IS NULL OR v_p_merged_ended_at IS NULL) THEN
            v_p_merged_end_date := v_p_start_date;
            v_p_merged_ended_at := v_h_existing.updated_at;
          END IF;

          INSERT INTO public.habit_pause_periods (
            id, user_id, habit_id, start_date, end_date,
            started_at, ended_at, created_at, deleted_at
          ) VALUES (
            v_p_id, v_user_id, v_p_habit_id, v_p_start_date, v_p_merged_end_date,
            v_p_started_at, v_p_merged_ended_at, v_p_created_at, v_p_merged_deleted_at
          )
          RETURNING * INTO v_p_saved;
          v_touched_rev := v_p_saved.server_rev;
        ELSIF v_p_existing.user_id <> v_user_id THEN
          RAISE EXCEPTION 'ownership_violation' USING ERRCODE = 'P0001';
        ELSE
          -- Immutable fields check
          IF v_p_existing.habit_id <> v_p_habit_id
            OR v_p_existing.start_date <> v_p_start_date
            OR v_p_existing.started_at <> v_p_started_at
            OR v_p_existing.created_at <> v_p_created_at THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;

          v_p_local_closed := (v_p_existing.end_date IS NOT NULL AND v_p_existing.ended_at IS NOT NULL);
          v_p_inc_closed := (v_p_end_date IS NOT NULL AND v_p_ended_at IS NOT NULL);

          IF v_p_local_closed AND NOT v_p_inc_closed THEN
            v_p_merged_end_date := v_p_existing.end_date;
            v_p_merged_ended_at := v_p_existing.ended_at;
          ELSIF NOT v_p_local_closed AND v_p_inc_closed THEN
            v_p_merged_end_date := v_p_end_date;
            v_p_merged_ended_at := v_p_ended_at;
          ELSIF v_p_local_closed AND v_p_inc_closed THEN
            IF v_p_ended_at < v_p_existing.ended_at THEN
              v_p_merged_end_date := v_p_end_date;
              v_p_merged_ended_at := v_p_ended_at;
            ELSIF v_p_ended_at > v_p_existing.ended_at THEN
              v_p_merged_end_date := v_p_existing.end_date;
              v_p_merged_ended_at := v_p_existing.ended_at;
            ELSIF v_p_end_date < v_p_existing.end_date THEN
              v_p_merged_end_date := v_p_end_date;
              v_p_merged_ended_at := v_p_ended_at;
            ELSE
              v_p_merged_end_date := v_p_existing.end_date;
              v_p_merged_ended_at := v_p_existing.ended_at;
            END IF;
          ELSE
            v_p_merged_end_date := v_p_existing.end_date;
            v_p_merged_ended_at := v_p_existing.ended_at;
          END IF;

          v_p_merged_deleted_at := CASE
            WHEN v_p_existing.deleted_at IS NULL THEN v_p_deleted_at
            WHEN v_p_deleted_at IS NULL THEN v_p_existing.deleted_at
            ELSE LEAST(v_p_existing.deleted_at, v_p_deleted_at)
          END;

          -- Normalize if habit already exists and is active.
          SELECT * INTO v_h_existing
          FROM public.habits
          WHERE id = v_p_existing.habit_id AND user_id = v_user_id;

          IF FOUND
            AND v_h_existing.archived_at IS NULL
            AND v_p_merged_deleted_at IS NULL
            AND (v_p_merged_end_date IS NULL OR v_p_merged_ended_at IS NULL) THEN
            v_p_merged_end_date := v_p_existing.start_date;
            v_p_merged_ended_at := v_h_existing.updated_at;
          END IF;

          IF v_p_merged_end_date IS DISTINCT FROM v_p_existing.end_date
            OR v_p_merged_ended_at IS DISTINCT FROM v_p_existing.ended_at
            OR v_p_merged_deleted_at IS DISTINCT FROM v_p_existing.deleted_at THEN
            UPDATE public.habit_pause_periods
            SET end_date = v_p_merged_end_date,
                ended_at = v_p_merged_ended_at,
                deleted_at = v_p_merged_deleted_at
            WHERE id = v_p_id
            RETURNING * INTO v_p_saved;
            v_touched_rev := v_p_saved.server_rev;
          ELSE
            v_p_saved := v_p_existing;
          END IF;
        END IF;

        v_canonical := public._sync_pause_to_json(v_p_saved);

      ELSIF v_entity_type = 'check_in' THEN
        v_c_id := public._sync_require_text(v_payload, 'id');
        IF char_length(v_c_id) < 1 OR char_length(v_c_id) > 128 OR v_c_id <> v_entity_id THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_c_habit_id := public._sync_require_text(v_payload, 'habit_id');
        IF char_length(v_c_habit_id) < 1 OR char_length(v_c_habit_id) > 128 THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_c_local_date := public._sync_require_date(v_payload, 'local_date');
        v_c_note := public._sync_optional_text(v_payload, 'note');
        IF v_c_note IS NOT NULL THEN
          v_c_note := public._sync_trim_unicode(v_c_note);
          IF v_c_note = '' THEN
            v_c_note := NULL;
          ELSIF char_length(v_c_note) > 280 THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;
        END IF;

        v_c_created_at := public._sync_require_utc_ts(v_payload, 'created_at');
        v_c_updated_at := public._sync_require_utc_ts(v_payload, 'updated_at');
        v_c_deleted_at := public._sync_optional_utc_ts(v_payload, 'deleted_at');

        IF v_operation = 'delete' THEN
          v_c_updated_at := GREATEST(v_c_updated_at, v_event_created_at);
          v_c_deleted_at := COALESCE(v_c_deleted_at, v_event_created_at);
        END IF;

        -- Reject cross-user id collision or same-user id bound to a different key.
        SELECT * INTO v_c_id_owner
        FROM public.check_ins
        WHERE id = v_c_id
        FOR UPDATE;

        IF FOUND THEN
          IF v_c_id_owner.user_id <> v_user_id THEN
            RAISE EXCEPTION 'ownership_violation' USING ERRCODE = 'P0001';
          END IF;
          IF v_c_id_owner.habit_id <> v_c_habit_id OR v_c_id_owner.local_date <> v_c_local_date THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;
        END IF;

        -- Look up by sync identity (user_id, habit_id, local_date).
        SELECT * INTO v_c_existing
        FROM public.check_ins
        WHERE user_id = v_user_id
          AND habit_id = v_c_habit_id
          AND local_date = v_c_local_date
        FOR UPDATE;

        IF NOT FOUND THEN
          INSERT INTO public.check_ins (
            id, user_id, habit_id, local_date, note,
            created_at, updated_at, deleted_at
          ) VALUES (
            v_c_id, v_user_id, v_c_habit_id, v_c_local_date, v_c_note,
            v_c_created_at, v_c_updated_at, v_c_deleted_at
          )
          RETURNING * INTO v_c_saved;
          v_touched_rev := v_c_saved.server_rev;
        ELSE
          IF v_c_updated_at > v_c_existing.updated_at THEN
            v_c_winner_note := v_c_note;
            v_c_winner_deleted_at := v_c_deleted_at;
          ELSIF v_c_updated_at < v_c_existing.updated_at THEN
            v_c_winner_note := v_c_existing.note;
            v_c_winner_deleted_at := v_c_existing.deleted_at;
          ELSIF v_c_existing.deleted_at IS NOT NULL THEN
            -- Exact tie: tombstone wins; if both are tombstones keep server row.
            v_c_winner_note := v_c_existing.note;
            v_c_winner_deleted_at := v_c_existing.deleted_at;
          ELSIF v_c_deleted_at IS NOT NULL THEN
            v_c_winner_note := v_c_note;
            v_c_winner_deleted_at := v_c_deleted_at;
          ELSE
            v_c_winner_note := v_c_existing.note;
            v_c_winner_deleted_at := v_c_existing.deleted_at;
          END IF;

          v_c_canon_id := public._sync_min_lex(v_c_existing.id, v_c_id);

          IF v_c_canon_id IS DISTINCT FROM v_c_existing.id
            OR v_c_winner_note IS DISTINCT FROM v_c_existing.note
            OR LEAST(v_c_existing.created_at, v_c_created_at) IS DISTINCT FROM v_c_existing.created_at
            OR GREATEST(v_c_existing.updated_at, v_c_updated_at) IS DISTINCT FROM v_c_existing.updated_at
            OR v_c_winner_deleted_at IS DISTINCT FROM v_c_existing.deleted_at THEN
            UPDATE public.check_ins
            SET id = v_c_canon_id,
                note = v_c_winner_note,
                created_at = LEAST(v_c_existing.created_at, v_c_created_at),
                updated_at = GREATEST(v_c_existing.updated_at, v_c_updated_at),
                deleted_at = v_c_winner_deleted_at
            WHERE id = v_c_existing.id
            RETURNING * INTO v_c_saved;
            v_touched_rev := v_c_saved.server_rev;
          ELSE
            v_c_saved := v_c_existing;
          END IF;
        END IF;

        v_canonical := public._sync_check_in_to_json(v_c_saved);

      ELSIF v_entity_type = 'shield_usage' THEN
        v_s_id := public._sync_require_text(v_payload, 'id');
        IF char_length(v_s_id) < 1 OR char_length(v_s_id) > 128 OR v_s_id <> v_entity_id THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_s_habit_id := public._sync_require_text(v_payload, 'habit_id');
        IF char_length(v_s_habit_id) < 1 OR char_length(v_s_habit_id) > 128 THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_s_covered_date := public._sync_require_date(v_payload, 'covered_date');
        v_s_reason := public._sync_require_text(v_payload, 'reason');
        v_s_created_at := public._sync_require_utc_ts(v_payload, 'created_at');
        v_s_deleted_at := public._sync_optional_utc_ts(v_payload, 'deleted_at');

        IF v_operation = 'delete' THEN
          v_s_deleted_at := COALESCE(v_s_deleted_at, v_event_created_at);
        END IF;

        -- Reject cross-user id collision or same-user id bound to a different key.
        SELECT * INTO v_s_id_owner
        FROM public.shield_usages
        WHERE id = v_s_id
        FOR UPDATE;

        IF FOUND THEN
          IF v_s_id_owner.user_id <> v_user_id THEN
            RAISE EXCEPTION 'ownership_violation' USING ERRCODE = 'P0001';
          END IF;
          IF v_s_id_owner.habit_id <> v_s_habit_id OR v_s_id_owner.covered_date <> v_s_covered_date THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;
        END IF;

        -- Look up by sync identity (user_id, habit_id, covered_date).
        SELECT * INTO v_s_existing
        FROM public.shield_usages
        WHERE user_id = v_user_id
          AND habit_id = v_s_habit_id
          AND covered_date = v_s_covered_date
        FOR UPDATE;

        IF NOT FOUND THEN
          INSERT INTO public.shield_usages (
            id, user_id, habit_id, covered_date, reason, created_at, deleted_at
          ) VALUES (
            v_s_id, v_user_id, v_s_habit_id, v_s_covered_date, v_s_reason, v_s_created_at, v_s_deleted_at
          )
          RETURNING * INTO v_s_saved;
          v_touched_rev := v_s_saved.server_rev;
        ELSE
          v_s_local_mut := COALESCE(v_s_existing.deleted_at, v_s_existing.created_at);
          v_s_inc_mut := COALESCE(v_s_deleted_at, v_s_created_at);

          IF v_s_inc_mut > v_s_local_mut THEN
            v_s_winner_reason := v_s_reason;
            v_s_winner_created_at := v_s_created_at;
            v_s_winner_deleted_at := v_s_deleted_at;
          ELSIF v_s_inc_mut < v_s_local_mut THEN
            v_s_winner_reason := v_s_existing.reason;
            v_s_winner_created_at := v_s_existing.created_at;
            v_s_winner_deleted_at := v_s_existing.deleted_at;
          ELSIF v_s_existing.deleted_at IS NOT NULL THEN
            v_s_winner_reason := v_s_existing.reason;
            v_s_winner_created_at := v_s_existing.created_at;
            v_s_winner_deleted_at := v_s_existing.deleted_at;
          ELSIF v_s_deleted_at IS NOT NULL THEN
            v_s_winner_reason := v_s_reason;
            v_s_winner_created_at := v_s_created_at;
            v_s_winner_deleted_at := v_s_deleted_at;
          ELSE
            v_s_winner_reason := v_s_existing.reason;
            v_s_winner_created_at := v_s_existing.created_at;
            v_s_winner_deleted_at := v_s_existing.deleted_at;
          END IF;

          v_s_canon_id := public._sync_min_lex(v_s_existing.id, v_s_id);

          IF v_s_canon_id IS DISTINCT FROM v_s_existing.id
            OR v_s_winner_reason IS DISTINCT FROM v_s_existing.reason
            OR v_s_winner_created_at IS DISTINCT FROM v_s_existing.created_at
            OR v_s_winner_deleted_at IS DISTINCT FROM v_s_existing.deleted_at THEN
            UPDATE public.shield_usages
            SET id = v_s_canon_id,
                reason = v_s_winner_reason,
                created_at = v_s_winner_created_at,
                deleted_at = v_s_winner_deleted_at
            WHERE id = v_s_existing.id
            RETURNING * INTO v_s_saved;
            v_touched_rev := v_s_saved.server_rev;
          ELSE
            v_s_saved := v_s_existing;
          END IF;
        END IF;

        v_canonical := public._sync_shield_to_json(v_s_saved);

      ELSIF v_entity_type = 'badge_unlock' THEN
        v_b_badge_id := public._sync_require_text(v_payload, 'badge_id');
        IF v_b_badge_id <> v_entity_id THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_b_habit_id := public._sync_optional_text(v_payload, 'habit_id');
        IF v_b_habit_id IS NOT NULL AND (char_length(v_b_habit_id) < 1 OR char_length(v_b_habit_id) > 128) THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;

        v_b_unlocked_at := public._sync_require_utc_ts(v_payload, 'unlocked_at');

        SELECT * INTO v_b_existing
        FROM public.badge_unlocks
        WHERE user_id = v_user_id AND badge_id = v_b_badge_id
        FOR UPDATE;

        IF NOT FOUND THEN
          INSERT INTO public.badge_unlocks (user_id, badge_id, habit_id, unlocked_at)
          VALUES (v_user_id, v_b_badge_id, v_b_habit_id, v_b_unlocked_at)
          RETURNING * INTO v_b_saved;
          v_touched_rev := v_b_saved.server_rev;
        ELSE
          IF v_b_unlocked_at < v_b_existing.unlocked_at THEN
            UPDATE public.badge_unlocks
            SET habit_id = v_b_habit_id,
                unlocked_at = v_b_unlocked_at
            WHERE user_id = v_user_id AND badge_id = v_b_badge_id
            RETURNING * INTO v_b_saved;
            v_touched_rev := v_b_saved.server_rev;
          ELSIF v_b_unlocked_at > v_b_existing.unlocked_at THEN
            v_b_saved := v_b_existing;
          ELSE
            IF v_b_existing.habit_id IS NULL THEN
              v_b_chosen_habit_id := v_b_habit_id;
            ELSIF v_b_habit_id IS NULL THEN
              v_b_chosen_habit_id := v_b_existing.habit_id;
            ELSE
              v_b_chosen_habit_id := public._sync_min_lex(v_b_existing.habit_id, v_b_habit_id);
            END IF;

            IF v_b_chosen_habit_id IS DISTINCT FROM v_b_existing.habit_id THEN
              UPDATE public.badge_unlocks
              SET habit_id = v_b_chosen_habit_id
              WHERE user_id = v_user_id AND badge_id = v_b_badge_id
              RETURNING * INTO v_b_saved;
              v_touched_rev := v_b_saved.server_rev;
            ELSE
              v_b_saved := v_b_existing;
            END IF;
          END IF;
        END IF;

        v_canonical := public._sync_badge_to_json(v_b_saved);

      ELSIF v_entity_type = 'profile' THEN
        IF v_entity_id <> v_user_id::text THEN
          RAISE EXCEPTION 'ownership_violation' USING ERRCODE = 'P0001';
        END IF;

        v_pr_tier := public._sync_require_text(v_payload, 'visibility_tier');
        IF v_pr_tier NOT IN ('anonymous', 'public') THEN
          RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
        END IF;
        v_pr_updated_at := public._sync_require_utc_ts(v_payload, 'updated_at');

        SELECT * INTO v_pr_saved
        FROM public.profiles
        WHERE user_id = v_user_id
        FOR UPDATE;

        -- Only visibility_tier + updated_at may be mutated by sync_push;
        -- display identity fields remain Edge-Function authoritative.
        IF v_pr_updated_at > v_pr_saved.updated_at THEN
          UPDATE public.profiles
          SET visibility_tier = v_pr_tier,
              updated_at = v_pr_updated_at
          WHERE user_id = v_user_id
          RETURNING * INTO v_pr_saved;
          v_touched_rev := v_pr_saved.server_rev;
        END IF;

        v_canonical := public._sync_profile_event_to_json(v_pr_saved);
      END IF;

      -- Record applied event in idempotency ledger
      INSERT INTO public.sync_events (
        event_id, user_id, entity_type, entity_id,
        result_status, result_payload, applied_at
      ) VALUES (
        v_event_id, v_user_id, v_entity_type, v_entity_id,
        'applied', v_canonical, now()
      );

      IF v_touched_rev IS NOT NULL THEN
        v_high_water := GREATEST(COALESCE(v_high_water, v_touched_rev), v_touched_rev);
      END IF;

      v_results := v_results || jsonb_build_array(jsonb_build_object(
        'event_id', v_event_id,
        'status', 'applied',
        'error_code', NULL,
        'canonical', v_canonical
      ));

    EXCEPTION WHEN OTHERS THEN
      -- Savepoint rolled back all writes for this event.
      v_err_code := CASE
        WHEN SQLERRM IN (
          'invalid_payload',
          'unsupported_entity',
          'invalid_operation',
          'ownership_violation'
        ) THEN SQLERRM
        WHEN SQLSTATE IN ('23514', '22P02', '22007', '22008', '22003') THEN 'invalid_payload'
        ELSE 'invalid_payload'
      END;

      v_results := v_results || jsonb_build_array(jsonb_build_object(
        'event_id', v_event_id,
        'status', 'rejected',
        'error_code', v_err_code,
        'canonical', NULL
      ));
    END;
  END LOOP;

  RETURN jsonb_build_object(
    'results', v_results,
    'server_rev_high_water', COALESCE(v_high_water, 0)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.sync_push(text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_push(text, jsonb) TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. Public RPC: sync_pull
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.sync_pull(
  p_device_public_key text,
  p_since_rev bigint DEFAULT 0,
  p_limit integer DEFAULT 500
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_limit integer;
  v_rows jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_next_since_rev bigint;
  v_latest_rev bigint;
  v_profile_json jsonb := NULL;
  v_row_count integer := 0;
  v_rec record;
BEGIN
  -- 1. Auth & active device binding checks
  v_profile := public._sync_require_auth_context(p_device_public_key);
  v_user_id := v_profile.user_id;

  -- 2. Parameter validation & clamping
  IF p_since_rev IS NULL OR p_since_rev < 0 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 500), 1), 1000);
  v_next_since_rev := p_since_rev;

  -- 3. Collect up to v_limit + 1 rows across all sync entity tables in server_rev order
  FOR v_rec IN
    SELECT entity_type, server_rev, payload
    FROM (
      SELECT 'habit'::text AS entity_type, h.server_rev, public._sync_habit_to_json(h) AS payload
      FROM public.habits h
      WHERE h.user_id = v_user_id AND h.server_rev > p_since_rev

      UNION ALL

      SELECT 'habit_pause_period'::text AS entity_type, p.server_rev, public._sync_pause_to_json(p) AS payload
      FROM public.habit_pause_periods p
      WHERE p.user_id = v_user_id AND p.server_rev > p_since_rev

      UNION ALL

      SELECT 'check_in'::text AS entity_type, c.server_rev, public._sync_check_in_to_json(c) AS payload
      FROM public.check_ins c
      WHERE c.user_id = v_user_id AND c.server_rev > p_since_rev

      UNION ALL

      SELECT 'shield_usage'::text AS entity_type, s.server_rev, public._sync_shield_to_json(s) AS payload
      FROM public.shield_usages s
      WHERE s.user_id = v_user_id AND s.server_rev > p_since_rev

      UNION ALL

      SELECT 'badge_unlock'::text AS entity_type, b.server_rev, public._sync_badge_to_json(b) AS payload
      FROM public.badge_unlocks b
      WHERE b.user_id = v_user_id AND b.server_rev > p_since_rev
    ) AS unioned
    ORDER BY server_rev ASC
    LIMIT v_limit + 1
  LOOP
    v_row_count := v_row_count + 1;
    IF v_row_count > v_limit THEN
      v_has_more := true;
      EXIT;
    END IF;

    v_rows := v_rows || jsonb_build_array(jsonb_build_object(
      'entity_type', v_rec.entity_type,
      'server_rev', v_rec.server_rev,
      'payload', v_rec.payload
    ));
    v_next_since_rev := v_rec.server_rev;
  END LOOP;

  -- 4. Compute latest_rev across owner's profile and entity tables
  SELECT GREATEST(
    v_profile.server_rev,
    COALESCE((SELECT max(server_rev) FROM public.habits WHERE user_id = v_user_id), 0),
    COALESCE((SELECT max(server_rev) FROM public.habit_pause_periods WHERE user_id = v_user_id), 0),
    COALESCE((SELECT max(server_rev) FROM public.check_ins WHERE user_id = v_user_id), 0),
    COALESCE((SELECT max(server_rev) FROM public.shield_usages WHERE user_id = v_user_id), 0),
    COALESCE((SELECT max(server_rev) FROM public.badge_unlocks WHERE user_id = v_user_id), 0)
  ) INTO v_latest_rev;

  -- 5. Include profile snapshot on initial pull (p_since_rev = 0) or when updated
  IF p_since_rev = 0 OR v_profile.server_rev > p_since_rev THEN
    v_profile_json := public._sync_profile_pull_to_json(v_profile);
  END IF;

  RETURN jsonb_build_object(
    'rows', v_rows,
    'next_since_rev', v_next_since_rev,
    'has_more', v_has_more,
    'profile', v_profile_json,
    'latest_rev', v_latest_rev
  );
END;
$$;

REVOKE ALL ON FUNCTION public.sync_pull(text, bigint, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.sync_pull(text, bigint, integer) TO authenticated;
