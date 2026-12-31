#!/usr/bin/env bash
# Fake-command tests for the disposable backend lifecycle; never invoke Docker.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp_parent="${TMPDIR:-/tmp}/opencode"
mkdir -p "$tmp_parent"
tmp="$(mktemp -d "$tmp_parent/local-supabase-ci-test.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

make_fake_repo() {
  local scenario="$1"
  local root="$tmp/$scenario/repo"
  mkdir -p "$root/scripts/ci" "$root/scripts" "$root/supabase/tests" \
    "$root/supabase/functions" "$tmp/$scenario/bin" "$tmp/$scenario/runner"
  cp "$repo_root/scripts/ci/run-local-supabase-ci.sh" "$root/scripts/ci/"
  cp "$repo_root/scripts/ci/assert-local-supabase-status.py" "$root/scripts/ci/"
  chmod +x "$root/scripts/ci/run-local-supabase-ci.sh"
  : > "$root/scripts/seed-local-demo.sql"

  cat > "$root/supabase/tests/run.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
[[ "$DB_URL" == 'postgresql://postgres:postgres@127.0.0.1:54322/postgres' ]]
printf 'sql-tests %s\n' "$DB_URL" >> "$FAKE_LOG"
SH
  cat > "$root/scripts/run-local-e2e.sh" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if env | grep -q '^SUPABASE_'; then exit 91; fi
printf 'e2e local\n' >> "$FAKE_LOG"
[[ "$SCENARIO" != e2e-failure ]]
SH
  chmod +x "$root/supabase/tests/run.sh" "$root/scripts/run-local-e2e.sh"

  cat > "$tmp/$scenario/bin/supabase" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if env | grep -q '^SUPABASE_'; then exit 91; fi
printf 'supabase %s\n' "$*" >> "$FAKE_LOG"
  case "$1 ${2:-}" in
  'start --exclude')
    [[ "$*" == 'start --exclude realtime,storage-api,imgproxy,postgres-meta,studio,edge-runtime,logflare,vector,supavisor' ]]
    printf '%s\n' 'generated-local-key-MUST-NOT-APPEAR' >&2
    [[ "$SCENARIO" != start-failure ]]
    ;;
  'db reset')
    [[ "$*" == 'db reset --local --no-seed' ]]
    ;;
  'status -o')
    printf '%s\n' '{"API_URL":"http://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324","ANON_KEY":"fake-local-anon-key-MUST-NOT-APPEAR"}'
    ;;
  'functions serve')
    printf '%s\n' "$$" > "$FAKE_PID_FILE"
    sleep 600 &
    child_pid=$!
    printf '%s\n' "$child_pid" >> "$FAKE_PID_FILE"
    wait "$child_pid"
    ;;
  'stop --no-backup')
    [[ "$SCENARIO" != stop-timeout ]] || exec sleep 600
    ;;
  *)
    exit 90
    ;;
esac
SH
  cat > "$tmp/$scenario/bin/deno" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if env | grep -q '^SUPABASE_'; then exit 91; fi
printf 'deno %s\n' "$*" >> "$FAKE_LOG"
[[ "$*" == 'test --allow-read supabase/functions/' ]]
SH
  cat > "$tmp/$scenario/bin/psql" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if env | grep -q '^SUPABASE_'; then exit 91; fi
printf 'psql %s\n' "$*" >> "$FAKE_LOG"
[[ "$1" == 'postgresql://postgres:postgres@127.0.0.1:54322/postgres' ]]
[[ "$*" == *'scripts/seed-local-demo.sql'* ]]
SH
cat > "$tmp/$scenario/bin/curl" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
if env | grep -q '^SUPABASE_'; then exit 91; fi
config_file=''
output_file=''
url=''
while (($#)); do
  case "$1" in
    --config) config_file="$2"; shift 2 ;;
    --output) output_file="$2"; shift 2 ;;
    --write-out|--max-time) shift 2 ;;
    http://*) url="$1"; shift ;;
    *) shift ;;
  esac
done
printf 'curl --config %s %s\n' "$config_file" "$url" >> "$FAKE_LOG"
[[ "$url" == 'http://127.0.0.1:54321/functions/v1/bind-device-identity' ]]
[[ "$(stat -c '%a' "$config_file")" == 600 ]]
grep -Fx 'header = "apikey: fake-local-anon-key-MUST-NOT-APPEAR"' "$config_file" >/dev/null
grep -Fx 'header = "Authorization: Bearer fake-local-anon-key-MUST-NOT-APPEAR"' "$config_file" >/dev/null
if [[ "$SCENARIO" == readiness-timeout || "$SCENARIO" == cancellation ]]; then
  [[ "$SCENARIO" != cancellation ]] || sleep 1
  printf '%s\n' '{"message":"not ready"}' > "$output_file"
  printf 503
else
  printf '%s\n' '{"error":{"code":"invalid_token","message":"Authorization token is invalid or expired."}}' > "$output_file"
  printf 401
fi
SH
  chmod +x "$tmp/$scenario/bin/"*
  printf '%s\n' "$root"
}

assert_logged() {
  local log="$1"
  local needle="$2"
  grep -Fq "$needle" "$log" || {
    printf 'Expected lifecycle event missing: %s\n' "$needle" >&2
    cat "$log" >&2
    return 1
  }
}

run_case() {
  local scenario="$1"
  local readiness_timeout="${2:-5}"
  local root="$3"
  local cleanup_timeout="${4:-5}"
  local log="$tmp/$scenario/commands.log"
  local runner="$tmp/$scenario/runner"
  set +e
  PATH="$tmp/$scenario/bin:$PATH" \
    RUNNER_TEMP="$runner" \
    GITHUB_RUN_ID="$scenario" \
    GITHUB_RUN_ATTEMPT=1 \
    FAKE_LOG="$log" \
    FAKE_PID_FILE="$tmp/$scenario/function-pids" \
    SCENARIO="$scenario" \
    BACKEND_READINESS_TIMEOUT_SECONDS="$readiness_timeout" \
    BACKEND_CLEANUP_TIMEOUT_SECONDS="$cleanup_timeout" \
    SUPABASE_ACCESS_TOKEN='remote-token-MUST-NOT-BE-USED' \
    SUPABASE_DB_PASSWORD='remote-password-MUST-NOT-BE-USED' \
    "$root/scripts/ci/run-local-supabase-ci.sh" >"$tmp/$scenario/run.stdout"
  local result=$?
  set -e
  printf '%s\n' "$result"
}

# The schemes, exact service ports, hostnames, and URL components must all be
# local before demo fixture SQL is allowed to run.
status_rejected() {
  if printf '%s\n' "$1" | python3 "$repo_root/scripts/ci/assert-local-supabase-status.py" >/dev/null 2>&1; then
    printf 'Unsafe Supabase status unexpectedly passed: %s\n' "$1" >&2
    exit 1
  fi
}
status_rejected '{"API_URL":"https://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://127.0.0.1:54322","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://localhost.evil:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://127.0.0.1:54321@remote.invalid:80","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://@127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@remote.invalid:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/postgres","MAILPIT_URL":"http://127.0.0.1:54324?next=https://remote.invalid"}'
status_rejected '{"API_URL":"http://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:54322/not-postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'
status_rejected '{"API_URL":"http://127.0.0.1:54321","DB_URL":"postgresql://postgres:postgres@127.0.0.1:bad/postgres","MAILPIT_URL":"http://127.0.0.1:54324"}'

root="$(make_fake_repo success)"
result="$(run_case success 5 "$root")"
[[ "$result" == 0 ]]
success_log="$tmp/success/commands.log"
assert_logged "$success_log" 'supabase start --exclude realtime,storage-api,imgproxy,postgres-meta,studio,edge-runtime,logflare,vector,supavisor'
assert_logged "$success_log" 'supabase db reset --local --no-seed'
assert_logged "$success_log" 'sql-tests postgresql://postgres:postgres@127.0.0.1:54322/postgres'
assert_logged "$success_log" 'deno test --allow-read supabase/functions/'
assert_logged "$success_log" 'psql postgresql://postgres:postgres@127.0.0.1:54322/postgres -X -v ON_ERROR_STOP=1 -f scripts/seed-local-demo.sql'
assert_logged "$success_log" 'curl --config '
assert_logged "$success_log" 'http://127.0.0.1:54321/functions/v1/bind-device-identity'
assert_logged "$success_log" 'e2e local'
assert_logged "$success_log" 'supabase stop --no-backup'
[[ ! -e "$tmp/success/runner/streak-buddy-supabase-success-1.started" ]]
! grep -Fq 'generated-local-key-MUST-NOT-APPEAR' "$tmp/success/run.stdout"
! grep -Fq 'fake-local-anon-key-MUST-NOT-APPEAR' "$success_log"
! grep -Fq 'fake-local-anon-key-MUST-NOT-APPEAR' "$tmp/success/run.stdout"

root="$(make_fake_repo marker-collision)"
mkdir -p "$tmp/marker-collision/runner"
printf '%s\n' 'another-run:1' > "$tmp/marker-collision/runner/streak-buddy-supabase-marker-collision-1.started"
result="$(run_case marker-collision 5 "$root")"
[[ "$result" != 0 ]]
[[ ! -s "$tmp/marker-collision/commands.log" ]]

root="$(make_fake_repo start-failure)"
result="$(run_case start-failure 5 "$root")"
[[ "$result" != 0 ]]
assert_logged "$tmp/start-failure/commands.log" 'supabase stop --no-backup'
! grep -Fq 'supabase db reset' "$tmp/start-failure/commands.log"

root="$(make_fake_repo readiness-timeout)"
result="$(run_case readiness-timeout 1 "$root")"
[[ "$result" != 0 ]]
assert_logged "$tmp/readiness-timeout/commands.log" 'supabase functions serve'
assert_logged "$tmp/readiness-timeout/commands.log" 'supabase stop --no-backup'
! grep -Fq 'e2e local' "$tmp/readiness-timeout/commands.log"

root="$(make_fake_repo e2e-failure)"
result="$(run_case e2e-failure 5 "$root")"
[[ "$result" != 0 ]]
assert_logged "$tmp/e2e-failure/commands.log" 'e2e local'
assert_logged "$tmp/e2e-failure/commands.log" 'supabase stop --no-backup'

root="$(make_fake_repo stop-timeout)"
result="$(run_case stop-timeout 5 "$root" 1)"
[[ "$result" != 0 ]]
assert_logged "$tmp/stop-timeout/commands.log" 'supabase stop --no-backup'
[[ -f "$tmp/stop-timeout/runner/streak-buddy-supabase-stop-timeout-1.started" ]]

# Send TERM while the fake readiness probe is pending. The trap must stop both
# the background functions process and the local Supabase stack.
root="$(make_fake_repo cancellation)"
cancel_log="$tmp/cancellation/commands.log"
PATH="$tmp/cancellation/bin:$PATH" \
  RUNNER_TEMP="$tmp/cancellation/runner" \
  GITHUB_RUN_ID=cancellation \
  GITHUB_RUN_ATTEMPT=1 \
  FAKE_LOG="$cancel_log" \
  FAKE_PID_FILE="$tmp/cancellation/function-pids" \
  SCENARIO=cancellation \
  BACKEND_READINESS_TIMEOUT_SECONDS=30 \
  SUPABASE_ACCESS_TOKEN='remote-token-MUST-NOT-BE-USED' \
  SUPABASE_DB_PASSWORD='remote-password-MUST-NOT-BE-USED' \
  "$root/scripts/ci/run-local-supabase-ci.sh" >"$tmp/cancellation/stdout.log" 2>&1 &
pid=$!
for _ in {1..100}; do
  if grep -Fq 'curl ' "$cancel_log" 2>/dev/null; then
    break
  fi
  sleep 0.05
done
assert_logged "$cancel_log" 'curl '
kill -TERM "$pid"
set +e
wait "$pid"
result=$?
set -e
[[ "$result" == 143 ]]
assert_logged "$cancel_log" 'supabase stop --no-backup'
[[ ! -e "$tmp/cancellation/runner/streak-buddy-supabase-cancellation-1.started" ]]
while IFS= read -r process_id; do
  for _ in {1..20}; do
    if ! kill -0 "$process_id" 2>/dev/null; then break; fi
    process_state="$(awk '{print $3}' "/proc/$process_id/stat" 2>/dev/null || true)"
    [[ "$process_state" == Z ]] && break
    sleep 0.05
  done
  if kill -0 "$process_id" 2>/dev/null && [[ "$process_state" != Z ]]; then
    printf 'Edge Functions process survived cancellation: %s\n' "$process_id" >&2
    exit 1
  fi
done < "$tmp/cancellation/function-pids"

printf '%s\n' 'local Supabase lifecycle fake-command tests passed'
