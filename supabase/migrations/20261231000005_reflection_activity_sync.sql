-- Spec 006 (R4): reflection activity date cloud sync and account lifecycle.
--
-- Companion ADRs: 014 (weekly reflection cadence + synced date-only log),
-- 013 (Pulse writes use dedicated RPCs; no direct client table writes).
--
-- Contract `public.pulse_activity_sync(p_device_public_key text, p_dates date[])`:
--   * `authenticated` only, `SECURITY DEFINER`, `SET search_path = ''`.
--   * Same auth and active device-binding checks as `pulse_push` via
--     `public._sync_require_auth_context(...)` (preserves the exact
--     `auth_required` / `account_merged` / `device_key_not_bound` contract).
--   * Payload validation rejects with `invalid_payload` (SQLSTATE P0001):
--       - NULL `p_dates` or multidimensional arrays;
--       - NULL elements;
--       - more than 1,000 elements per call;
--       - any date later than UTC today + 1
--         (`(now() AT TIME ZONE 'utc')::date + 1`; UTC+1 accepted, UTC+2
--         rejected).
--     An empty array is valid and performs no inserts.
--   * Inserts the caller-scoped union into `public.pulse_activity_days`
--     (`ON CONFLICT (user_id, activity_date) DO NOTHING`, idempotent replay).
--   * Returns ALL of the caller's stored dates (including prior dates) sorted
--     ascending as unique `YYYY-MM-DD` strings:
--         `{"dates": ["YYYY-MM-DD", ...]}` or `{"dates": []}` when empty.
--     Never accepts or returns text, writing IDs, or topics.
--   * Direct table writes remain denied: `pulse_activity_days` keeps RLS
--     owner-only SELECT and RPC-only writes (no direct DML grants).
--
-- This migration also replaces `claim_account_merge` to union
-- `pulse_activity_days`: source dates are inserted into the target with
-- `ON CONFLICT DO NOTHING`, source rows are deleted, existing target dates are
-- preserved, replay is idempotent, other users are untouched, and
-- `merged_counts` keys stay exactly unchanged for backward compatibility.
--
-- Cloud deletion (`delete-cloud-account` Edge Function) removes server
-- `pulse_activity_days` rows; it never touches local device dates.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Public RPC: pulse_activity_sync (authenticated only)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.pulse_activity_sync(
  p_device_public_key text,
  p_dates date[]
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_profile public.profiles;
  v_user_id uuid;
  v_max_date date := (now() AT TIME ZONE 'utc')::date + 1;
  v_dates jsonb;
BEGIN
  -- 1. Auth & active device binding checks (same invariant as pulse_push)
  v_profile := public._sync_require_auth_context(p_device_public_key);
  v_user_id := v_profile.user_id;

  -- 2. Payload validation
  IF p_dates IS NULL OR COALESCE(array_ndims(p_dates), 0) > 1 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF COALESCE(cardinality(p_dates), 0) > 1000 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  IF EXISTS (SELECT 1 FROM unnest(p_dates) AS t(d) WHERE d IS NULL) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- Reject dates more than 1 day ahead of UTC (UTC+1 accepted, UTC+2 rejected).
  IF EXISTS (SELECT 1 FROM unnest(p_dates) AS t(d) WHERE d > v_max_date) THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  -- 3. Insert the caller-scoped union idempotently (empty array is a no-op).
  INSERT INTO public.pulse_activity_days (user_id, activity_date)
  SELECT DISTINCT v_user_id, t.d
  FROM unnest(p_dates) AS t(d)
  ON CONFLICT (user_id, activity_date) DO NOTHING;

  -- 4. Return ALL of the caller's stored dates, sorted ascending.
  SELECT COALESCE(
    jsonb_agg(to_char(activity_date, 'YYYY-MM-DD') ORDER BY activity_date ASC),
    '[]'::jsonb
  )
  INTO v_dates
  FROM public.pulse_activity_days
  WHERE user_id = v_user_id;

  RETURN jsonb_build_object('dates', v_dates);
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_activity_sync(text, date[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pulse_activity_sync(text, date[]) TO authenticated;

-- ---------------------------------------------------------------------------
-- 2. Replace claim_account_merge from R2 (004) to union pulse_activity_days
--    (all prior Slice 2 + Pulse lifecycle behavior preserved verbatim)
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
  --    -> pulse_writings -> pulse_key_envelopes -> pulse_activity_days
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

    -- 5.8 pulse_activity_days (ADR 014): union source dates into target, then
    --     delete source rows. Existing target dates are preserved, replay is
    --     idempotent, and merged_counts keys stay unchanged.
    INSERT INTO public.pulse_activity_days (user_id, activity_date)
    SELECT p_target_user_id, activity_date
    FROM public.pulse_activity_days
    WHERE user_id = p_source_user_id
    ON CONFLICT (user_id, activity_date) DO NOTHING;

    DELETE FROM public.pulse_activity_days
    WHERE user_id = p_source_user_id;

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
