-- Spec 006 (R2): carry immutable `habits.habit_kind` through sync and claim.
--
-- Companion ADR: 014 (weekly reflection cadence + synced date-only log).
--
-- Contract frozen by Spec 006:
--   * `_sync_habit_to_json` always emits `habit_kind` so `sync_push` canonical
--     responses and `sync_pull` rows carry it.
--   * `sync_push` habit INSERT sets `habit_kind` from the payload
--     (absent/null = 'standard', values outside ('standard','reflection') or
--     non-string reject with `invalid_payload`).
--   * `sync_push` habit UPDATE never changes `habit_kind`; the payload's kind
--     is ignored even if present or invalid, so older clients cannot reset a
--     reflection habit.
--   * `claim_account_merge` transfers source-only habits with their kind and
--     never overwrites an existing target habit's kind.
--
-- Out of scope here: `pulse_activity_sync` RPC/date union/cloud deletion (R4).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Canonical habit JSON includes `habit_kind`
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
    'deleted_at', public._sync_format_utc(p_row.deleted_at),
    'habit_kind', p_row.habit_kind
  );
$$;

REVOKE ALL ON FUNCTION public._sync_habit_to_json(public.habits)
  FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. `sync_push` sets habit_kind on INSERT and ignores it on UPDATE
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
  v_h_kind text;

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
          -- Spec 006: habit_kind is chosen at creation. Absent/null wire
          -- values default to 'standard'; unknown/non-string values are
          -- rejected only on INSERT.
          v_h_kind := COALESCE(
            public._sync_optional_text(v_payload, 'habit_kind'),
            'standard'
          );
          IF v_h_kind NOT IN ('standard', 'reflection') THEN
            RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
          END IF;

          INSERT INTO public.habits (
            id, user_id, title, description, icon_key, color_key,
            frequency_type, target_days_per_week, rest_days_per_week,
            initial_shields, shields_remaining,
            created_at, updated_at, archived_at, deleted_at, habit_kind
          ) VALUES (
            v_h_id, v_user_id, v_h_title, v_h_description, v_h_icon_key, v_h_color_key,
            v_h_freq, v_h_target, v_h_rest,
            v_h_init_shields, v_h_shields_rem,
            v_h_created_at, v_h_updated_at, v_h_archived_at, v_h_deleted_at,
            v_h_kind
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
            -- `habit_kind` is immutable after creation: never included in the
            -- SET list and the payload's kind is ignored on UPDATE so older
            -- clients cannot reset a reflection habit to 'standard'.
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
-- 3. `claim_account_merge` preserves habit_kind (source rows copied, target
--    rows untouched)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.claim_account_merge(
  p_idempotency_key text,
  p_source_user_id uuid,
  p_target_user_id uuid,
  p_device_public_key text,
  p_anonymous_id text DEFAULT NULL,
  p_public_key_fingerprint text DEFAULT NULL,
  p_display_handle text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_now timestamptz := now();
  v_lock_key text;
  v_inserted_key text;
  v_existing_merge public.claim_merges;
  v_prior_merge public.claim_merges;

  v_target_profile public.profiles;
  v_source_profile public.profiles;
  v_device public.device_identities;
  v_target_has_primary boolean;

  v_adopt_anon_id text;
  v_adopt_fp text;
  v_adopt_handle text;

  v_habits_count integer := 0;
  v_pauses_count integer := 0;
  v_check_ins_count integer := 0;
  v_shields_count integer := 0;
  v_badges_count integer := 0;
  v_high_water bigint := 0;
  v_rev bigint;
  v_norm_rev bigint;

  -- Entity merge scratch records
  v_src_h public.habits;
  v_src_p public.habit_pause_periods;
  v_src_c public.check_ins;
  v_tgt_c public.check_ins;
  v_c_winner_note text;
  v_c_winner_deleted_at timestamptz;
  v_c_canon_id text;

  v_src_s public.shield_usages;
  v_tgt_s public.shield_usages;
  v_s_local_mut timestamptz;
  v_s_inc_mut timestamptz;
  v_s_winner_reason text;
  v_s_winner_created_at timestamptz;
  v_s_winner_deleted_at timestamptz;
  v_s_canon_id text;

  v_src_b public.badge_unlocks;
  v_tgt_b public.badge_unlocks;
  v_b_chosen_unlocked_at timestamptz;
  v_b_chosen_habit_id text;

  v_src_pw public.pulse_writings;

  v_result jsonb;
BEGIN
  -- 0. Input validation
  IF p_idempotency_key IS NULL
    OR char_length(btrim(p_idempotency_key)) = 0
    OR char_length(p_idempotency_key) > 128 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF p_target_user_id IS NULL THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF p_device_public_key IS NULL OR char_length(p_device_public_key) <> 43 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF p_source_user_id IS NOT NULL AND p_source_user_id = p_target_user_id THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- 1. Acquire deterministic transaction-scoped advisory lock on sorted
  --    (target_user_id, source_user_id, idempotency_key) to serialize claims.
  SELECT string_agg(part, '|' ORDER BY part COLLATE "C")
  INTO v_lock_key
  FROM (
    SELECT p_target_user_id::text AS part
    UNION ALL
    SELECT COALESCE(p_source_user_id::text, '') AS part
    UNION ALL
    SELECT p_idempotency_key AS part
  ) AS lock_parts;

  PERFORM pg_advisory_xact_lock(hashtextextended(v_lock_key, 0));

  -- 2. Claim idempotency ledger check
  INSERT INTO public.claim_merges (
    idempotency_key,
    source_user_id,
    target_user_id,
    device_public_key,
    status,
    result,
    created_at,
    completed_at
  )
  VALUES (
    p_idempotency_key,
    p_source_user_id,
    p_target_user_id,
    p_device_public_key,
    'pending',
    '{}'::jsonb,
    v_now,
    NULL
  )
  ON CONFLICT (idempotency_key) DO NOTHING
  RETURNING idempotency_key INTO v_inserted_key;

  IF v_inserted_key IS NULL THEN
    SELECT * INTO v_existing_merge
    FROM public.claim_merges
    WHERE idempotency_key = p_idempotency_key;

    IF v_existing_merge.target_user_id = p_target_user_id
      AND v_existing_merge.source_user_id IS NOT DISTINCT FROM p_source_user_id
      AND v_existing_merge.device_public_key = p_device_public_key
      AND v_existing_merge.status = 'merged' THEN
      RETURN jsonb_set(
        v_existing_merge.result,
        '{status}',
        '"already_claimed"'::jsonb,
        true
      );
    END IF;

    RAISE EXCEPTION 'idempotency_key_conflict' USING ERRCODE = 'P0001';
  END IF;

  -- 3. Lock target and optional source profiles in deterministic user_id order
  --    to prevent deadlocks under concurrent cross-account claims.
  IF p_source_user_id IS NOT NULL THEN
    IF p_source_user_id::text < p_target_user_id::text THEN
      SELECT * INTO v_source_profile
      FROM public.profiles
      WHERE user_id = p_source_user_id
      FOR UPDATE;

      SELECT * INTO v_target_profile
      FROM public.profiles
      WHERE user_id = p_target_user_id
      FOR UPDATE;
    ELSE
      SELECT * INTO v_target_profile
      FROM public.profiles
      WHERE user_id = p_target_user_id
      FOR UPDATE;

      SELECT * INTO v_source_profile
      FROM public.profiles
      WHERE user_id = p_source_user_id
      FOR UPDATE;
    END IF;
  ELSE
    SELECT * INTO v_target_profile
    FROM public.profiles
    WHERE user_id = p_target_user_id
    FOR UPDATE;
  END IF;

  IF v_target_profile.user_id IS NULL THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF v_target_profile.merged_into_user_id IS NOT NULL THEN
    RAISE EXCEPTION 'account_merged' USING ERRCODE = 'P0001';
  END IF;

  IF p_source_user_id IS NOT NULL THEN
    IF v_source_profile.user_id IS NULL THEN
      RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
    END IF;

    IF v_source_profile.merged_into_user_id IS NOT NULL THEN
      IF v_source_profile.merged_into_user_id = p_target_user_id THEN
        SELECT * INTO v_prior_merge
        FROM public.claim_merges
        WHERE source_user_id = p_source_user_id
          AND target_user_id = p_target_user_id
          AND status = 'merged'
        ORDER BY completed_at DESC NULLS LAST, created_at DESC
        LIMIT 1;

        IF FOUND THEN
          v_result := jsonb_set(
            v_prior_merge.result,
            '{status}',
            '"already_claimed"'::jsonb,
            true
          );

          UPDATE public.claim_merges
          SET status = 'merged',
              result = v_result,
              completed_at = v_now
          WHERE idempotency_key = p_idempotency_key;

          RETURN v_result;
        END IF;
      END IF;

      RAISE EXCEPTION 'account_merged' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  -- Verify device_identities ownership rules
  SELECT * INTO v_device
  FROM public.device_identities
  WHERE public_key_b64 = p_device_public_key
  FOR UPDATE;

  IF p_source_user_id IS NOT NULL THEN
    IF v_device.public_key_b64 IS NULL THEN
      RAISE EXCEPTION 'device_key_not_bound' USING ERRCODE = 'P0001';
    END IF;

    IF v_device.user_id <> p_source_user_id THEN
      IF v_device.revoked_at IS NULL THEN
        RAISE EXCEPTION 'device_key_already_bound' USING ERRCODE = 'P0001';
      ELSE
        RAISE EXCEPTION 'device_key_not_bound' USING ERRCODE = 'P0001';
      END IF;
    END IF;

    IF v_device.revoked_at IS NOT NULL THEN
      RAISE EXCEPTION 'device_key_not_bound' USING ERRCODE = 'P0001';
    END IF;
  ELSE
    -- Local-only claim: key must be unbound or belong to target (never actively
    -- bound to a third user).
    IF v_device.public_key_b64 IS NOT NULL THEN
      IF v_device.user_id <> p_target_user_id AND v_device.revoked_at IS NULL THEN
        RAISE EXCEPTION 'device_key_already_bound' USING ERRCODE = 'P0001';
      END IF;
    ELSE
      IF p_anonymous_id IS NULL OR char_length(btrim(p_anonymous_id)) = 0
        OR p_public_key_fingerprint IS NULL OR char_length(btrim(p_public_key_fingerprint)) = 0
        OR p_display_handle IS NULL OR char_length(btrim(p_display_handle)) = 0 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;
    END IF;
  END IF;

  v_high_water := v_target_profile.server_rev;

  -- 4. Bind/transfer device identities and apply confirmed handle rule:
  v_target_has_primary := (v_target_profile.primary_device_key IS NOT NULL);

  IF NOT v_target_has_primary THEN
    IF v_device.public_key_b64 IS NOT NULL THEN
      v_adopt_anon_id := v_device.anonymous_id;
      v_adopt_fp := v_device.public_key_fingerprint;
      v_adopt_handle := v_device.display_handle;

      UPDATE public.device_identities
      SET is_primary = false,
          updated_at = v_now
      WHERE user_id = p_target_user_id
        AND is_primary = true
        AND revoked_at IS NULL
        AND public_key_b64 <> p_device_public_key;

      UPDATE public.device_identities
      SET user_id = p_target_user_id,
          is_primary = true,
          revoked_at = NULL,
          updated_at = v_now
      WHERE public_key_b64 = p_device_public_key
      RETURNING server_rev INTO v_rev;
      v_high_water := GREATEST(v_high_water, v_rev);
    ELSE
      v_adopt_anon_id := btrim(p_anonymous_id);
      v_adopt_fp := btrim(p_public_key_fingerprint);
      v_adopt_handle := btrim(p_display_handle);

      UPDATE public.device_identities
      SET is_primary = false,
          updated_at = v_now
      WHERE user_id = p_target_user_id
        AND is_primary = true
        AND revoked_at IS NULL;

      INSERT INTO public.device_identities (
        public_key_b64,
        user_id,
        anonymous_id,
        public_key_fingerprint,
        display_handle,
        is_primary,
        revoked_at,
        created_at,
        updated_at
      ) VALUES (
        p_device_public_key,
        p_target_user_id,
        v_adopt_anon_id,
        v_adopt_fp,
        v_adopt_handle,
        true,
        NULL,
        v_now,
        v_now
      )
      RETURNING server_rev INTO v_rev;
      v_high_water := GREATEST(v_high_water, v_rev);
    END IF;

    UPDATE public.profiles
    SET primary_device_key = p_device_public_key,
        display_handle = v_adopt_handle,
        anonymous_id = v_adopt_anon_id,
        public_key_fingerprint = v_adopt_fp,
        updated_at = GREATEST(updated_at, v_now)
    WHERE user_id = p_target_user_id
    RETURNING * INTO v_target_profile;
    v_high_water := GREATEST(v_high_water, v_target_profile.server_rev);
  ELSE
    IF v_device.public_key_b64 IS NOT NULL THEN
      IF NOT (
        v_device.user_id = p_target_user_id
        AND v_device.is_primary = true
        AND v_device.revoked_at IS NULL
      ) THEN
        UPDATE public.device_identities
        SET user_id = p_target_user_id,
            is_primary = false,
            revoked_at = NULL,
            updated_at = v_now
        WHERE public_key_b64 = p_device_public_key
        RETURNING server_rev INTO v_rev;
        v_high_water := GREATEST(v_high_water, v_rev);
      END IF;
    ELSE
      INSERT INTO public.device_identities (
        public_key_b64,
        user_id,
        anonymous_id,
        public_key_fingerprint,
        display_handle,
        is_primary,
        revoked_at,
        created_at,
        updated_at
      ) VALUES (
        p_device_public_key,
        p_target_user_id,
        btrim(p_anonymous_id),
        btrim(p_public_key_fingerprint),
        btrim(p_display_handle),
        false,
        NULL,
        v_now,
        v_now
      )
      RETURNING server_rev INTO v_rev;
      v_high_water := GREATEST(v_high_water, v_rev);
    END IF;
  END IF;

  -- Transfer any remaining source device bindings as secondary.
  IF p_source_user_id IS NOT NULL THEN
    WITH moved_devices AS (
      UPDATE public.device_identities
      SET user_id = p_target_user_id,
          is_primary = false,
          updated_at = v_now
      WHERE user_id = p_source_user_id
      RETURNING server_rev
    )
    SELECT max(server_rev) INTO v_norm_rev FROM moved_devices;

    IF v_norm_rev IS NOT NULL THEN
      v_high_water := GREATEST(v_high_water, v_norm_rev);
    END IF;
  END IF;

  -- 5. Deterministic merge of source entities in dependency order:
  --    habits -> habit_pause_periods -> check_ins -> shield_usages -> badge_unlocks
  --    -> pulse_writings -> pulse_key_envelopes
  IF p_source_user_id IS NOT NULL THEN
    -- 5.1 habits (id is a global PK so source rows never collide with target
    --     rows; ownership transfer copies the immutable habit_kind unchanged
    --     and an existing target habit's kind is never overwritten)
    FOR v_src_h IN
      SELECT *
      FROM public.habits
      WHERE user_id = p_source_user_id
      ORDER BY id COLLATE "C"
    LOOP
      UPDATE public.habits
      SET user_id = p_target_user_id
      WHERE id = v_src_h.id
      RETURNING server_rev INTO v_rev;

      v_habits_count := v_habits_count + 1;
      v_high_water := GREATEST(v_high_water, v_rev);
    END LOOP;

    -- 5.2 habit_pause_periods
    FOR v_src_p IN
      SELECT *
      FROM public.habit_pause_periods
      WHERE user_id = p_source_user_id
      ORDER BY id COLLATE "C"
    LOOP
      UPDATE public.habit_pause_periods
      SET user_id = p_target_user_id
      WHERE id = v_src_p.id
      RETURNING server_rev INTO v_rev;

      v_pauses_count := v_pauses_count + 1;
      v_high_water := GREATEST(v_high_water, v_rev);
    END LOOP;

    -- Normalize any still-open pause periods on active merged habits.
    WITH closed_pauses AS (
      UPDATE public.habit_pause_periods p
      SET end_date = p.start_date,
          ended_at = COALESCE(h.updated_at, p.started_at)
      FROM public.habits h
      WHERE p.user_id = p_target_user_id
        AND h.user_id = p_target_user_id
        AND h.id = p.habit_id
        AND h.archived_at IS NULL
        AND p.deleted_at IS NULL
        AND (p.end_date IS NULL OR p.ended_at IS NULL)
      RETURNING p.server_rev
    )
    SELECT max(server_rev) INTO v_norm_rev FROM closed_pauses;

    IF v_norm_rev IS NOT NULL THEN
      v_high_water := GREATEST(v_high_water, v_norm_rev);
    END IF;

    -- 5.3 check_ins
    FOR v_src_c IN
      SELECT *
      FROM public.check_ins
      WHERE user_id = p_source_user_id
      ORDER BY habit_id COLLATE "C", local_date, id COLLATE "C"
    LOOP
      SELECT * INTO v_tgt_c
      FROM public.check_ins
      WHERE user_id = p_target_user_id
        AND habit_id = v_src_c.habit_id
        AND local_date = v_src_c.local_date
      FOR UPDATE;

      IF NOT FOUND THEN
        UPDATE public.check_ins
        SET user_id = p_target_user_id
        WHERE id = v_src_c.id
        RETURNING server_rev INTO v_rev;
      ELSE
        IF v_src_c.updated_at > v_tgt_c.updated_at THEN
          v_c_winner_note := v_src_c.note;
          v_c_winner_deleted_at := v_src_c.deleted_at;
        ELSIF v_src_c.updated_at < v_tgt_c.updated_at THEN
          v_c_winner_note := v_tgt_c.note;
          v_c_winner_deleted_at := v_tgt_c.deleted_at;
        ELSIF v_tgt_c.deleted_at IS NOT NULL THEN
          v_c_winner_note := v_tgt_c.note;
          v_c_winner_deleted_at := v_tgt_c.deleted_at;
        ELSIF v_src_c.deleted_at IS NOT NULL THEN
          v_c_winner_note := v_src_c.note;
          v_c_winner_deleted_at := v_src_c.deleted_at;
        ELSE
          v_c_winner_note := v_tgt_c.note;
          v_c_winner_deleted_at := v_tgt_c.deleted_at;
        END IF;

        v_c_canon_id := public._sync_min_lex(v_tgt_c.id, v_src_c.id);

        DELETE FROM public.check_ins WHERE id = v_src_c.id;

        UPDATE public.check_ins
        SET id = v_c_canon_id,
            note = v_c_winner_note,
            created_at = LEAST(v_tgt_c.created_at, v_src_c.created_at),
            updated_at = GREATEST(v_tgt_c.updated_at, v_src_c.updated_at),
            deleted_at = v_c_winner_deleted_at
        WHERE id = v_tgt_c.id
        RETURNING server_rev INTO v_rev;
      END IF;

      v_check_ins_count := v_check_ins_count + 1;
      v_high_water := GREATEST(v_high_water, v_rev);
    END LOOP;

    -- 5.4 shield_usages
    FOR v_src_s IN
      SELECT *
      FROM public.shield_usages
      WHERE user_id = p_source_user_id
      ORDER BY habit_id COLLATE "C", covered_date, id COLLATE "C"
    LOOP
      SELECT * INTO v_tgt_s
      FROM public.shield_usages
      WHERE user_id = p_target_user_id
        AND habit_id = v_src_s.habit_id
        AND covered_date = v_src_s.covered_date
      FOR UPDATE;

      IF NOT FOUND THEN
        UPDATE public.shield_usages
        SET user_id = p_target_user_id
        WHERE id = v_src_s.id
        RETURNING server_rev INTO v_rev;
      ELSE
        v_s_local_mut := COALESCE(v_tgt_s.deleted_at, v_tgt_s.created_at);
        v_s_inc_mut := COALESCE(v_src_s.deleted_at, v_src_s.created_at);

        IF v_s_inc_mut > v_s_local_mut THEN
          v_s_winner_reason := v_src_s.reason;
          v_s_winner_created_at := v_src_s.created_at;
          v_s_winner_deleted_at := v_src_s.deleted_at;
        ELSIF v_s_inc_mut < v_s_local_mut THEN
          v_s_winner_reason := v_tgt_s.reason;
          v_s_winner_created_at := v_tgt_s.created_at;
          v_s_winner_deleted_at := v_tgt_s.deleted_at;
        ELSIF v_tgt_s.deleted_at IS NOT NULL THEN
          v_s_winner_reason := v_tgt_s.reason;
          v_s_winner_created_at := v_tgt_s.created_at;
          v_s_winner_deleted_at := v_tgt_s.deleted_at;
        ELSIF v_src_s.deleted_at IS NOT NULL THEN
          v_s_winner_reason := v_src_s.reason;
          v_s_winner_created_at := v_src_s.created_at;
          v_s_winner_deleted_at := v_src_s.deleted_at;
        ELSE
          v_s_winner_reason := v_tgt_s.reason;
          v_s_winner_created_at := v_tgt_s.created_at;
          v_s_winner_deleted_at := v_tgt_s.deleted_at;
        END IF;

        v_s_canon_id := public._sync_min_lex(v_tgt_s.id, v_src_s.id);

        DELETE FROM public.shield_usages WHERE id = v_src_s.id;

        UPDATE public.shield_usages
        SET id = v_s_canon_id,
            reason = v_s_winner_reason,
            created_at = v_s_winner_created_at,
            deleted_at = v_s_winner_deleted_at
        WHERE id = v_tgt_s.id
        RETURNING server_rev INTO v_rev;
      END IF;

      v_shields_count := v_shields_count + 1;
      v_high_water := GREATEST(v_high_water, v_rev);
    END LOOP;

    -- 5.5 badge_unlocks
    FOR v_src_b IN
      SELECT *
      FROM public.badge_unlocks
      WHERE user_id = p_source_user_id
      ORDER BY badge_id COLLATE "C"
    LOOP
      SELECT * INTO v_tgt_b
      FROM public.badge_unlocks
      WHERE user_id = p_target_user_id
        AND badge_id = v_src_b.badge_id
      FOR UPDATE;

      IF NOT FOUND THEN
        UPDATE public.badge_unlocks
        SET user_id = p_target_user_id
        WHERE user_id = p_source_user_id
          AND badge_id = v_src_b.badge_id
        RETURNING server_rev INTO v_rev;
      ELSE
        IF v_src_b.unlocked_at < v_tgt_b.unlocked_at THEN
          v_b_chosen_unlocked_at := v_src_b.unlocked_at;
          v_b_chosen_habit_id := v_src_b.habit_id;
        ELSIF v_src_b.unlocked_at > v_tgt_b.unlocked_at THEN
          v_b_chosen_unlocked_at := v_tgt_b.unlocked_at;
          v_b_chosen_habit_id := v_tgt_b.habit_id;
        ELSE
          v_b_chosen_unlocked_at := v_tgt_b.unlocked_at;
          IF v_tgt_b.habit_id IS NULL THEN
            v_b_chosen_habit_id := v_src_b.habit_id;
          ELSIF v_src_b.habit_id IS NULL THEN
            v_b_chosen_habit_id := v_tgt_b.habit_id;
          ELSE
            v_b_chosen_habit_id := public._sync_min_lex(v_tgt_b.habit_id, v_src_b.habit_id);
          END IF;
        END IF;

        DELETE FROM public.badge_unlocks
        WHERE user_id = p_source_user_id
          AND badge_id = v_src_b.badge_id;

        UPDATE public.badge_unlocks
        SET habit_id = v_b_chosen_habit_id,
            unlocked_at = v_b_chosen_unlocked_at
        WHERE user_id = p_target_user_id
          AND badge_id = v_src_b.badge_id
        RETURNING server_rev INTO v_rev;
      END IF;

      v_badges_count := v_badges_count + 1;
      v_high_water := GREATEST(v_high_water, v_rev);
    END LOOP;

    -- 5.6 pulse_writings: move ALL source rows to target, never dropping rows
    --     even when target ends up with > 3 active writings in a week_key.
    --     Trigger bumps pulse_server_rev_seq (kept separate from Slice 2 v_high_water).
    FOR v_src_pw IN
      SELECT *
      FROM public.pulse_writings
      WHERE author_id = p_source_user_id
      ORDER BY id
    LOOP
      UPDATE public.pulse_writings
      SET author_id = p_target_user_id
      WHERE id = v_src_pw.id;
    END LOOP;

    -- 5.7 pulse_key_envelopes (ADR 012): move source envelope ONLY when target
    --     has no envelope yet. When both exist, preserve target's envelope.
    UPDATE public.pulse_key_envelopes
    SET user_id = p_target_user_id
    WHERE user_id = p_source_user_id
      AND NOT EXISTS (
        SELECT 1
        FROM public.pulse_key_envelopes
        WHERE user_id = p_target_user_id
      );

    -- 6. Mark source profile as merged into target (blocks future source sync RPCs).
    UPDATE public.profiles
    SET merged_into_user_id = p_target_user_id,
        primary_device_key = NULL,
        updated_at = GREATEST(updated_at, v_now)
    WHERE user_id = p_source_user_id
    RETURNING server_rev INTO v_rev;
    v_high_water := GREATEST(v_high_water, v_rev);
  END IF;

  -- 7. Store result in claim_merges and return
  --    Keep merged_counts keys identical to Slice 2 for strict backward
  --    compatibility (e.g. 003_claim_merge.sql exact equality assertions).
  v_result := jsonb_build_object(
    'status', 'claimed',
    'target_user_id', p_target_user_id::text,
    'primary_handle', v_target_profile.display_handle,
    'merged_counts', jsonb_build_object(
      'habits', v_habits_count,
      'habit_pause_periods', v_pauses_count,
      'check_ins', v_check_ins_count,
      'shield_usages', v_shields_count,
      'badge_unlocks', v_badges_count
    ),
    'server_rev', v_high_water
  );

  UPDATE public.claim_merges
  SET status = 'merged',
      result = v_result,
      completed_at = v_now
  WHERE idempotency_key = p_idempotency_key;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.claim_account_merge(text, uuid, uuid, text, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_account_merge(text, uuid, uuid, text, text, text, text)
  TO service_role;

COMMIT;
