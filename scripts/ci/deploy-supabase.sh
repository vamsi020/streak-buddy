#!/usr/bin/env bash
# Shared Supabase deployment helper for staging and production workflows.
# Keeps remote mutation logic in one place while workflows retain distinct
# triggers, provenance checks, concurrency groups, and environment gates.
set -euo pipefail

environment_name="${DEPLOY_ENVIRONMENT:-}"
target_sha="${TARGET_SHA:-}"
project_ref="${SUPABASE_PROJECT_REF:-}"
access_token="${SUPABASE_ACCESS_TOKEN:-}"
db_password="${SUPABASE_DB_PASSWORD:-}"
summary_heading="${DEPLOY_SUMMARY_HEADING:-Supabase deployment}"

if [[ -z "$environment_name" || -z "$target_sha" ]]; then
  echo 'DEPLOY_ENVIRONMENT and TARGET_SHA are required.' >&2
  exit 1
fi

if [[ ! "$target_sha" =~ ^[0-9a-f]{40}$ ]]; then
  echo 'TARGET_SHA must be a full 40-character lowercase commit SHA.' >&2
  exit 1
fi

if [[ "$(git rev-parse HEAD)" != "$target_sha" ]]; then
  echo "Checked-out HEAD does not match TARGET_SHA ($target_sha)." >&2
  exit 1
fi

if [[ -z "$project_ref" || -z "$access_token" || -z "$db_password" ]]; then
  echo "Missing ${environment_name} configuration. See docs/ci-and-releases.md for environment setup." >&2
  exit 1
fi

export SUPABASE_ACCESS_TOKEN="$access_token"
export SUPABASE_DB_PASSWORD="$db_password"

functions="$(find supabase/functions -mindepth 2 -maxdepth 2 -name index.ts -printf '%h\n' | xargs -r -n1 basename | grep -v '^_' | sort | paste -sd ', ' -)"

supabase link --project-ref "$project_ref"
supabase db push --remote --password "$db_password" --yes

for fn_dir in supabase/functions/*/; do
  fn_name="$(basename "$fn_dir")"
  [[ "$fn_name" == _* ]] && continue
  [[ -f "$fn_dir/index.ts" ]] || continue
  supabase functions deploy "$fn_name" --project-ref "$project_ref"
done

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    echo "## ${summary_heading}"
    echo ""
    echo "- Environment: \`${environment_name}\`"
    echo "- Commit SHA: \`${target_sha}\`"
    echo "- Edge Functions: \`${functions:-none}\`"
    echo "- Timestamp (UTC): \`$(date -u +%Y-%m-%dT%H:%M:%SZ)\`"
    echo "- Result: success"
  } >> "$GITHUB_STEP_SUMMARY"
fi
