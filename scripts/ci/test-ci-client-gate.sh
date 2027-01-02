#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
gate="$repo_root/scripts/ci/require-client-checks.sh"
workflow="$repo_root/.github/workflows/ci.yml"

expect_result() {
  local expected="$1" android="$2" ios="$3" dependabot="$4" client_changed="${5:-true}"
  set +e
  ANDROID_WEB_RESULT="$android" IOS_RESULT="$ios" IS_DEPENDABOT_PR="$dependabot" CLIENT_CHANGED="$client_changed" \
    "$gate" >/dev/null 2>&1
  local actual=$?
  set -e
  if [[ "$expected" == pass && "$actual" != 0 ]] || [[ "$expected" == fail && "$actual" == 0 ]]; then
    echo "Unexpected gate result: expected=$expected android=$android ios=$ios dependabot=$dependabot client_changed=$client_changed" >&2
    exit 1
  fi
}

expect_result pass success success false
expect_result pass success success true
expect_result pass success skipped true
expect_result fail success skipped false
expect_result fail success skipped ''
expect_result fail success cancelled true
expect_result fail success failure true
expect_result fail success failure false
expect_result fail failure success true
expect_result fail cancelled skipped true
expect_result fail skipped success false
expect_result pass skipped skipped false false
expect_result fail success skipped false false
expect_result fail skipped success false false
expect_result fail cancelled skipped false false

# The exemption must be implemented by skipping the entire macOS job for
# Dependabot, rather than by downgrading a generic cancelled result.
grep -Fq "github.event.pull_request.user.login != 'dependabot[bot]'" "$workflow"
grep -Fq "CLIENT_CHANGED: \${{ github.event_name == 'push' || needs.changes.outputs.client == 'true' }}" "$workflow"
grep -Fq 'run: scripts/ci/require-client-checks.sh' "$workflow"
! grep -Fq 'IOS_RESULT" == cancelled' "$workflow"

printf '%s\n' 'CI client gate matrix passed'
