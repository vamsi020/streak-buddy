-- Revoke inherited Supabase default ALL privileges on the sanitized public
-- views. The initial migration revoked PUBLIC/anon only, so the `authenticated`
-- role kept default INSERT/UPDATE/DELETE privileges on the views. Because
-- views are owned by the migration role and auto-updatable, DELETE through
-- `public_profiles` could remove another user's profile (and cascade).
BEGIN;

REVOKE ALL ON TABLE public.public_profiles, public.public_habits
  FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.public_profiles, public.public_habits
  TO authenticated;

COMMIT;
