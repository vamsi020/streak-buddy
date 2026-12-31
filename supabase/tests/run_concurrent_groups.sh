#!/usr/bin/env bash
set -euo pipefail

DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
TMP_DIR="$(mktemp -d /tmp/opencode/groups-concurrent.XXXXXX)"
GROUP_CAP='71000000-0000-4000-8000-000000000001'
GROUP_REVOKE='71000000-0000-4000-8000-000000000002'
PREFIX='^71[0-9a-f-]{34}$'

cleanup_db() {
  psql "$DB_URL" -X -v ON_ERROR_STOP=1 -q <<SQL || true
    DELETE FROM public.habit_group_invites WHERE group_id IN ('$GROUP_CAP'::uuid, '$GROUP_REVOKE'::uuid);
    DELETE FROM public.habit_group_checkins WHERE group_id IN ('$GROUP_CAP'::uuid, '$GROUP_REVOKE'::uuid);
    DELETE FROM public.habit_group_links WHERE group_id IN ('$GROUP_CAP'::uuid, '$GROUP_REVOKE'::uuid);
    DELETE FROM public.habit_group_members WHERE group_id IN ('$GROUP_CAP'::uuid, '$GROUP_REVOKE'::uuid);
    DELETE FROM public.habit_groups WHERE id IN ('$GROUP_CAP'::uuid, '$GROUP_REVOKE'::uuid);
    DELETE FROM public.habit_group_join_attempts WHERE user_id::text ~ '$PREFIX';
    DELETE FROM public.habits WHERE user_id::text ~ '$PREFIX';
    DELETE FROM public.device_identities WHERE user_id::text ~ '$PREFIX';
    DELETE FROM public.profiles WHERE user_id::text ~ '$PREFIX';
    DELETE FROM auth.users WHERE id::text ~ '$PREFIX';
SQL
}
cleanup() {
  cleanup_db
  rm -rf "$TMP_DIR"
}
trap cleanup EXIT
cleanup_db

psql "$DB_URL" -X -v ON_ERROR_STOP=1 -q <<'SQL'
WITH users(id, n) AS (
  SELECT ('71000000-0000-4000-8000-' || lpad(i::text,12,'0'))::uuid, i FROM generate_series(1,9) i
)
INSERT INTO auth.users(id,aud,role,email,is_anonymous,created_at,updated_at)
SELECT id,'authenticated','authenticated','g-concurrent-'||n||'@example.invalid',false,now(),now() FROM users;
WITH users(id, n) AS (
  SELECT ('71000000-0000-4000-8000-' || lpad(i::text,12,'0'))::uuid, i FROM generate_series(1,9) i
)
UPDATE public.profiles p SET display_handle='Concurrent-'||n,primary_device_key=repeat(chr(64+n),43) FROM users u WHERE p.user_id=u.id;
WITH users(id,n) AS (
  SELECT ('71000000-0000-4000-8000-' || lpad(i::text,12,'0'))::uuid, i FROM generate_series(1,9) i
)
INSERT INTO public.device_identities(public_key_b64,user_id,anonymous_id,public_key_fingerprint,display_handle,is_primary,created_at,updated_at)
SELECT repeat(chr(64+n),43),id,'concurrent-'||n,'fp-'||n,'Concurrent-'||n,true,now(),now() FROM users;
WITH users(id,n) AS (
  SELECT ('71000000-0000-4000-8000-' || lpad(i::text,12,'0'))::uuid, i FROM generate_series(1,9) i
)
INSERT INTO public.habits(id,user_id,title,icon_key,color_key,frequency_type,target_days_per_week,rest_days_per_week,created_at,updated_at)
SELECT 'concurrent-habit-'||n,id,'Habit '||n,'walk','slate','daily',7,0,now(),now() FROM users;
INSERT INTO public.habit_groups(id,name,shared_habit_title,frequency,weekly_target,max_members) VALUES
('71000000-0000-4000-8000-000000000001','Capacity Race','Run','daily',7,8),
('71000000-0000-4000-8000-000000000002','Revoke Race','Read','daily',7,8);
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date)
SELECT ('72000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'71000000-0000-4000-8000-000000000001',('71000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,'Concurrent-'||i,CASE WHEN i=1 THEN 'owner' ELSE 'member' END,now()+i*interval '1 second','2026-12-20' FROM generate_series(1,7) i;
INSERT INTO public.habit_group_members(id,group_id,user_id,display_handle,role,joined_at,joined_date) VALUES
('72000000-0000-4000-8000-000000000101','71000000-0000-4000-8000-000000000002','71000000-0000-4000-8000-000000000001','Concurrent-1','owner',now(),'2026-12-20');
INSERT INTO public.habit_group_invites(code,group_id,created_by,expires_at) VALUES
('RACE2345','71000000-0000-4000-8000-000000000001','71000000-0000-4000-8000-000000000001',now()+interval '1 day'),
('RACE2346','71000000-0000-4000-8000-000000000002','71000000-0000-4000-8000-000000000001',now()+interval '1 day');
SQL

run_as() {
  local file="$1" user="$2" key="$3" code="$4" habit="$5"
  psql "$DB_URL" -X -v ON_ERROR_STOP=1 -Atq -c "SELECT set_config('request.jwt.claim.role','authenticated',false); SELECT set_config('request.jwt.claim.sub','$user',false); SET LOCAL ROLE authenticated; SELECT public.join_habit_group(repeat('$key',43),'$code','concurrent-habit-$habit','2026-12-30');" >"$file" 2>&1 || true
}

run_as "$TMP_DIR/join8" '71000000-0000-4000-8000-000000000008' H RACE2345 8 & p8=$!
run_as "$TMP_DIR/join9" '71000000-0000-4000-8000-000000000009' I RACE2345 9 & p9=$!
wait "$p8" "$p9"

successes=$(grep -l 'group_id' "$TMP_DIR"/join[89] | wc -l)
failures=$(grep -l 'group_full' "$TMP_DIR"/join[89] | wc -l)
[[ "$successes" -eq 1 && "$failures" -eq 1 ]]
[[ "$(psql "$DB_URL" -X -Atq -c "SELECT count(*) FROM public.habit_group_members WHERE group_id='$GROUP_CAP' AND left_at IS NULL")" -eq 8 ]]
[[ "$(psql "$DB_URL" -X -Atq -c "SELECT count(*) FROM (SELECT user_id FROM public.habit_group_members WHERE group_id='$GROUP_CAP' AND left_at IS NULL GROUP BY user_id HAVING count(*)>1) d")" -eq 0 ]]

(
  psql "$DB_URL" -X -v ON_ERROR_STOP=1 -Atq -c "SELECT set_config('request.jwt.claim.role','authenticated',false); SELECT set_config('request.jwt.claim.sub','71000000-0000-4000-8000-000000000001',false); SET LOCAL ROLE authenticated; SELECT public.revoke_habit_group_invite(repeat('A',43),'RACE2346');" >"$TMP_DIR/revoke" 2>&1 || true
) & pr=$!
run_as "$TMP_DIR/join-revoke" '71000000-0000-4000-8000-000000000008' H RACE2346 8 & pj=$!
wait "$pr" "$pj"

if grep -q 'invite_expired' "$TMP_DIR/join-revoke"; then
  grep -q 'revoked_at' "$TMP_DIR/revoke"
else
  grep -q 'group_id' "$TMP_DIR/join-revoke"
  [[ "$(psql "$DB_URL" -X -Atq -c "SELECT count(*)=1 AND bool_and(revoked_at IS NOT NULL) FROM public.habit_group_invites WHERE code='RACE2346'")" == "t" ]]
  [[ "$(psql "$DB_URL" -X -Atq -c "SELECT count(*)=1 FROM public.habit_group_members WHERE group_id='$GROUP_REVOKE' AND user_id='71000000-0000-4000-8000-000000000008' AND left_at IS NULL")" == "t" ]]
fi

echo "PASS: concurrent habit-group last-place and revoke-vs-join races"
