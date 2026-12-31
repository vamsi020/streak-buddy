-- Spec 005 (G4) group account-lifecycle verification.
\set ON_ERROR_STOP on
BEGIN;
CREATE OR REPLACE FUNCTION pg_temp.assert_true(p_label text,p_condition boolean) RETURNS void LANGUAGE plpgsql AS $$ BEGIN IF p_condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'FAIL [%]',p_label; END IF; END; $$;

\set src '31000000-0000-4000-8000-000000000001'
\set tgt '31000000-0000-4000-8000-000000000002'
\set other '31000000-0000-4000-8000-000000000003'
INSERT INTO auth.users(id,aud,role,email,is_anonymous,created_at,updated_at) VALUES
(:'src','authenticated','authenticated','g4src@example.invalid',true,now(),now()),
(:'tgt','authenticated','authenticated','g4tgt@example.invalid',false,now(),now()),
(:'other','authenticated','authenticated','g4other@example.invalid',false,now(),now());
UPDATE public.profiles SET primary_device_key=repeat('S',43),display_handle='G4-Source',anonymous_id='g4src',public_key_fingerprint='SSSS' WHERE user_id=:'src';
UPDATE public.profiles SET primary_device_key=repeat('T',43),display_handle='G4-Target',anonymous_id='g4tgt',public_key_fingerprint='TTTT' WHERE user_id=:'tgt';
INSERT INTO public.device_identities(public_key_b64,user_id,anonymous_id,public_key_fingerprint,display_handle,is_primary,revoked_at,created_at,updated_at) VALUES
(repeat('S',43),:'src','g4src','SSSS','G4-Source',true,NULL,now(),now()),
(repeat('T',43),:'tgt','g4tgt','TTTT','G4-Target',true,NULL,now(),now());
INSERT INTO public.habits(id,user_id,title,icon_key,color_key,frequency_type,target_days_per_week,rest_days_per_week,created_at,updated_at) VALUES
('g4-src-habit',:'src','Source Habit','walk','slate','daily',7,0,'2026-12-20T10:00:00Z','2026-12-20T10:00:00Z'),
('g4-tgt-habit',:'tgt','Target Habit','walk','slate','daily',7,0,'2026-12-20T10:00:00Z','2026-12-20T10:00:00Z');
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,note,created_at,updated_at) VALUES
('g4-src-ci',:'src','g4-src-habit','2026-12-22','private source note','2026-12-22T08:00:00Z','2026-12-22T08:00:00Z'),
('g4-tgt-ci',:'tgt','g4-tgt-habit','2026-12-22','private target note','2026-12-22T09:00:00Z','2026-12-22T09:00:00Z');
INSERT INTO public.pulse_activity_days(user_id,activity_date) VALUES
(:'src','2026-12-20'),(:'src','2026-12-21'),(:'tgt','2026-12-21');

INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target) VALUES
('41000000-0000-4000-8000-000000000001','Both Active','Run','daily',7),
('41000000-0000-4000-8000-000000000002','Source Only','Read','daily',7),
('41000000-0000-4000-8000-000000000003','Delete Member','Walk','daily',7),
('41000000-0000-4000-8000-000000000004','Delete Owner','Lift','daily',7),
('41000000-0000-4000-8000-000000000005','Delete Solo','Yoga','daily',7),
('41000000-0000-4000-8000-000000000006','Delete Member Fresh','Swim','daily',7),
('41000000-0000-4000-8000-000000000007','Delete Owner Fresh','Bike','daily',7);
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date,left_at,left_date) VALUES
('51000000-0000-4000-8000-000000000001','41000000-0000-4000-8000-000000000001',:'src','G4-Source','owner','2026-12-20T10:00:00Z','2026-12-20',NULL,NULL),
('51000000-0000-4000-8000-000000000002','41000000-0000-4000-8000-000000000001',:'tgt','G4-Target','member','2026-12-21T10:00:00Z','2026-12-21',NULL,NULL),
('51000000-0000-4000-8000-000000000003','41000000-0000-4000-8000-000000000002',:'src','G4-Source','owner','2026-12-22T10:00:00Z','2026-12-22',NULL,NULL),
-- left source history is moved without colliding with target active state
('51000000-0000-4000-8000-000000000004','41000000-0000-4000-8000-000000000001',:'src','G4-Source','member','2026-12-18T10:00:00Z','2026-12-18','2026-12-19T10:00:00Z','2026-12-19'),
-- deletion scenarios use the separate OTHER account
('51000000-0000-4000-8000-000000000010','41000000-0000-4000-8000-000000000003',:'src','G4-Source','member','2026-12-20T10:00:00Z','2026-12-20',NULL,NULL),
('51000000-0000-4000-8000-000000000011','41000000-0000-4000-8000-000000000003',:'other','G4-Other','owner','2026-12-19T10:00:00Z','2026-12-19',NULL,NULL),
('51000000-0000-4000-8000-000000000012','41000000-0000-4000-8000-000000000004',:'src','G4-Source','owner','2026-12-19T10:00:00Z','2026-12-19',NULL,NULL),
('51000000-0000-4000-8000-000000000013','41000000-0000-4000-8000-000000000004',:'other','G4-Other','member','2026-12-20T10:00:00Z','2026-12-20',NULL,NULL),
('51000000-0000-4000-8000-000000000014','41000000-0000-4000-8000-000000000005',:'src','G4-Source','owner',now(),'2026-12-20',NULL,NULL);
INSERT INTO public.habit_group_links(group_id,user_id,habit_id,created_at,updated_at) VALUES
('41000000-0000-4000-8000-000000000001',:'src','g4-src-habit','2026-12-20T10:00:00Z','2026-12-24T10:00:00Z'),
('41000000-0000-4000-8000-000000000001',:'tgt','invalid-other-account','2026-12-21T10:00:00Z','2026-12-25T10:00:00Z'),
('41000000-0000-4000-8000-000000000002',:'src','invalid-source-only',now(),now()),
('41000000-0000-4000-8000-000000000003',:'src','delete-link',now(),now());
INSERT INTO public.habit_group_checkins(group_id,user_id,local_date,updated_at,deleted_at) VALUES
('41000000-0000-4000-8000-000000000001',:'src','2026-12-22','2026-12-22T13:00:00Z',NULL),
('41000000-0000-4000-8000-000000000001',:'src','2026-12-24','2026-12-24T10:00:00Z',NULL),
('41000000-0000-4000-8000-000000000001',:'tgt','2026-12-24','2026-12-24T09:00:00Z','2026-12-24T09:00:00Z'),
('41000000-0000-4000-8000-000000000001',:'tgt','2026-12-22','2026-12-22T12:00:00Z','2026-12-22T12:00:00Z'),
('41000000-0000-4000-8000-000000000001',:'src','2026-12-25','2026-12-25T10:00:00Z','2026-12-25T10:00:00Z'),
('41000000-0000-4000-8000-000000000001',:'tgt','2026-12-25','2026-12-25T09:00:00Z',NULL),
('41000000-0000-4000-8000-000000000002',:'src','2026-12-23',now(),NULL),
('41000000-0000-4000-8000-000000000003',:'src','2026-12-23',now(),NULL);
INSERT INTO public.habit_group_invites(code,group_id,created_by,expires_at) VALUES
('ABCD2345','41000000-0000-4000-8000-000000000003',:'src',now()+interval '7 days');
INSERT INTO public.habit_group_join_attempts(user_id,window_start,attempt_count) VALUES(:'src',now(),2);

SELECT public.claim_account_merge('g4-claim',:'src',:'tgt',repeat('S',43)) AS claim \gset
SELECT pg_temp.assert_true('claim exact merged_counts are Slice 2 rows only',(:'claim'::jsonb->'merged_counts')='{"habits":1,"habit_pause_periods":0,"check_ins":1,"shield_usages":0,"badge_unlocks":0}'::jsonb);
SELECT pg_temp.assert_true('pulse activity date union survives alongside groups',(SELECT count(*)=2 FROM public.pulse_activity_days WHERE user_id=:'tgt') AND NOT EXISTS(SELECT 1 FROM public.pulse_activity_days WHERE user_id=:'src'));
SELECT pg_temp.assert_true('both-active collapses to one target owner with earliest join',
 (SELECT count(*)=1 AND bool_and(user_id=:'tgt' AND role='owner' AND joined_at='2026-12-20T10:00:00Z' AND joined_date='2026-12-20') FROM public.habit_group_members WHERE group_id='41000000-0000-4000-8000-000000000001' AND left_at IS NULL));
SELECT pg_temp.assert_true('left membership and source-only active move',
 (SELECT count(*)=2 AND bool_and(user_id=:'tgt') FROM public.habit_group_members WHERE user_id=:'tgt' AND (id='51000000-0000-4000-8000-000000000004' OR group_id='41000000-0000-4000-8000-000000000002')));
SELECT pg_temp.assert_true('link union skips invalid newer row and keeps valid source habit',
 (SELECT habit_id='g4-src-habit' FROM public.habit_group_links WHERE group_id='41000000-0000-4000-8000-000000000001' AND user_id=:'tgt'));
SELECT pg_temp.assert_true('link union removes row when neither candidate is linkable',
 NOT EXISTS(SELECT 1 FROM public.habit_group_links WHERE group_id='41000000-0000-4000-8000-000000000002' AND user_id=:'tgt'));
SELECT pg_temp.assert_true('check-in union active wins and claim bypass preserves target tombstone collision',
 (SELECT count(*)=3 AND count(*) FILTER (WHERE local_date='2026-12-22' AND deleted_at IS NULL)=1 AND count(*) FILTER (WHERE local_date='2026-12-24' AND deleted_at IS NULL)=1 AND count(*) FILTER (WHERE local_date='2026-12-25' AND deleted_at IS NULL)=1 FROM public.habit_group_checkins WHERE group_id='41000000-0000-4000-8000-000000000001' AND user_id=:'tgt'));
SELECT pg_temp.assert_true('all source group rows and invites removed after claim',NOT EXISTS(SELECT 1 FROM public.habit_group_members WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_links WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_checkins WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_invites WHERE created_by=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_join_attempts WHERE user_id=:'src'));
SELECT pg_temp.assert_true('source invite is reassigned to target',(SELECT created_by=:'tgt' FROM public.habit_group_invites WHERE code='ABCD2345'));
SELECT public.claim_account_merge('g4-claim',:'src',:'tgt',repeat('S',43)) AS replay \gset
SELECT pg_temp.assert_true('claim replay idempotent',:'replay'::jsonb->>'status'='already_claimed' AND (:'replay'::jsonb->'merged_counts')=(:'claim'::jsonb->'merged_counts'));

-- Deletion helper operates on target-owned transferred rows, while a fresh caller
-- exercises non-owner, owner-transfer, sole-owner, privacy rows, and counters.
SET LOCAL ROLE anon;
SELECT pg_temp.assert_true('anon cannot execute helper',NOT has_function_privilege('anon','public.delete_user_group_rows(uuid)','EXECUTE'));
RESET ROLE;
SET LOCAL ROLE authenticated;
SELECT pg_temp.assert_true('authenticated cannot execute helper',NOT has_function_privilege('authenticated','public.delete_user_group_rows(uuid)','EXECUTE'));
RESET ROLE;
SET LOCAL ROLE service_role;
SELECT public.delete_user_group_rows(:'src'); -- replay-like no-op after merge
SELECT public.delete_user_group_rows(:'tgt');
RESET ROLE;
SELECT pg_temp.assert_true('claim target has no own group rows',NOT EXISTS(SELECT 1 FROM public.habit_group_members WHERE user_id=:'tgt') AND NOT EXISTS(SELECT 1 FROM public.habit_group_links WHERE user_id=:'tgt') AND NOT EXISTS(SELECT 1 FROM public.habit_group_checkins WHERE user_id=:'tgt'));

-- Re-seed source for distinct deletion ownership semantics (profile still exists).
INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target)
VALUES('41000000-0000-4000-8000-000000000005','Delete Solo Fresh','Yoga','daily',7);
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date) VALUES
('51000000-0000-4000-8000-000000000020','41000000-0000-4000-8000-000000000006',:'src','G4-Source','member','2026-12-21T10:00:00Z','2026-12-21'),
('51000000-0000-4000-8000-000000000023','41000000-0000-4000-8000-000000000006',:'other','G4-Other','owner','2026-12-20T10:00:00Z','2026-12-20'),
('51000000-0000-4000-8000-000000000021','41000000-0000-4000-8000-000000000007',:'src','G4-Source','owner','2026-12-19T10:00:00Z','2026-12-19'),
('51000000-0000-4000-8000-000000000024','41000000-0000-4000-8000-000000000007',:'other','G4-Other','member','2026-12-20T10:00:00Z','2026-12-20'),
('51000000-0000-4000-8000-000000000022','41000000-0000-4000-8000-000000000005',:'src','G4-Source','owner','2026-12-20T10:00:00Z','2026-12-20');
INSERT INTO public.habit_group_links(group_id,user_id,habit_id) VALUES('41000000-0000-4000-8000-000000000006',:'src','delete-link');
INSERT INTO public.habit_group_checkins(group_id,user_id,local_date) VALUES('41000000-0000-4000-8000-000000000006',:'src','2026-12-23');
INSERT INTO public.habit_group_join_attempts(user_id,window_start,attempt_count) VALUES(:'src',now(),1) ON CONFLICT(user_id,window_start) DO UPDATE SET attempt_count=1;
SET LOCAL ROLE service_role; SELECT public.delete_user_group_rows(:'src'); RESET ROLE;
SELECT pg_temp.assert_true('non-owner deletion keeps group and owner',EXISTS(SELECT 1 FROM public.habit_groups WHERE id='41000000-0000-4000-8000-000000000006') AND EXISTS(SELECT 1 FROM public.habit_group_members WHERE group_id='41000000-0000-4000-8000-000000000006' AND user_id=:'other' AND role='owner' AND left_at IS NULL));
SELECT pg_temp.assert_true('owner transfer selects oldest active',EXISTS(SELECT 1 FROM public.habit_group_members WHERE group_id='41000000-0000-4000-8000-000000000007' AND user_id=:'other' AND role='owner' AND left_at IS NULL));
SELECT pg_temp.assert_true('sole-owner deletion deletes empty group',NOT EXISTS(SELECT 1 FROM public.habit_groups WHERE id='41000000-0000-4000-8000-000000000005'));
SELECT pg_temp.assert_true('all caller rows and attempts removed',NOT EXISTS(SELECT 1 FROM public.habit_group_members WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_links WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_checkins WHERE user_id=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_invites WHERE created_by=:'src') AND NOT EXISTS(SELECT 1 FROM public.habit_group_join_attempts WHERE user_id=:'src'));
SELECT pg_temp.assert_true('direct table writes remain denied',NOT has_table_privilege('authenticated','public.habit_group_members','DELETE') AND NOT has_table_privilege('authenticated','public.habit_groups','DELETE'));

-- Owner-transfer tie-breaking is stable by (joined_at,id), even for two
-- otherwise eligible successors.
INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target) VALUES('41000000-0000-4000-8000-000000000008','Tie Transfer','Tie','daily',7);
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date) VALUES
('51000000-0000-4000-8000-000000000030','41000000-0000-4000-8000-000000000008',:'src','G4-Source','owner','2026-12-18T10:00:00Z','2026-12-18'),
('51000000-0000-4000-8000-000000000031','41000000-0000-4000-8000-000000000008',:'other','G4-Other-A','member','2026-12-20T10:00:00Z','2026-12-20'),
('51000000-0000-4000-8000-000000000032','41000000-0000-4000-8000-000000000008',:'tgt','G4-Target','member','2026-12-20T10:00:00Z','2026-12-20');
SET LOCAL ROLE service_role; SELECT public.delete_user_group_rows(:'src'); RESET ROLE;
SELECT pg_temp.assert_true('deletion owner transfer breaks joined_at tie by id',(SELECT user_id=:'other' AND role='owner' FROM public.habit_group_members WHERE group_id='41000000-0000-4000-8000-000000000008' AND id='51000000-0000-4000-8000-000000000031'));
SET LOCAL ROLE service_role; SELECT public.delete_user_group_rows(:'src'); RESET ROLE;
SELECT pg_temp.assert_true('delete_user_group_rows replay succeeds',EXISTS(SELECT 1 FROM public.habit_group_members WHERE group_id='41000000-0000-4000-8000-000000000008' AND user_id=:'other' AND role='owner'));

-- Force the final source-profile update to fail after Slice 2 and group rows
-- have been moved. The RPC must roll every stage back atomically.
INSERT INTO auth.users(id,aud,role,email,is_anonymous,created_at,updated_at) VALUES
('61000000-0000-4000-8000-000000000001','authenticated','authenticated','g4rollback-src@example.invalid',true,now(),now()),
('61000000-0000-4000-8000-000000000002','authenticated','authenticated','g4rollback-tgt@example.invalid',false,now(),now());
UPDATE public.profiles SET primary_device_key=repeat('R',43),display_handle='Rollback Source' WHERE user_id='61000000-0000-4000-8000-000000000001';
UPDATE public.profiles SET primary_device_key=repeat('Q',43),display_handle='Rollback Target' WHERE user_id='61000000-0000-4000-8000-000000000002';
INSERT INTO public.device_identities(public_key_b64,user_id,anonymous_id,public_key_fingerprint,display_handle,is_primary,created_at,updated_at) VALUES
(repeat('R',43),'61000000-0000-4000-8000-000000000001','rollback-src','RRRR','Rollback Source',true,now(),now()),
(repeat('Q',43),'61000000-0000-4000-8000-000000000002','rollback-tgt','QQQQ','Rollback Target',true,now(),now());
INSERT INTO public.habits(id,user_id,title,icon_key,color_key,frequency_type,target_days_per_week,rest_days_per_week,created_at,updated_at) VALUES('g4-rollback-habit','61000000-0000-4000-8000-000000000001','Rollback Habit','walk','slate','daily',7,0,now(),now());
INSERT INTO public.check_ins(id,user_id,habit_id,local_date,created_at,updated_at) VALUES('g4-rollback-ci','61000000-0000-4000-8000-000000000001','g4-rollback-habit','2026-12-23',now(),now());
INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target) VALUES('61000000-0000-4000-8000-000000000003','Rollback Crew','Rollback','daily',7);
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date) VALUES('61000000-0000-4000-8000-000000000004','61000000-0000-4000-8000-000000000003','61000000-0000-4000-8000-000000000001','Rollback Source','owner',now(),'2026-12-20');
INSERT INTO public.habit_group_links(group_id,user_id,habit_id) VALUES('61000000-0000-4000-8000-000000000003','61000000-0000-4000-8000-000000000001','g4-rollback-habit');
ALTER TABLE public.profiles ADD CONSTRAINT g4_force_claim_rollback CHECK (NOT(user_id='61000000-0000-4000-8000-000000000001' AND merged_into_user_id='61000000-0000-4000-8000-000000000002'));
DO $rollback$
BEGIN
  BEGIN
    PERFORM public.claim_account_merge('g4-rollback','61000000-0000-4000-8000-000000000001','61000000-0000-4000-8000-000000000002',repeat('R',43));
    RAISE EXCEPTION 'claim unexpectedly succeeded';
  EXCEPTION WHEN check_violation THEN
    NULL;
  END;
END
$rollback$;
ALTER TABLE public.profiles DROP CONSTRAINT g4_force_claim_rollback;
SELECT pg_temp.assert_true('late group constraint failure rolls back Slice 2 and groups',EXISTS(SELECT 1 FROM public.habits WHERE id='g4-rollback-habit' AND user_id='61000000-0000-4000-8000-000000000001') AND EXISTS(SELECT 1 FROM public.check_ins WHERE id='g4-rollback-ci' AND user_id='61000000-0000-4000-8000-000000000001') AND EXISTS(SELECT 1 FROM public.habit_group_members WHERE group_id='61000000-0000-4000-8000-000000000003' AND user_id='61000000-0000-4000-8000-000000000001') AND EXISTS(SELECT 1 FROM public.habit_group_links WHERE group_id='61000000-0000-4000-8000-000000000003' AND user_id='61000000-0000-4000-8000-000000000001'));
ROLLBACK;
\echo 'PASS: 017_habit_groups_claim_deletion.sql'
