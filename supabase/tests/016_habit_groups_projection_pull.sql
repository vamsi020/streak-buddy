-- Spec 005 (G4) projection, backfill, and groups_pull verification.
\set ON_ERROR_STOP on
BEGIN;

CREATE OR REPLACE FUNCTION pg_temp.assert_true(p_label text,p_condition boolean) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF p_condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL [%]',p_label; END IF; END; $$;
CREATE OR REPLACE FUNCTION pg_temp.as_user(p_user_id uuid) RETURNS void LANGUAGE plpgsql AS $$ BEGIN PERFORM set_config('request.jwt.claim.role','authenticated',true); PERFORM set_config('request.jwt.claim.sub',COALESCE(p_user_id::text,''),true); END; $$;

INSERT INTO auth.users(id,aud,role,email,is_anonymous,created_at,updated_at) VALUES
('11000000-0000-4000-8000-000000000001','authenticated','authenticated','g4a@example.invalid',false,now(),now()),
('11000000-0000-4000-8000-000000000002','authenticated','authenticated','g4b@example.invalid',false,now(),now()),
('11000000-0000-4000-8000-000000000003','authenticated','authenticated','g4c@example.invalid',false,now(),now());
UPDATE public.profiles SET display_handle='G4-Owner-A',primary_device_key=repeat('A',43) WHERE user_id='11000000-0000-4000-8000-000000000001';
UPDATE public.profiles SET display_handle='G4-Member-B',primary_device_key=repeat('B',43) WHERE user_id='11000000-0000-4000-8000-000000000002';
INSERT INTO public.device_identities(public_key_b64,user_id,anonymous_id,public_key_fingerprint,display_handle,is_primary,revoked_at,created_at,updated_at) VALUES
(repeat('A',43),'11000000-0000-4000-8000-000000000001','g4a','AAAA','G4-Owner-A',true,NULL,now(),now()),
(repeat('B',43),'11000000-0000-4000-8000-000000000002','g4b','BBBB','G4-Member-B',true,NULL,now(),now()),
(repeat('C',43),'11000000-0000-4000-8000-000000000003','g4c','CCCC','G4-Left-C',true,NULL,now(),now());
INSERT INTO public.habits(id,user_id,title,icon_key,color_key,frequency_type,target_days_per_week,rest_days_per_week,created_at,updated_at) VALUES
('g4-a1','11000000-0000-4000-8000-000000000001','Run','run','ember','daily',7,0,now(),now()),
('g4-a2','11000000-0000-4000-8000-000000000001','Read','book','ocean','daily',7,0,now(),now()),
('g4-b1','11000000-0000-4000-8000-000000000002','Walk','walk','slate','daily',7,0,now(),now());
INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target,created_at,updated_at) VALUES
('12000000-0000-4000-8000-000000000001','Projection Crew','Run','daily',7,'2026-12-20T10:00:00Z','2026-12-20T10:00:00Z'),
('12000000-0000-4000-8000-000000000002','Deleted Crew','Run','daily',7,now(),now());
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date,left_at,left_date) VALUES
('22000000-0000-4000-8000-000000000001','12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000001','G4-Owner-A','owner','2026-12-20T10:00:00Z','2026-12-20',NULL,NULL),
('22000000-0000-4000-8000-000000000002','12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000002','G4-Member-B','member','2026-12-21T10:00:00Z','2026-12-21',NULL,NULL),
('22000000-0000-4000-8000-000000000003','12000000-0000-4000-8000-000000000002','11000000-0000-4000-8000-000000000001','G4-Owner-A','owner',now(),'2026-12-20',NULL,NULL);
UPDATE public.habit_groups SET deleted_at=now() WHERE id='12000000-0000-4000-8000-000000000002';
INSERT INTO public.habit_group_links(group_id,user_id,habit_id,created_at,updated_at) VALUES
('12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000001','g4-a1',now(),now()),
('12000000-0000-4000-8000-000000000002','11000000-0000-4000-8000-000000000001','g4-a1',now(),now());

-- Upsert, non-linked identity exclusion, undo, reactivation, and joined-date bound.
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at,deleted_at) VALUES
('g4-ci-1','11000000-0000-4000-8000-000000000001','g4-a1','2026-12-24','2026-12-24T08:00:00Z','2026-12-24T08:00:00Z',NULL),
('g4-ci-before','11000000-0000-4000-8000-000000000001','g4-a1','2026-12-19','2026-12-19T08:00:00Z','2026-12-19T08:00:00Z',NULL),
('g4-ci-other','11000000-0000-4000-8000-000000000001','g4-a2','2026-12-24','2026-12-24T08:00:00Z','2026-12-24T08:00:00Z',NULL);
SELECT pg_temp.assert_true('only linked habit and post-join date projected', (SELECT count(*)=1 FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001'));
UPDATE public.check_ins SET deleted_at='2026-12-24T09:00:00Z',updated_at='2026-12-24T09:00:00Z' WHERE id='g4-ci-1';
SELECT pg_temp.assert_true('undo tombstones projection',(SELECT deleted_at='2026-12-24T09:00:00Z' FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));
UPDATE public.check_ins SET deleted_at=NULL,updated_at='2026-12-24T10:00:00Z' WHERE id='g4-ci-1';
SELECT pg_temp.assert_true('redo reactivates projection',(SELECT deleted_at IS NULL FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));
-- Identity change with trigger enabled tombstones old tuple and writes the new tuple.
UPDATE public.habit_group_links SET habit_id='g4-a2' WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001';
UPDATE public.check_ins SET habit_id='g4-a2', local_date='2026-12-27', updated_at='2026-12-27T11:00:00Z' WHERE id='g4-ci-1';
SELECT pg_temp.assert_true('enabled identity change tombstones old projection',(SELECT deleted_at IS NOT NULL FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));
SELECT pg_temp.assert_true('enabled identity change creates active new projection',(SELECT deleted_at IS NULL FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-27'));
UPDATE public.habit_group_links SET habit_id='g4-a1' WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001';
UPDATE public.check_ins SET habit_id='g4-a1', local_date='2026-12-24', updated_at='2026-12-27T12:00:00Z' WHERE id='g4-ci-1';

-- Projection conflict semantics never regress a newer active or tombstone row;
-- equal timestamps are tombstone-wins exactly as _habit_group_project_check_in.
UPDATE public.habit_group_checkins SET updated_at='2026-12-30T10:00:00Z',deleted_at='2026-12-30T10:00:00Z' WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24';
UPDATE public.check_ins SET deleted_at=NULL,updated_at='2026-12-29T10:00:00Z' WHERE id='g4-ci-1';
SELECT pg_temp.assert_true('late active cannot regress newer tombstone',(SELECT updated_at='2026-12-30T10:00:00Z' AND deleted_at='2026-12-30T10:00:00Z' FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));
UPDATE public.habit_group_checkins SET updated_at='2026-12-31T10:00:00Z',deleted_at=NULL WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24';
UPDATE public.check_ins SET deleted_at='2026-12-30T10:00:00Z',updated_at='2026-12-30T10:00:00Z' WHERE id='g4-ci-1';
SELECT pg_temp.assert_true('late tombstone cannot regress newer active',(SELECT updated_at='2026-12-31T10:00:00Z' AND deleted_at IS NULL FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));
UPDATE public.habit_group_checkins SET updated_at='2027-01-01T10:00:00Z',deleted_at=NULL WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24';
SELECT public._habit_group_project_check_in('11000000-0000-4000-8000-000000000001','g4-a1','2026-12-24','2027-01-01T10:00:00Z','2027-01-01T10:00:00Z');
SELECT pg_temp.assert_true('equal timestamp tombstone wins',(SELECT deleted_at='2027-01-01T10:00:00Z' FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date='2026-12-24'));

-- Inactive membership and deleted group do not project.
UPDATE public.habit_group_members SET left_at=now(),left_date='2026-12-25' WHERE id='22000000-0000-4000-8000-000000000002';
INSERT INTO public.habit_group_links(group_id,user_id,habit_id) VALUES('12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000002','g4-b1');
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at) VALUES('g4-b-left','11000000-0000-4000-8000-000000000002','g4-b1','2026-12-25',now(),now());
SELECT pg_temp.assert_true('left member excluded',(SELECT count(*)=0 FROM public.habit_group_checkins WHERE user_id='11000000-0000-4000-8000-000000000002'));
SELECT pg_temp.assert_true('deleted group excluded',(SELECT count(*)=0 FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000002'));

-- Failure isolation covers both INSERT and UPDATE; NEW remains unchanged.
CREATE OR REPLACE FUNCTION pg_temp.g4_force_projection_failure() RETURNS trigger LANGUAGE plpgsql AS $$ BEGIN RAISE EXCEPTION 'forced G4 projection failure'; END; $$;
CREATE TRIGGER g4_force_projection_failure BEFORE INSERT OR UPDATE ON public.habit_group_checkins FOR EACH ROW WHEN (
  NEW.group_id = '12000000-0000-4000-8000-000000000001'::uuid
  AND NEW.user_id = '11000000-0000-4000-8000-000000000001'::uuid
  AND NEW.local_date IN (DATE '2026-12-26', DATE '2026-12-28')
) EXECUTE FUNCTION pg_temp.g4_force_projection_failure();
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at) VALUES('g4-ci-fail','11000000-0000-4000-8000-000000000001','g4-a1','2026-12-26',now(),now());
SELECT pg_temp.assert_true('INSERT projection failure preserves personal NEW',EXISTS(SELECT 1 FROM public.check_ins WHERE id='g4-ci-fail' AND deleted_at IS NULL));
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at) VALUES('g4-ci-update','11000000-0000-4000-8000-000000000001','g4-a1','2026-12-25',now(),'2026-12-25T08:00:00Z');
UPDATE public.check_ins SET local_date='2026-12-28',updated_at='2026-12-28T08:00:00Z' WHERE id='g4-ci-update';
SELECT pg_temp.assert_true('UPDATE projection failure preserves personal NEW',EXISTS(SELECT 1 FROM public.check_ins WHERE id='g4-ci-update' AND local_date='2026-12-28' AND updated_at='2026-12-28T08:00:00Z'));
DROP TRIGGER g4_force_projection_failure ON public.habit_group_checkins;

-- set-link backfill uses UTC today. Create/join local-date backfill is covered by setup and G3 RPC paths below.
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at) VALUES('g4-today-a2','11000000-0000-4000-8000-000000000001','g4-a2',(now() AT TIME ZONE 'utc')::date,now(),now());
SET LOCAL ROLE authenticated; SELECT pg_temp.as_user('11000000-0000-4000-8000-000000000001');
SELECT public.set_habit_group_link(repeat('A',43),'12000000-0000-4000-8000-000000000001','g4-a2');
RESET ROLE;
SELECT pg_temp.assert_true('set link backfills UTC today',EXISTS(SELECT 1 FROM public.habit_group_checkins WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000001' AND local_date=(now() AT TIME ZONE 'utc')::date AND deleted_at IS NULL));

-- Restore Bob active and add pull-only privacy fixtures (tombstone + revoked invite + left history).
UPDATE public.habit_group_members SET left_at=NULL,left_date=NULL WHERE id='22000000-0000-4000-8000-000000000002';
UPDATE public.habit_group_links SET habit_id='g4-b1' WHERE group_id='12000000-0000-4000-8000-000000000001' AND user_id='11000000-0000-4000-8000-000000000002';
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date,left_at,left_date) VALUES
('22000000-0000-4000-8000-000000000009','12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000003','G4-Left-C','member','2026-12-19T10:00:00Z','2026-12-19','2026-12-20T10:00:00Z','2026-12-20');
INSERT INTO public.habit_group_checkins(group_id,user_id,local_date,updated_at,deleted_at) VALUES
('12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000002','2026-12-23',now(),now());
INSERT INTO public.habit_group_invites(code,group_id,created_by,expires_at,revoked_at,created_at) VALUES
('ABCD2345','12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000001','2027-01-01T00:00:00Z',NULL,'2026-12-20T10:00:00Z'),
('JKMN6789','12000000-0000-4000-8000-000000000001','11000000-0000-4000-8000-000000000001','2027-01-01T00:00:00Z',now(),'2026-12-21T10:00:00Z');

SET LOCAL ROLE authenticated; SELECT pg_temp.as_user('11000000-0000-4000-8000-000000000001');
SELECT public.groups_pull(repeat('A',43)) AS owner_pull \gset
SELECT pg_temp.assert_true('pull owner exact top-level and snapshot shape',:'owner_pull'::jsonb ?& ARRAY['groups'] AND jsonb_array_length(:'owner_pull'::jsonb->'groups')=1 AND (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0) k)=ARRAY['check_ins','group','invites','links','members']);
SELECT pg_temp.assert_true('pull group/member/checkin/link/invite field parity',(SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0->'group') k)=ARRAY['created_at','deleted_at','frequency','id','max_members','name','shared_habit_title','updated_at','weekly_target'] AND (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0->'members'->0) k)=ARRAY['display_handle','group_id','id','joined_at','joined_date','left_at','left_date','role','user_id'] AND (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0->'check_ins'->0) k)=ARRAY['deleted_at','group_id','local_date','updated_at','user_id'] AND (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0->'links'->0) k)=ARRAY['created_at','group_id','habit_id','updated_at','user_id'] AND (SELECT array_agg(k ORDER BY k) FROM jsonb_object_keys(:'owner_pull'::jsonb->'groups'->0->'invites'->0) k)=ARRAY['code','created_at','created_by','expires_at','group_id','revoked_at']);
SELECT pg_temp.assert_true('pull group deleted_at null',:'owner_pull'::jsonb->'groups'->0->'group'->'deleted_at'='null'::jsonb);
SELECT pg_temp.assert_true('pull active member left_at null',:'owner_pull'::jsonb->'groups'->0->'members'->1->'left_at'='null'::jsonb);
SELECT pg_temp.assert_true('pull left member UTC format',:'owner_pull'::jsonb->'groups'->0->'members'->0->>'left_at' ~ 'T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3,6}Z$');
SELECT pg_temp.assert_true('pull check-in UTC format',(SELECT bool_and(x->>'updated_at' ~ 'T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3,6}Z$' AND ((x->'deleted_at')='null'::jsonb OR x->>'deleted_at' ~ 'T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3,6}Z$')) FROM jsonb_array_elements(:'owner_pull'::jsonb->'groups'->0->'check_ins') x));
SELECT pg_temp.assert_true('pull invite UTC format',:'owner_pull'::jsonb->'groups'->0->'invites'->0->>'expires_at' ~ 'T[0-9]{2}:[0-9]{2}:[0-9]{2}\.[0-9]{3,6}Z$');
SELECT pg_temp.assert_true('pull deterministic member/check-in/invite ordering',:'owner_pull'::jsonb->'groups'->0->'members'->0->>'id'='22000000-0000-4000-8000-000000000009' AND :'owner_pull'::jsonb->'groups'->0->'members'->1->>'id'='22000000-0000-4000-8000-000000000001' AND :'owner_pull'::jsonb->'groups'->0->'members'->2->>'id'='22000000-0000-4000-8000-000000000002' AND (SELECT array_agg(x->>'code')=ARRAY['ABCD2345','JKMN6789'] FROM jsonb_array_elements(:'owner_pull'::jsonb->'groups'->0->'invites') x));
SELECT pg_temp.assert_true('pull contains no personal habit title or notes',NOT (:'owner_pull'::text LIKE '%HabitTitleLeak%') AND NOT (:'owner_pull'::text LIKE '%personal_note%') AND NOT ((:'owner_pull'::jsonb->'groups'->0)::text LIKE '%"title"%'));
SELECT pg_temp.assert_true('owner pull includes all invite/member/check-in history',jsonb_array_length(:'owner_pull'::jsonb->'groups'->0->'invites')=2 AND jsonb_array_length(:'owner_pull'::jsonb->'groups'->0->'members')=3 AND jsonb_array_length(:'owner_pull'::jsonb->'groups'->0->'check_ins')>=3);
SELECT pg_temp.assert_true('owner links only own habit id',jsonb_array_length(:'owner_pull'::jsonb->'groups'->0->'links')=1 AND :'owner_pull'::jsonb->'groups'->0->'links'->0->>'habit_id'='g4-a2');
SELECT pg_temp.as_user('11000000-0000-4000-8000-000000000002');
SELECT public.groups_pull(repeat('B',43)) AS member_pull \gset
SELECT pg_temp.assert_true('non-owner gets no invites and own link only',jsonb_array_length(:'member_pull'::jsonb->'groups'->0->'invites')=0 AND jsonb_array_length(:'member_pull'::jsonb->'groups'->0->'links')=1 AND :'member_pull'::jsonb->'groups'->0->'links'->0->>'user_id'='11000000-0000-4000-8000-000000000002');
SELECT pg_temp.as_user('11000000-0000-4000-8000-000000000003');
SELECT pg_temp.assert_true('left non-member sees no groups',public.groups_pull(repeat('C',43))='{"groups":[]}'::jsonb IS TRUE);
RESET ROLE;
ROLLBACK;
\echo 'PASS: 016_habit_groups_projection_pull.sql'
