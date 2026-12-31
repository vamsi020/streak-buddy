#!/usr/bin/env bash
# Disposable local Supabase lifecycle for the read-only backend PR check.
# No remote project is linked or addressed; all database URLs are loopback-only.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$repo_root"

readonly local_db_url='postgresql://postgres:postgres@127.0.0.1:54322/postgres'
readonly run_id="${GITHUB_RUN_ID:-local-${BASHPID}}"
readonly run_attempt="${GITHUB_RUN_ATTEMPT:-0}"
readonly cleanup_marker="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/streak-buddy-supabase-${run_id}-${run_attempt}.started"
readonly readiness_timeout="${BACKEND_READINESS_TIMEOUT_SECONDS:-120}"
readonly cleanup_timeout="${BACKEND_CLEANUP_TIMEOUT_SECONDS:-120}"

if [[ ! "$run_id" =~ ^[A-Za-z0-9._-]{1,128}$ || ! "$run_attempt" =~ ^[0-9]{1,8}$ ]]; then
  echo 'GitHub run identity is malformed; refusing to create a cleanup marker.' >&2
  exit 2
fi

if [[ ! "$readiness_timeout" =~ ^[1-9][0-9]{0,2}$ ]] || (( readiness_timeout > 300 )); then
  echo 'Backend readiness timeout must be an integer from 1 to 300 seconds.' >&2
  exit 2
fi
if [[ ! "$cleanup_timeout" =~ ^[1-9][0-9]{0,2}$ ]] || (( cleanup_timeout > 300 )); then
  echo 'Backend cleanup timeout must be an integer from 1 to 300 seconds.' >&2
  exit 2
fi

# Do not let a runner's ambient Supabase credentials turn a local check into a
# remote operation. The local CLI derives its URLs and keys from this project.
while IFS='=' read -r name _; do
  [[ "$name" == SUPABASE_* ]] && unset "$name"
done < <(env)

umask 077
work_dir="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/streak-buddy-backend.XXXXXX")"
functions_pid=''
stack_may_be_running=0

cleanup() {
  local result=$?
  local cleanup_failed=0
  trap - EXIT INT TERM
  set +e

  if [[ -n "$functions_pid" ]]; then
    # `supabase functions serve` may spawn a child runtime. It is started in a
    # dedicated session below so cleanup can terminate the entire process tree.
    kill -TERM -- "-$functions_pid" 2>/dev/null
    for _ in {1..100}; do
      kill -0 -- "-$functions_pid" 2>/dev/null || break
      sleep 0.1
    done
    kill -KILL -- "-$functions_pid" 2>/dev/null
    wait "$functions_pid" 2>/dev/null
    functions_pid=''
  fi

  if (( stack_may_be_running )); then
    if timeout --foreground "${cleanup_timeout}s" supabase stop --no-backup >"$work_dir/stop.log" 2>&1; then
      rm -f -- "$cleanup_marker"
    else
      echo "Local Supabase cleanup failed or exceeded ${cleanup_timeout}s; Actions will retry stack shutdown." >&2
      cleanup_failed=1
    fi
  fi

  rm -rf "$work_dir"
  if (( result == 0 && cleanup_failed != 0 )); then
    result=1
  fi
  exit "$result"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

run_quietly() {
  local description="$1"
  shift
  if ! "$@" >"$work_dir/command.log" 2>&1; then
    echo "$description failed; printing redacted error lines only:" >&2
    sed -E 's/eyJ[A-Za-z0-9._-]+/<redacted-jwt>/g; s/(sb_secret|sb_publishable|sbp)_[A-Za-z0-9_-]+/<redacted-key>/g' "$work_dir/command.log" \
      | grep -iE 'error|unknown|invalid|flag|failed|cannot|no such|config\.toml' | tail -n 10 >&2 || true
    if command -v ss >/dev/null 2>&1; then
      echo "Listening Supabase ports:" >&2
      ss -H -ltn '( sport = :54321 or sport = :54322 or sport = :54324 )' >&2 || true
    fi
    if command -v docker >/dev/null 2>&1; then
      echo "Docker containers:" >&2
      docker ps -a --format '{{.Names}} {{.Status}} {{.Ports}}' >&2 || true
    fi
    return 1
  fi
}

printf '%s\n' 'Starting disposable local Supabase stack.'
mkdir -p "$(dirname "$cleanup_marker")"
if [[ -e "$cleanup_marker" || -L "$cleanup_marker" ]]; then
  echo 'A cleanup marker already exists for this run; refusing to reuse it.' >&2
  exit 1
fi
printf '%s\n' "$run_id:$run_attempt" > "$cleanup_marker"
stack_may_be_running=1
run_quietly 'Local Supabase startup' timeout --foreground 10m supabase start \
  --exclude realtime,storage-api,imgproxy,postgres-meta,studio,edge-runtime,logflare,vector,supavisor

printf '%s\n' 'Resetting the local database from committed migrations only.'
run_quietly 'Local migration reset' timeout --foreground 10m supabase db reset --local --no-seed

printf '%s\n' 'Running committed SQL/RLS checks against loopback Postgres.'
timeout --foreground 10m env DB_URL="$local_db_url" ./supabase/tests/run.sh

printf '%s\n' 'Running pinned Deno unit tests without network permissions.'
timeout --foreground 5m deno test --allow-read supabase/functions/

printf '%s\n' 'Validating local endpoints before applying demo-only seed data.'
if ! status_json="$(supabase status -o json 2>"$work_dir/status.log")" ||
  ! printf '%s' "$status_json" | python3 scripts/ci/assert-local-supabase-status.py; then
  echo 'Could not verify local Supabase endpoints; demo seeding was refused.' >&2
  exit 1
fi
local_anon_key="$(printf '%s' "$status_json" | python3 -c '
import json, re, sys
try:
    value = json.load(sys.stdin)["ANON_KEY"]
except (KeyError, TypeError, json.JSONDecodeError):
    raise SystemExit(1)
if not isinstance(value, str) or re.fullmatch(r"[A-Za-z0-9._-]+", value) is None:
    raise SystemExit(1)
print(value)
')" || {
  echo 'Could not obtain a safe local anonymous key for the Edge readiness probe.' >&2
  exit 1
}
timeout --foreground 1m psql "$local_db_url" -X -v ON_ERROR_STOP=1 -f scripts/seed-local-demo.sql

printf '%s\n' 'Starting local Edge Functions and waiting for authenticated readiness.'
setsid supabase functions serve >"$work_dir/functions.log" 2>&1 &
functions_pid=$!
cat >"$work_dir/edge-readiness.curlrc" <<EOF
silent
show-error
request = "POST"
header = "apikey: $local_anon_key"
header = "Authorization: Bearer $local_anon_key"
header = "Content-Type: application/json"
data = "{}"
EOF
chmod 0600 "$work_dir/edge-readiness.curlrc"
deadline=$((SECONDS + readiness_timeout))
ready=0
while (( SECONDS < deadline )); do
  if ! kill -0 "$functions_pid" 2>/dev/null; then
    echo 'Local Edge Functions process exited before readiness.' >&2
    exit 1
  fi
  http_status="$(curl --config "$work_dir/edge-readiness.curlrc" \
    --output "$work_dir/edge-readiness.json" --write-out '%{http_code}' --max-time 2 \
    http://127.0.0.1:54321/functions/v1/bind-device-identity 2>/dev/null || true)"
  # A locally signed anon JWT passes Kong's JWT check; the function then returns
  # its own JSON invalid_token response after reaching Auth. A bare 401 could
  # come from Kong before the Edge runtime is ready, so it is not sufficient.
  if [[ "$http_status" == 401 ]] && python3 -c '
import json, sys
try:
    raise SystemExit(0 if json.load(sys.stdin).get("error", {}).get("code") == "invalid_token" else 1)
except (AttributeError, json.JSONDecodeError):
    raise SystemExit(1)
' <"$work_dir/edge-readiness.json"; then
    ready=1
    break
  fi
  sleep 2
done
if (( ! ready )); then
  echo "Local Edge Functions did not become ready within ${readiness_timeout}s." >&2
  exit 1
fi

printf '%s\n' 'Running local-stack end-to-end checks.'
if ! timeout --foreground 20m ./scripts/run-local-e2e.sh; then
  echo 'E2E failed; printing redacted Edge Functions log lines:' >&2
  sed -E 's/eyJ[A-Za-z0-9._-]+/<redacted-jwt>/g; s/(sb_secret|sb_publishable|sbp)_[A-Za-z0-9_-]+/<redacted-key>/g' "$work_dir/functions.log" 2>/dev/null \
    | tail -n 20 >&2 || true
  exit 1
fi
printf '%s\n' 'Disposable local Supabase integration checks passed.'
