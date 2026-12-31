#!/usr/bin/env bash
# Regression test: a secret removed by a later commit must still fail history scanning.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
scanner="$repo_root/scripts/ci/scan-git-history-secrets.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

repo="$tmp/repo"
mkdir "$repo"
git -C "$repo" init -q
git -C "$repo" config user.name 'History scan regression test'
git -C "$repo" config user.email 'history-scan@example.invalid'
printf 'clean baseline\n' > "$repo/README"
git -C "$repo" add README
git -C "$repo" commit -qm 'baseline'
base=$(git -C "$repo" rev-parse HEAD)

# A custom rule makes the synthetic finding deterministic without using a live credential.
sentinel="SYNTHETIC_HISTORY_SECRET_$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
cat > "$tmp/gitleaks.toml" <<'TOML'
title = "synthetic history scan regression"

[[rules]]
id = "synthetic-history-secret"
description = "Synthetic secret used only by the history scan regression test"
regex = '''SYNTHETIC_HISTORY_SECRET_[a-f0-9]+'''
TOML

printf '%s\n' "$sentinel" > "$repo/temporary-token.txt"
git -C "$repo" add temporary-token.txt
git -C "$repo" commit -qm 'add synthetic secret'
git -C "$repo" rm -q temporary-token.txt
git -C "$repo" commit -qm 'remove synthetic secret'
head=$(git -C "$repo" rev-parse HEAD)

if "$scanner" --repo "$repo" --base "$base" --head "$head" \
  --report "$tmp/history-report.json" --config "$tmp/gitleaks.toml" \
  > "$tmp/scanner-output.txt" 2>&1; then
  echo 'FAIL: expected the history scan to reject the removed synthetic secret.' >&2
  exit 1
fi
test -s "$tmp/history-report.json"

if grep -Fq "$sentinel" "$tmp/scanner-output.txt" "$tmp/history-report.json"; then
  echo 'FAIL: synthetic secret was not redacted from scanner output/report.' >&2
  exit 1
fi

# A branch-creation event has an all-zero before SHA. It must scan all history
# reachable from after/head and still find the removed synthetic secret.
if "$scanner" --repo "$repo" \
  --base '0000000000000000000000000000000000000000' --head "$head" \
  --report "$tmp/branch-creation-report.json" --config "$tmp/gitleaks.toml" \
  > "$tmp/branch-creation-output.txt" 2>&1; then
  echo 'FAIL: branch-creation full-history scan skipped the removed synthetic secret.' >&2
  exit 1
fi
test -s "$tmp/branch-creation-report.json"
if grep -Fq "$sentinel" "$tmp/branch-creation-output.txt" "$tmp/branch-creation-report.json"; then
  echo 'FAIL: branch-creation scan did not redact the synthetic secret.' >&2
  exit 1
fi

# Invalid refs must fail before they can become a git --log-opts range.
if "$scanner" --repo "$repo" --base '--all' --head "$head" \
  --report "$tmp/invalid-report.json" > "$tmp/invalid-output.txt" 2>&1; then
  echo 'FAIL: malformed base SHA unexpectedly passed validation.' >&2
  exit 1
fi
grep -Fq 'base must be a full 40-character commit SHA.' "$tmp/invalid-output.txt"

echo 'Git history secret scan regression passed (removed secret detected; output redacted).'
