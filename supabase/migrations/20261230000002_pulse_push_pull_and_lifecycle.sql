-- Social Pulse Core (S6): pulse_events ledger, pulse_push / pulse_pull
-- SECURITY DEFINER RPCs, and claim_account_merge pulse lifecycle extension.
--
-- Companion ADRs: 004 (RPC-only writes), 005 (transactional claim merge),
-- 009 (owner-only recovery envelopes), 012 (key conflict on claim),
-- 013 (dedicated pulse RPCs separate from sync_push/sync_pull).
--
-- Wire contracts match lib/domain/pulse/pulse_wire.dart and
-- test/fixtures/pulse_quota_vectors.json.

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. Pulse event ledger (idempotent replay; unreachable by clients)
-- ---------------------------------------------------------------------------

CREATE TABLE public.pulse_events (
  event_id uuid NOT NULL,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  device_public_key text NOT NULL,
  operation text NOT NULL CHECK (operation IN ('upsert', 'delete')),
  writing_id uuid NOT NULL,
  applied_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, event_id)
);

ALTER TABLE public.pulse_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.pulse_events FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Internal helper functions (not callable by PUBLIC, anon, authenticated)
-- ---------------------------------------------------------------------------

-- Serializes a pulse_writings row to the PulseWritingWire JSON shape.
CREATE OR REPLACE FUNCTION public._pulse_writing_to_json(p_row public.pulse_writings)
RETURNS jsonb
LANGUAGE sql
IMMUTABLE
SET search_path = ''
AS $$
  SELECT jsonb_build_object(
    'id', p_row.id::text,
    'author_id', p_row.author_id::text,
    'question_id', p_row.question_id,
    'body_ciphertext', p_row.body_ciphertext,
    'body_nonce', p_row.body_nonce,
    'cipher_version', p_row.cipher_version,
    'week_key', to_char(p_row.week_key, 'YYYY-MM-DD'),
    'revision', p_row.revision,
    'created_at', public._sync_format_utc(p_row.created_at),
    'updated_at', public._sync_format_utc(p_row.updated_at),
    'deleted_at', public._sync_format_utc(p_row.deleted_at),
    'server_rev', p_row.server_rev
  );
$$;

-- Validates that p_week_key is a Monday and matches the Monday of p_created_at
-- shifted by any UTC offset in [-14h, +14h] (covers UTC-12..UTC+14).
CREATE OR REPLACE FUNCTION public._pulse_is_week_key_plausible(
  p_week_key date,
  p_created_at timestamptz
)
RETURNS boolean
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
DECLARE
  v_week_start_utc timestamptz;
BEGIN
  IF p_week_key IS NULL OR p_created_at IS NULL THEN
    RETURN false;
  END IF;

  IF EXTRACT(ISODOW FROM p_week_key) <> 1 THEN
    RETURN false;
  END IF;

  v_week_start_utc := (p_week_key::timestamp AT TIME ZONE 'UTC');
  RETURN p_created_at >= (v_week_start_utc - interval '14 hours')
     AND p_created_at <  (v_week_start_utc + interval '7 days' + interval '14 hours');
END;
$$;

REVOKE ALL ON FUNCTION
  public._pulse_writing_to_json(public.pulse_writings),
  public._pulse_is_week_key_plausible(date, timestamptz)
FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Public RPC: pulse_push (authenticated only)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.pulse_push(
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

  -- Per-event vars
  v_event_id_raw text;
  v_event_id uuid;
  v_operation text;
  v_writing jsonb;
  v_writing_id_raw text;
  v_writing_id uuid;
  v_question_id text;
  v_body_ciphertext text;
  v_body_nonce text;
  v_cipher_version integer;
  v_week_key_raw text;
  v_week_key date;
  v_created_at timestamptz;
  v_updated_at timestamptz;
  v_deleted_at timestamptz;

  v_existing_event public.pulse_events;
  v_existing public.pulse_writings;
  v_saved public.pulse_writings;
  v_active_count integer;
  v_incoming_wins boolean;
  v_err_code text;
  v_err_msg text;
BEGIN
  -- 1. Auth & active device binding checks (same invariant as sync_push)
  v_profile := public._sync_require_auth_context(p_device_public_key);
  v_user_id := v_profile.user_id;

  -- 2. Serialize all pulse writes for this user so concurrent pushes cannot
  --    race past the 3/week quota.
  PERFORM pg_advisory_xact_lock(hashtextextended('pulse:' || v_user_id::text, 0));

  -- 3. Batch validation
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

  -- 4. Ordered per-event savepoint processing
  FOR v_elem IN SELECT value FROM jsonb_array_elements(p_events)
  LOOP
    v_event_id_raw := NULL;
    v_event_id := NULL;
    v_writing_id_raw := NULL;
    v_writing_id := NULL;

    IF (v_elem ? 'event_id') AND jsonb_typeof(v_elem -> 'event_id') = 'string' THEN
      v_event_id_raw := v_elem ->> 'event_id';
    END IF;

    BEGIN
      -- Parse and validate event_id (UUID)
      IF v_event_id_raw IS NULL OR char_length(btrim(v_event_id_raw)) = 0 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;
      BEGIN
        v_event_id := v_event_id_raw::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END;

      -- Idempotent replay check in pulse_events ledger
      SELECT * INTO v_existing_event
      FROM public.pulse_events
      WHERE user_id = v_user_id
        AND event_id = v_event_id;

      IF FOUND THEN
        SELECT * INTO v_existing
        FROM public.pulse_writings
        WHERE id = v_existing_event.writing_id
          AND author_id = v_user_id;

        v_results := v_results || jsonb_build_array(jsonb_build_object(
          'event_id', v_event_id::text,
          'status', 'applied',
          'writing_id', v_existing_event.writing_id::text,
          'revision', v_existing.revision
        ));
        CONTINUE;
      END IF;

      -- Validate operation
      v_operation := public._sync_require_text(v_elem, 'operation');
      IF v_operation NOT IN ('upsert', 'delete') THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      -- Validate writing object
      IF NOT (v_elem ? 'writing') OR jsonb_typeof(v_elem -> 'writing') <> 'object' THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;
      v_writing := v_elem -> 'writing';

      -- Validate writing.id (UUID)
      v_writing_id_raw := public._sync_require_text(v_writing, 'id');
      BEGIN
        v_writing_id := v_writing_id_raw::uuid;
      EXCEPTION WHEN invalid_text_representation THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END;

      -- Optional question_id
      v_question_id := public._sync_optional_text(v_writing, 'question_id');
      IF v_question_id IS NOT NULL AND char_length(btrim(v_question_id)) = 0 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      -- Required non-empty ciphertext and nonce
      v_body_ciphertext := public._sync_require_text(v_writing, 'body_ciphertext');
      IF char_length(btrim(v_body_ciphertext)) = 0 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      v_body_nonce := public._sync_require_text(v_writing, 'body_nonce');
      IF char_length(btrim(v_body_nonce)) = 0 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      -- Optional cipher_version (default 1, must be >= 1)
      IF (v_writing ? 'cipher_version') AND jsonb_typeof(v_writing -> 'cipher_version') <> 'null' THEN
        v_cipher_version := public._sync_require_int(v_writing, 'cipher_version');
      ELSE
        v_cipher_version := 1;
      END IF;
      IF v_cipher_version < 1 THEN
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      END IF;

      -- Required UTC ISO timestamps
      v_created_at := public._sync_require_utc_ts(v_writing, 'created_at');
      v_updated_at := public._sync_require_utc_ts(v_writing, 'updated_at');
      v_deleted_at := public._sync_optional_utc_ts(v_writing, 'deleted_at');

      IF v_operation = 'delete' THEN
        v_deleted_at := COALESCE(v_deleted_at, v_updated_at);
      END IF;

      -- Validate week_key format and [-14h, +14h] Monday plausibility
      IF NOT (v_writing ? 'week_key') OR jsonb_typeof(v_writing -> 'week_key') <> 'string' THEN
        RAISE EXCEPTION 'invalid_week_key' USING ERRCODE = 'P0001';
      END IF;
      v_week_key_raw := v_writing ->> 'week_key';
      BEGIN
        v_week_key := public._sync_parse_date(v_week_key_raw);
      EXCEPTION WHEN OTHERS THEN
        RAISE EXCEPTION 'invalid_week_key' USING ERRCODE = 'P0001';
      END;

      IF NOT public._pulse_is_week_key_plausible(v_week_key, v_created_at) THEN
        RAISE EXCEPTION 'invalid_week_key' USING ERRCODE = 'P0001';
      END IF;

      -- Lock existing row (if any)
      SELECT * INTO v_existing
      FROM public.pulse_writings
      WHERE id = v_writing_id
      FOR UPDATE;

      IF NOT FOUND THEN
        -- New row: enforce 3 active writings per (author_id, week_key)
        IF v_deleted_at IS NULL THEN
          SELECT count(*) INTO v_active_count
          FROM public.pulse_writings
          WHERE author_id = v_user_id
            AND week_key = v_week_key
            AND deleted_at IS NULL;

          IF v_active_count >= 3 THEN
            RAISE EXCEPTION 'weekly_quota_exceeded' USING ERRCODE = 'P0001';
          END IF;
        END IF;

        INSERT INTO public.pulse_writings (
          id, author_id, question_id, body_ciphertext, body_nonce,
          cipher_version, week_key, revision, created_at, updated_at, deleted_at
        ) VALUES (
          v_writing_id, v_user_id, v_question_id, v_body_ciphertext, v_body_nonce,
          v_cipher_version, v_week_key, 1, v_created_at, v_updated_at, v_deleted_at
        )
        RETURNING * INTO v_saved;
      ELSIF v_existing.author_id <> v_user_id THEN
        -- Never overwrite or reveal another author's row
        RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
      ELSE
        -- Existing row owned by caller:
        --   * week_key and created_at are immutable
        --   * newer updated_at wins
        --   * tombstone (deleted_at IS NOT NULL) wins ties
        v_incoming_wins := false;
        IF v_updated_at > v_existing.updated_at THEN
          v_incoming_wins := true;
        ELSIF v_updated_at = v_existing.updated_at
          AND v_deleted_at IS NOT NULL
          AND v_existing.deleted_at IS NULL THEN
          v_incoming_wins := true;
        END IF;

        IF v_incoming_wins THEN
          -- Guard against resurrecting a deleted writing past the weekly quota
          IF v_existing.deleted_at IS NOT NULL AND v_deleted_at IS NULL THEN
            SELECT count(*) INTO v_active_count
            FROM public.pulse_writings
            WHERE author_id = v_user_id
              AND week_key = v_existing.week_key
              AND deleted_at IS NULL;

            IF v_active_count >= 3 THEN
              RAISE EXCEPTION 'weekly_quota_exceeded' USING ERRCODE = 'P0001';
            END IF;
          END IF;

          UPDATE public.pulse_writings
          SET question_id = v_question_id,
              body_ciphertext = v_body_ciphertext,
              body_nonce = v_body_nonce,
              cipher_version = v_cipher_version,
              updated_at = v_updated_at,
              deleted_at = v_deleted_at,
              revision = v_existing.revision + 1
          WHERE id = v_writing_id
          RETURNING * INTO v_saved;
        ELSE
          -- Stale update or non-tombstone tie against tombstone: keep server state
          v_saved := v_existing;
        END IF;
      END IF;

      -- Record applied event in idempotency ledger
      INSERT INTO public.pulse_events (
        event_id, user_id, device_public_key, operation, writing_id, applied_at
      ) VALUES (
        v_event_id, v_user_id, p_device_public_key, v_operation, v_writing_id, now()
      );

      v_results := v_results || jsonb_build_array(jsonb_build_object(
        'event_id', v_event_id::text,
        'status', 'applied',
        'writing_id', v_writing_id::text,
        'revision', v_saved.revision
      ));

    EXCEPTION WHEN OTHERS THEN
      -- Savepoint rolled back all writes for this event.
      v_err_code := CASE
        WHEN SQLERRM IN (
          'weekly_quota_exceeded',
          'invalid_week_key',
          'invalid_payload'
        ) THEN SQLERRM
        ELSE 'invalid_payload'
      END;

      v_err_msg := CASE v_err_code
        WHEN 'weekly_quota_exceeded' THEN 'Weekly writing quota (3) exceeded for this week_key.'
        WHEN 'invalid_week_key' THEN 'week_key must be a valid Monday matching created_at within [-14h, +14h].'
        ELSE 'Invalid pulse_push event payload.'
      END;

      v_results := v_results || jsonb_build_array(jsonb_build_object(
        'event_id', v_event_id_raw,
        'status', 'rejected',
        'writing_id', v_writing_id_raw,
        'error_code', v_err_code,
        'message', v_err_msg
      ));
    END;
  END LOOP;

  RETURN jsonb_build_object('results', v_results);
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_push(text, jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pulse_push(text, jsonb) TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. Public RPC: pulse_pull (authenticated only)
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.pulse_pull(
  p_device_public_key text,
  p_since_rev bigint DEFAULT 0,
  p_limit integer DEFAULT 100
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
  v_writings jsonb := '[]'::jsonb;
  v_has_more boolean := false;
  v_cursor_rev bigint;
  v_row_count integer := 0;
  v_rec public.pulse_writings;
BEGIN
  -- 1. Auth & active device binding checks (same invariant as sync_pull)
  v_profile := public._sync_require_auth_context(p_device_public_key);
  v_user_id := v_profile.user_id;

  -- 2. Parameter validation & clamping
  IF p_since_rev IS NULL OR p_since_rev < 0 THEN
    RAISE EXCEPTION 'invalid_payload' USING ERRCODE = 'P0001';
  END IF;

  v_limit := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
  v_cursor_rev := p_since_rev;

  -- 3. Collect up to v_limit + 1 rows (including tombstones) in server_rev order
  FOR v_rec IN
    SELECT *
    FROM public.pulse_writings
    WHERE author_id = v_user_id
      AND server_rev > p_since_rev
    ORDER BY server_rev ASC
    LIMIT v_limit + 1
  LOOP
    v_row_count := v_row_count + 1;
    IF v_row_count > v_limit THEN
      v_has_more := true;
      EXIT;
    END IF;

    v_writings := v_writings || jsonb_build_array(public._pulse_writing_to_json(v_rec));
    v_cursor_rev := v_rec.server_rev;
  END LOOP;

  RETURN jsonb_build_object(
    'writings', v_writings,
    'cursor_rev', v_cursor_rev,
    'has_more', v_has_more
  );
END;
$$;

REVOKE ALL ON FUNCTION public.pulse_pull(text, bigint, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.pulse_pull(text, bigint, integer) TO authenticated;

-- ---------------------------------------------------------------------------
-- 5. Extend claim_account_merge to move pulse_writings & pulse_key_envelopes
--    (service_role only; preserves Slice 2 behavior 100%)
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
    -- 5.1 habits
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