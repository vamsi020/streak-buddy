-- Deterministic local Habit Groups demo backfill for Spec 005.
-- Run after scripts/seed-local-demo.sql against local Supabase Postgres.
-- Safe to re-run: replaces only rows whose group IDs start with the fixed
-- demo-group UUID prefix below; never touches unrelated group data.

BEGIN;

CREATE EXTENSION IF NOT EXISTS pgcrypto WITH SCHEMA extensions;

-- Demo group IDs are deterministic and outside the E2E/test UUID ranges.
-- Group 1: owner + 7 active members, active invite, populated history.
-- Group 2: owner + 2 active members, weekly group and relink state preview.
-- Group 3: owner + 2 active members, invite revoked, offline/history states.
DO $$
DECLARE
  v_group1 constant uuid := 'd0000000-0000-4000-8000-000000000001';
  v_group2 constant uuid := 'd0000000-0000-4000-8000-000000000002';
  v_group3 constant uuid := 'd0000000-0000-4000-8000-000000000003';
  v_demo_user uuid;
  v_seed_user uuid;
  v_i integer;
BEGIN
  SELECT p.user_id INTO v_demo_user
  FROM public.profiles p
  JOIN auth.users u ON u.id = p.user_id
  WHERE u.email = 'demo@streak.local';
  IF v_demo_user IS NULL THEN
    RAISE EXCEPTION 'habit-groups seed requires demo@streak.local; run scripts/seed-local-demo.sql first';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.habits
    WHERE user_id = v_demo_user AND id = 'seed-demo-h-1'
      AND deleted_at IS NULL AND archived_at IS NULL
      AND habit_kind = 'standard'
  ) THEN
    RAISE EXCEPTION 'habit-groups seed requires active seed-demo-h-1';
  END IF;
  FOR v_i IN 1..7 LOOP
    v_seed_user := md5('streak-buddy-seed-user-' || v_i::text)::uuid;
    IF NOT EXISTS (
      SELECT 1 FROM public.habits
      WHERE user_id = v_seed_user
        AND id = 'seed-seed-' || lpad(v_i::text, 3, '0') || '-h-1'
        AND deleted_at IS NULL AND archived_at IS NULL
        AND habit_kind = 'standard'
    ) THEN
      RAISE EXCEPTION 'habit-groups seed requires active seed user % h-1; run scripts/seed-local-demo.sql first', v_i;
    END IF;
  END LOOP;
  IF EXISTS (
    SELECT 1 FROM public.habit_group_invites i
    WHERE i.code IN ('M0VR0001', 'READ0002', 'WAKR0001')
      AND i.group_id NOT IN (v_group1, v_group2, v_group3)
  ) THEN
    RAISE EXCEPTION 'habit-groups seed invite code collision with non-demo group';
  END IF;
  DELETE FROM public.habit_groups
  WHERE id IN (v_group1, v_group2, v_group3);
END;
$$;

INSERT INTO public.habit_groups (
  id, name, shared_habit_title, frequency, weekly_target, max_members,
  created_at, updated_at, deleted_at
) VALUES
  ('d0000000-0000-4000-8000-000000000001', 'Morning Movers', 'Move every morning', 'daily', 7, 8, now() - interval '20 days', now(), NULL),
  ('d0000000-0000-4000-8000-000000000002', 'Evening Readers', 'Read 3 days a week', 'weekly', 3, 8, now() - interval '21 days', now(), NULL),
  ('d0000000-0000-4000-8000-000000000003', 'Weekend Walkers', 'Take a longer walk', 'daily', 7, 8, now() - interval '14 days', now() - interval '2 days', NULL);

-- Demo owner is a member of all three groups. Seed users 1–7 fill group 1.
INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_at, joined_date,
  left_at, left_date
)
SELECT
  ('d1000000-0000-4000-8000-' || lpad(gs::text, 12, '0'))::uuid,
  'd0000000-0000-4000-8000-000000000001'::uuid,
  CASE WHEN gs = 0 THEN (SELECT user_id FROM public.profiles p JOIN auth.users u ON u.id = p.user_id WHERE u.email = 'demo@streak.local')
       ELSE md5('streak-buddy-seed-user-' || gs::text)::uuid END,
  CASE WHEN gs = 0 THEN 'Swift-Falcon-4A9F'
       ELSE (SELECT display_handle FROM public.profiles WHERE user_id = md5('streak-buddy-seed-user-' || gs::text)::uuid) END,
  CASE WHEN gs = 0 THEN 'owner' ELSE 'member' END,
  now() - interval '20 days' + make_interval(hours => gs),
  CURRENT_DATE - 19,
  NULL,
  NULL
FROM generate_series(0, 7) gs;

INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_at, joined_date,
  left_at, left_date
)
SELECT
  ('d2000000-0000-4000-8000-' || lpad(gs::text, 12, '0'))::uuid,
  'd0000000-0000-4000-8000-000000000002'::uuid,
  CASE WHEN gs = 0 THEN (SELECT user_id FROM public.profiles p JOIN auth.users u ON u.id = p.user_id WHERE u.email = 'demo@streak.local')
       ELSE md5('streak-buddy-seed-user-' || gs::text)::uuid END,
  CASE WHEN gs = 0 THEN 'Swift-Falcon-4A9F'
       ELSE (SELECT display_handle FROM public.profiles WHERE user_id = md5('streak-buddy-seed-user-' || gs::text)::uuid) END,
  CASE WHEN gs = 0 THEN 'owner' ELSE 'member' END,
  now() - interval '21 days' + make_interval(hours => gs),
  CURRENT_DATE - 20,
  NULL,
  NULL
FROM generate_series(0, 2) gs;

INSERT INTO public.habit_group_members (
  id, group_id, user_id, display_handle, role, joined_at, joined_date,
  left_at, left_date
)
SELECT
  ('d3000000-0000-4000-8000-' || lpad(gs::text, 12, '0'))::uuid,
  'd0000000-0000-4000-8000-000000000003'::uuid,
  CASE WHEN gs = 0 THEN (SELECT user_id FROM public.profiles p JOIN auth.users u ON u.id = p.user_id WHERE u.email = 'demo@streak.local')
       ELSE md5('streak-buddy-seed-user-' || (gs + 10)::text)::uuid END,
  CASE WHEN gs = 0 THEN 'Swift-Falcon-4A9F'
       ELSE (SELECT display_handle FROM public.profiles WHERE user_id = md5('streak-buddy-seed-user-' || (gs + 10)::text)::uuid) END,
  CASE WHEN gs = 0 THEN 'owner' ELSE 'member' END,
  now() - interval '14 days' + make_interval(hours => gs),
  CURRENT_DATE - 13,
  NULL,
  NULL
FROM generate_series(0, 2) gs;

-- Own links are visible only to each user. Demo links point to the seeded daily habit.
INSERT INTO public.habit_group_links (group_id, user_id, habit_id, created_at, updated_at)
SELECT
  g.id,
  s.user_id,
  s.habit_id,
  now() - interval '19 days',
  now()
FROM (VALUES
  ('d0000000-0000-4000-8000-000000000001'::uuid),
  ('d0000000-0000-4000-8000-000000000002'::uuid),
  ('d0000000-0000-4000-8000-000000000003'::uuid)
) AS g(id)
CROSS JOIN LATERAL (
  SELECT p.user_id, 'seed-demo-h-1' AS habit_id
  FROM public.profiles p
  JOIN auth.users u ON u.id = p.user_id
  WHERE u.email = 'demo@streak.local'
) s;

-- Each non-owner member links to its deterministic seeded h-1 habit.
INSERT INTO public.habit_group_links (group_id, user_id, habit_id, created_at, updated_at)
SELECT m.group_id, m.user_id,
       h.id,
       m.joined_at, now()
FROM public.habit_group_members m
JOIN public.habits h ON h.user_id = m.user_id
  AND h.habit_kind = 'standard'
  AND h.id LIKE 'seed-%-h-1'
WHERE m.group_id IN (
  'd0000000-0000-4000-8000-000000000001',
  'd0000000-0000-4000-8000-000000000002',
  'd0000000-0000-4000-8000-000000000003'
)
  AND m.role = 'member'
  AND EXISTS (SELECT 1 FROM public.habits h WHERE h.user_id = m.user_id AND h.habit_kind = 'standard');

-- Derive the group cache from actual linked personal check-ins (ADR 015).
-- Keep the last 10 seeded dates; apply deterministic cache presentation gaps for
-- weekly group members only without manufacturing a personal check-in.
INSERT INTO public.habit_group_checkins (
  group_id, user_id, local_date, updated_at, deleted_at
)
SELECT
  l.group_id,
  l.user_id,
  c.local_date,
  c.updated_at,
  c.deleted_at
FROM public.habit_group_links l
JOIN public.check_ins c
  ON c.user_id = l.user_id
 AND c.habit_id = l.habit_id
 AND c.local_date >= (
   SELECT m.joined_date
   FROM public.habit_group_members m
   WHERE m.group_id = l.group_id
     AND m.user_id = l.user_id
     AND m.left_at IS NULL
 )
WHERE l.group_id IN (
  'd0000000-0000-4000-8000-000000000001',
  'd0000000-0000-4000-8000-000000000002'
)
  AND c.local_date >= CURRENT_DATE - 10
  AND (
    l.group_id <> 'd0000000-0000-4000-8000-000000000002'::uuid
    OR extract(day FROM c.local_date)::integer NOT IN (
      extract(day FROM (CURRENT_DATE - 2))::integer,
      extract(day FROM (CURRENT_DATE - 5))::integer
    )
  );

-- Active and revoked owner-visible invites (valid codes use Crockford alphabet).
INSERT INTO public.habit_group_invites (
  code, group_id, created_by, expires_at, revoked_at, created_at
)
SELECT
  code,
  group_id,
  (SELECT user_id FROM public.profiles p JOIN auth.users u ON u.id = p.user_id WHERE u.email = 'demo@streak.local'),
  now() + interval '7 days',
  revoked_at,
  now() - interval '1 day'
FROM (VALUES
  ('M0VR0001', 'd0000000-0000-4000-8000-000000000001'::uuid, NULL::timestamptz),
  ('READ0002', 'd0000000-0000-4000-8000-000000000002'::uuid, NULL::timestamptz),
  ('WAKR0001', 'd0000000-0000-4000-8000-000000000003'::uuid, now())
) AS i(code, group_id, revoked_at);

COMMIT;

SELECT
  g.name,
  count(DISTINCT m.id) FILTER (WHERE m.left_at IS NULL) AS active_members,
  count(DISTINCT c.local_date) AS check_in_dates,
  count(DISTINCT i.code) FILTER (WHERE i.revoked_at IS NULL) AS active_invites
FROM public.habit_groups g
LEFT JOIN public.habit_group_members m ON m.group_id = g.id
LEFT JOIN public.habit_group_checkins c ON c.group_id = g.id
LEFT JOIN public.habit_group_invites i ON i.group_id = g.id
WHERE g.id IN (
  'd0000000-0000-4000-8000-000000000001',
  'd0000000-0000-4000-8000-000000000002',
  'd0000000-0000-4000-8000-000000000003'
)
GROUP BY g.id, g.name
ORDER BY g.name;
