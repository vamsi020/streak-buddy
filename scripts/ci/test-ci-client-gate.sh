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

# Push filtering needs a real repository and history before the action runs.
python3 - "$workflow" <<'PY'
import re
import sys
from pathlib import Path

workflow = Path(sys.argv[1]).read_text()
match = re.search(r'^  changes:\n(.*?)(?=^  [\w-]+:\n|\Z)', workflow, re.M | re.S)
assert match, 'missing changes job'
job = match.group(1)
assert re.search(r'^    permissions:\n      contents: read\n      pull-requests: read$', job, re.M), 'changes job must remain read-only'
assert 'client: ${{ steps.paths.outputs.client }}' in job, 'client output must remain wired'
steps = re.findall(r'^      - name: [^\n]+\n(.*?)(?=^      - name: |\Z)', job, re.M | re.S)
assert len(steps) >= 2, 'checkout and filter steps required'
checkout, paths = steps[:2]
assert 'uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1' in checkout, 'pinned checkout must precede filter'
assert re.search(r'^          persist-credentials: false$', checkout, re.M), 'checkout must not persist credentials'
assert re.search(r'^          fetch-depth: 0$', checkout, re.M), 'push comparison needs history'
assert not re.search(r'^        (if|continue-on-error):', checkout, re.M), 'checkout must not be skipped or ignored'
assert 'id: paths' in paths and 'uses: dorny/paths-filter@de90cc6fb38fc0963ad72b210f1f284cd68cea36' in paths, 'pinned filter must follow checkout'
assert 'predicate-quantifier:' not in job, 'unsupported action input'
assert re.search(r'^            client:\n', paths, re.M), 'client path classification must remain'
PY

printf '%s\n' 'CI client gate matrix passed'
