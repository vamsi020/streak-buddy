-- Allow deleting a claimed target account when source profiles were merged into it.
-- Without ON DELETE SET NULL, `delete-cloud-account` (scope=account) fails with
-- SQLSTATE 23503 because profiles.merged_into_user_id references the target profile.
BEGIN;

ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_merged_into_user_id_fkey;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_merged_into_user_id_fkey
  FOREIGN KEY (merged_into_user_id)
  REFERENCES public.profiles(user_id)
  ON DELETE SET NULL;

COMMIT;
