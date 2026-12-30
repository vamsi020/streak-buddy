-- Spec 006 (R1): Reflection habit kind and owner-scoped reflection activity days.
--
-- Companion ADRs: 014 (weekly reflection cadence + synced date-only log),
-- 013 (RPC-only Pulse writes; no direct client table writes).
--
-- Out of scope here: `sync_push`/`sync_pull` habit payload integration (R2),
-- `pulse_activity_sync` RPC (R4), `claim_account_merge` date union (R4), and
-- cloud account deletion (R4).

BEGIN;

-- ---------------------------------------------------------------------------
-- 1. `habits.habit_kind`
-- ---------------------------------------------------------------------------

-- Additive defaulted column: existing habits become `'standard'` with zero
-- changes to any other column or row.
ALTER TABLE public.habits
  ADD COLUMN IF NOT EXISTS habit_kind text NOT NULL DEFAULT 'standard'
    CHECK (habit_kind IN ('standard', 'reflection'));

-- ---------------------------------------------------------------------------
-- 2. `pulse_activity_days` (date-only reflection activity log)
-- ---------------------------------------------------------------------------

-- Stores only the local calendar date on which a user created or extended a
-- reflection writing. No text, writing ID, or topic is ever stored here.
CREATE TABLE IF NOT EXISTS public.pulse_activity_days (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  activity_date date NOT NULL,
  PRIMARY KEY (user_id, activity_date)
);

-- ---------------------------------------------------------------------------
-- 3. Row Level Security and deny-by-default privileges
-- ---------------------------------------------------------------------------

ALTER TABLE public.pulse_activity_days ENABLE ROW LEVEL SECURITY;

-- Deny-by-default: Supabase local grants ALL on new relations by default, so
-- revoke before granting owner-column reads. Writes remain RPC-only (ADR 013).
REVOKE ALL ON TABLE public.pulse_activity_days
  FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.pulse_activity_days TO authenticated;

DROP POLICY IF EXISTS pulse_activity_days_select_own
  ON public.pulse_activity_days;
CREATE POLICY pulse_activity_days_select_own
  ON public.pulse_activity_days FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

COMMIT;
