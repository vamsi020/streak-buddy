-- scripts/seed-local-demo.sql
-- Deterministic local demo data for Slice 2 testing:
--   * 1 demo claimed user (`demo@streak.local`, email OTP works via Mailpit)
--   * 100 seeded users (`seed-001@streak.local` .. `seed-100@streak.local`, first 10 anonymous)
--   * 3 habits per user (daily, weekly, third; some archived)
--   * 100 days of check-ins per user (daily habit = 100 days for demo + first 10 users)
--   * pause periods, shield usages, badge unlocks, primary + secondary device identities
--   * every 3rd user (incl. demo) has visibility_tier = 'public' so public views return rows
--
-- Safe to re-run: removes and re-creates only seeded rows for `seed-%@streak.local`
-- and the demo account's seeded entities. Run against local Postgres:
--   psql "postgresql://postgres:postgres@127.0.0.1:54322/postgres" -f scripts/seed-local-demo.sql

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- Temporary mapping of all seeded accounts (idx = 0 is demo, 1..100 are seed users).
CREATE TEMP TABLE _seed (
  idx int PRIMARY KEY,
  uid uuid NOT NULL,
  tag text NOT NULL,
  email text,
  is_anon boolean NOT NULL,
  pubkey text NOT NULL,
  anon_id text NOT NULL,
  fp text NOT NULL,
  handle text NOT NULL
) ON COMMIT DROP;

WITH raw AS (
  SELECT
    gs AS idx,
    CASE WHEN gs = 0 THEN 'demo' ELSE 'seed-' || lpad(gs::text, 3, '0') END AS tag,
    CASE WHEN gs = 0 THEN 'demo@streak.local'
         WHEN gs <= 10 THEN NULL
         ELSE 'seed-' || lpad(gs::text, 3, '0') || '@streak.local' END AS email,
    CASE WHEN gs = 0 THEN 'streak-buddy-demo-user'
         ELSE 'streak-buddy-seed-user-' || gs::text END AS seed_text,
    CASE WHEN gs = 0 THEN 'streak-buddy-demo-key'
         ELSE 'streak-buddy-seed-key-' || gs::text END AS key_text,
    md5(CASE WHEN gs = 0 THEN 'streak-buddy-demo-user'
             ELSE 'streak-buddy-seed-user-' || gs::text END) AS h
  FROM generate_series(0, 100) AS gs
)
INSERT INTO _seed (idx, uid, tag, email, is_anon, pubkey, anon_id, fp, handle)
SELECT
  idx,
  CASE WHEN idx = 0 THEN
         COALESCE((SELECT id FROM auth.users WHERE email = 'demo@streak.local' LIMIT 1),
                  md5('streak-buddy-demo-user')::uuid)
       ELSE md5('streak-buddy-seed-user-' || idx::text)::uuid END,
  tag,
  email,
  (idx >= 1 AND idx <= 10),
  rtrim(translate(encode(extensions.digest(key_text, 'sha256'), 'base64'), '+/', '-_'), '='),
  'anon_' || substr(h, 1, 16),
  upper(substr(h, 1, 4) || '-' || substr(h, 5, 4) || '-' || substr(h, 9, 4) || '-' || substr(h, 13, 4)),
  CASE WHEN idx = 0 THEN 'Swift-Falcon-4A9F'
       ELSE (ARRAY['Swift','Calm','Bold','Lucky','Bright','Quiet','Brave','Keen','Sunny','Noble'])[((idx - 1) % 10) + 1]
            || '-'
            || (ARRAY['Falcon','Cedar','Otter','Lynx','Robin','Maple','Panda','Heron','Fox','Willow'])[((idx - 1) / 10 % 10) + 1]
            || '-'
            || upper(substr(h, 1, 4))
  END
FROM raw;

-- Clean previous seed users (cascades profiles/entities/devices). Include the
-- 10 anonymous seed users that have NULL email via their deterministic UUIDs.
DELETE FROM auth.users u
WHERE u.email LIKE 'seed-%@streak.local'
   OR EXISTS (
     SELECT 1 FROM generate_series(1, 100) gs
     WHERE u.id = md5('streak-buddy-seed-user-' || gs::text)::uuid
   );

-- Seed user auth rows (skip existing demo row if present).
INSERT INTO auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, confirmation_token, recovery_token, email_change,
  email_change_token_new, email_change_token_current, reauthentication_token,
  phone_change, phone_change_token,
  raw_app_meta_data, raw_user_meta_data,
  created_at, updated_at, is_sso_user, is_anonymous
)
SELECT
  '00000000-0000-0000-0000-000000000000'::uuid,
  s.uid,
  'authenticated',
  'authenticated',
  s.email,
  NULL,
  CASE WHEN s.email IS NOT NULL THEN now() - interval '100 days' ELSE NULL END,
  '', '', '', '', '', '', '', '',
  CASE WHEN s.is_anon
       THEN jsonb_build_object('provider', 'anonymous', 'providers', jsonb_build_array('anonymous'))
       ELSE jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')) END,
  '{}'::jsonb,
  now() - interval '100 days',
  now() - interval '100 days',
  false,
  s.is_anon
FROM _seed s
WHERE s.idx >= 1
   OR NOT EXISTS (SELECT 1 FROM auth.users u WHERE u.id = s.uid OR u.email = s.email);

-- Email identities so GoTrue accepts email OTP sign-in for every email user.
INSERT INTO auth.identities (
  provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at
)
SELECT
  s.uid::text,
  s.uid,
  jsonb_build_object('sub', s.uid::text, 'email', s.email, 'email_verified', true),
  'email',
  now() - interval '1 day',
  now() - interval '100 days',
  now() - interval '1 day'
FROM _seed s
WHERE s.email IS NOT NULL
ON CONFLICT DO NOTHING;

-- Wipe old seeded entities for these accounts before re-inserting.
DELETE FROM public.check_ins WHERE user_id IN (SELECT uid FROM _seed);
DELETE FROM public.habit_pause_periods WHERE user_id IN (SELECT uid FROM _seed);
DELETE FROM public.shield_usages WHERE user_id IN (SELECT uid FROM _seed);
DELETE FROM public.badge_unlocks WHERE user_id IN (SELECT uid FROM _seed);
DELETE FROM public.habits WHERE user_id IN (SELECT uid FROM _seed);

-- Ensure profile rows exist (auth users trigger normally creates them).
INSERT INTO public.profiles (user_id, visibility_tier, created_at, updated_at)
SELECT s.uid, 'anonymous', now() - interval '100 days', now() - interval '1 day'
FROM _seed s
ON CONFLICT (user_id) DO NOTHING;

-- Set primary identity + public visibility (every 3rd user + demo idx 0).
UPDATE public.profiles p
SET visibility_tier = CASE WHEN s.idx % 3 = 0 THEN 'public' ELSE 'anonymous' END,
    primary_device_key = s.pubkey,
    display_handle = s.handle,
    anonymous_id = s.anon_id,
    public_key_fingerprint = s.fp,
    merged_into_user_id = NULL,
    created_at = now() - interval '100 days',
    updated_at = now() - interval '2 hours'
FROM _seed s
WHERE p.user_id = s.uid;

-- Clear competing active primary devices so the partial unique index stays valid.
UPDATE public.device_identities d
SET is_primary = false,
    updated_at = now() - interval '1 hour'
FROM _seed s
WHERE d.user_id = s.uid
  AND d.is_primary
  AND d.public_key_b64 <> s.pubkey;

-- Primary device per user.
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint,
  display_handle, is_primary, revoked_at, created_at, updated_at
)
SELECT
  s.pubkey, s.uid, s.anon_id, s.fp, s.handle, true, NULL,
  now() - interval '100 days', now() - interval '2 hours'
FROM _seed s
ON CONFLICT (public_key_b64) DO UPDATE SET
  user_id = EXCLUDED.user_id,
  anonymous_id = EXCLUDED.anonymous_id,
  public_key_fingerprint = EXCLUDED.public_key_fingerprint,
  display_handle = EXCLUDED.display_handle,
  is_primary = true,
  revoked_at = NULL,
  updated_at = EXCLUDED.updated_at;

-- Secondary device for every 4th user (including some with distinct handle/fingerprint).
INSERT INTO public.device_identities (
  public_key_b64, user_id, anonymous_id, public_key_fingerprint,
  display_handle, is_primary, revoked_at, created_at, updated_at
)
SELECT
  rtrim(translate(encode(extensions.digest('streak-buddy-seed-key-2-' || s.idx::text, 'sha256'), 'base64'), '+/', '-_'), '='),
  s.uid,
  'anon_' || substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 1, 16),
  upper(substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 1, 4) || '-' ||
        substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 5, 4) || '-' ||
        substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 9, 4) || '-' ||
        substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 13, 4)),
  'Secondary-' || s.tag || '-' || upper(substr(md5('streak-buddy-seed-user-2-' || s.idx::text), 1, 4)),
  false,
  NULL,
  now() - interval '40 days',
  now() - interval '7 days'
FROM _seed s
WHERE s.idx % 4 = 0
ON CONFLICT (public_key_b64) DO NOTHING;

-- 3 habits per user.
INSERT INTO public.habits (
  id, user_id, title, description, icon_key, color_key, frequency_type,
  target_days_per_week, rest_days_per_week, initial_shields, shields_remaining,
  created_at, updated_at, archived_at, deleted_at
)
SELECT
  'seed-' || s.tag || '-h-' || h.n,
  s.uid,
  CASE h.n
    WHEN 1 THEN 'Morning Movement ' || s.tag
    WHEN 2 THEN 'Weekly Deep Work ' || s.tag
    ELSE 'Evening Wind-Down ' || s.tag
  END,
  'Deterministic local demo habit seeded for Slice 2 sync and merge testing.',
  (ARRAY['run','book','meditate'])[h.n],
  (ARRAY['ember','ocean','forest'])[h.n],
  CASE WHEN h.n = 2 THEN 'weekly' ELSE 'daily' END,
  CASE WHEN h.n = 2 THEN (CASE WHEN s.idx % 3 = 0 THEN 5 ELSE 3 END) ELSE 7 END,
  CASE WHEN h.n = 2 THEN (CASE WHEN s.idx % 3 = 0 THEN 2 ELSE 4 END) ELSE 0 END,
  1,
  1,
  now() - interval '100 days',
  CASE WHEN h.n = 3 AND s.idx % 5 = 0 THEN now() - interval '12 days' ELSE now() - interval '2 hours' END,
  CASE WHEN h.n = 3 AND s.idx % 5 = 0 THEN now() - interval '12 days' ELSE NULL END,
  CASE WHEN h.n = 3 AND s.idx > 0 AND s.idx % 7 = 0 THEN now() - interval '5 days' ELSE NULL END
FROM _seed s
CROSS JOIN (VALUES (1), (2), (3)) AS h(n);

-- 100 days of daily check-ins for habit 1 (full 100-day streak for demo + first 10 seed users; ~80% for the rest).
INSERT INTO public.check_ins (
  id, user_id, habit_id, local_date, note, created_at, updated_at, deleted_at
)
SELECT
  'seed-' || s.tag || '-c-1-' || d,
  s.uid,
  'seed-' || s.tag || '-h-1',
  CURRENT_DATE - d,
  CASE WHEN d % 15 = 0 THEN 'Seed check-in day ' || d ELSE NULL END,
  (CURRENT_DATE - d)::timestamptz + interval '8 hours',
  (CURRENT_DATE - d)::timestamptz + interval '10 hours',
  CASE WHEN s.idx > 0 AND s.idx % 9 = 0 AND d % 17 = 5
       THEN (CURRENT_DATE - d)::timestamptz + interval '11 hours'
       ELSE NULL END
FROM _seed s
CROSS JOIN generate_series(0, 99) AS d
WHERE s.idx <= 10
   OR ((s.idx + d) % 10) < 8;

-- 100-day weekly habit check-ins (3 or 5 per week).
INSERT INTO public.check_ins (
  id, user_id, habit_id, local_date, note, created_at, updated_at, deleted_at
)
SELECT
  'seed-' || s.tag || '-c-2-' || d,
  s.uid,
  'seed-' || s.tag || '-h-2',
  CURRENT_DATE - d,
  CASE WHEN d % 20 = 0 THEN 'Weekly deep work block' ELSE NULL END,
  (CURRENT_DATE - d)::timestamptz + interval '14 hours',
  (CURRENT_DATE - d)::timestamptz + interval '15 hours',
  NULL
FROM _seed s
CROSS JOIN generate_series(0, 99) AS d
WHERE ((d + s.idx) % 7) < CASE WHEN s.idx > 0 AND s.idx % 3 = 0 THEN 5 ELSE 3 END;

-- Older check-ins for habit 3 (covers archived and deleted habits).
INSERT INTO public.check_ins (
  id, user_id, habit_id, local_date, note, created_at, updated_at, deleted_at
)
SELECT
  'seed-' || s.tag || '-c-3-' || d,
  s.uid,
  'seed-' || s.tag || '-h-3',
  CURRENT_DATE - d,
  NULL,
  (CURRENT_DATE - d)::timestamptz + interval '21 hours',
  (CURRENT_DATE - d)::timestamptz + interval '22 hours',
  NULL
FROM _seed s
CROSS JOIN generate_series(10, 99) AS d
WHERE ((d + s.idx) % 3) = 0;

-- Closed pause periods.
INSERT INTO public.habit_pause_periods (
  id, user_id, habit_id, start_date, end_date, started_at, ended_at, created_at
)
SELECT
  'seed-' || s.tag || '-p-1',
  s.uid,
  'seed-' || s.tag || '-h-3',
  CURRENT_DATE - 25,
  CURRENT_DATE - 12,
  (CURRENT_DATE - 25)::timestamptz + interval '9 hours',
  (CURRENT_DATE - 12)::timestamptz + interval '9 hours',
  (CURRENT_DATE - 25)::timestamptz + interval '9 hours'
FROM _seed s
WHERE s.idx = 0 OR s.idx % 5 = 0;

-- Shield usages.
INSERT INTO public.shield_usages (
  id, user_id, habit_id, covered_date, reason, created_at
)
SELECT
  'seed-' || s.tag || '-sh-' || k,
  s.uid,
  'seed-' || s.tag || '-h-1',
  CURRENT_DATE - (20 + ((s.idx + k * 5) % 25)),
  CASE WHEN k = 1 AND s.idx % 4 = 0 THEN 'missed_week' ELSE 'missed_day' END,
  now() - interval '3 days'
FROM _seed s
CROSS JOIN generate_series(1, 2) AS k
ON CONFLICT (user_id, habit_id, covered_date) DO NOTHING;

-- Monotonic badge unlocks.
INSERT INTO public.badge_unlocks (user_id, badge_id, habit_id, unlocked_at)
SELECT
  s.uid,
  b.badge_id,
  'seed-' || s.tag || '-h-1',
  now() - make_interval(days => (100 - b.min_days))
FROM _seed s
CROSS JOIN (VALUES
  ('first_checkin', 1),
  ('streak_3', 3),
  ('streak_7', 7),
  ('streak_14', 14),
  ('streak_30', 30),
  ('streak_100', 100),
  ('shield_saver', 5)
) AS b(badge_id, min_days)
WHERE b.badge_id IN ('first_checkin', 'streak_3', 'streak_7')
   OR (b.badge_id = 'streak_14' AND s.idx % 2 = 0)
   OR (b.badge_id = 'streak_30' AND s.idx % 3 = 0)
   OR (b.badge_id = 'streak_100' AND (s.idx = 0 OR s.idx <= 10))
   OR (b.badge_id = 'shield_saver' AND s.idx % 2 = 0);

COMMIT;

-- Summary report.
SELECT
  (SELECT count(*) FROM auth.users u
    WHERE u.email LIKE 'seed-%@streak.local'
       OR EXISTS (SELECT 1 FROM generate_series(1, 100) gs
                  WHERE u.id = md5('streak-buddy-seed-user-' || gs::text)::uuid)) AS seeded_users,
  (SELECT count(*) FROM public.habits WHERE id LIKE 'seed-%') AS seeded_habits_incl_demo,
  (SELECT count(*) FROM public.check_ins WHERE id LIKE 'seed-%') AS seeded_check_ins_incl_demo,
  (SELECT count(*) FROM public.public_profiles) AS public_profiles,
  (SELECT count(*) FROM public.public_habits) AS public_habits;

SELECT id AS demo_user_id, email, visibility_tier, display_handle, anonymous_id, primary_device_key
FROM public.profiles p
JOIN auth.users u ON u.id = p.user_id
WHERE u.email = 'demo@streak.local';
