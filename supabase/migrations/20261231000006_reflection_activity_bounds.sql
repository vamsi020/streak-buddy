-- Spec 006 (R4 fix): enforce the PostgreSQL date lower bound on
-- `public.pulse_activity_sync`.
--
-- Received dates must be finite calendar dates in [0001-01-01, UTC today + 1].
-- Rejecting values below 0001-01-01 (BC dates and `-infinity`) guarantees
-- `to_char(activity_date, 'YYYY-MM-DD')` can never emit an unparseable or
-- ambiguous date to the strict Dart `LocalDate` reader.
--
-- Supersedes the function body from `20261231000005_reflection_activity_sync.sql`
-- without rewriting that committed migration; all auth/device checks, payload
-- limits, union semantics, return shape, and grants are preserved.
--
-- Deployment note: `20261231000005_reflection_activity_sync.sql` was never
-- deployed to any environment (local-only migration work before R4 completion),
-- so no pre-existing `pulse_activity_days` rows can contain dates below
-- 0001-01-01; no data cleanup/backfill is required.

BEGIN;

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

  -- Reject non-finite/BC/out-of-range dates below 0001-01-01 and dates more
  -- than 1 day ahead of UTC (UTC+1 accepted, UTC+2 rejected).
  IF EXISTS (
    SELECT 1
    FROM unnest(p_dates) AS t(d)
    WHERE d < DATE '0001-01-01' OR d > v_max_date
  ) THEN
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

COMMIT;
