#!/usr/bin/env bash
# Scan only validated commit ranges; the report should be written to runner-temp storage.
set -euo pipefail

usage() {
  echo 'Usage: scan-git-history-secrets.sh --base SHA --head SHA --report FILE [--repo DIR] [--config FILE]' >&2
  exit 2
}

fail() {
  printf 'history-secret-scan: %s\n' "$1" >&2
  exit 1
}

base=''
head=''
report=''
repo='.'
config=''
while (($#)); do
  case "$1" in
    --base) (($# >= 2)) || usage; base=$2; shift 2 ;;
    --head) (($# >= 2)) || usage; head=$2; shift 2 ;;
    --report) (($# >= 2)) || usage; report=$2; shift 2 ;;
    --repo) (($# >= 2)) || usage; repo=$2; shift 2 ;;
    --config) (($# >= 2)) || usage; config=$2; shift 2 ;;
    *) usage ;;
  esac
done

[[ -n "$base" && -n "$head" && -n "$report" ]] || usage

# Validate opaque refs before composing the git log range. This prevents option
# injection through event-provided SHA strings and fails closed on incomplete fetches.
[[ "$base" =~ ^[[:xdigit:]]{40}$ ]] || fail 'base must be a full 40-character commit SHA.'
[[ "$head" =~ ^[[:xdigit:]]{40}$ ]] || fail 'head must be a full 40-character commit SHA.'
git -C "$repo" cat-file -e "${head}^{commit}" 2>/dev/null || fail 'head commit is unavailable in the checkout.'

if [[ "$base" == '0000000000000000000000000000000000000000' ]]; then
  # GitHub uses the all-zero before SHA for branch creation. Scan all commits
  # reachable from the validated after/head SHA instead of skipping history.
  log_opts=$head
else
  git -C "$repo" cat-file -e "${base}^{commit}" 2>/dev/null || fail 'base commit is unavailable in the checkout.'
  log_opts="${base}..${head}"
fi

gitleaks=(go run github.com/zricethezav/gitleaks/v8@v8.30.1 git)
if [[ -n "$config" ]]; then
  gitleaks+=(--config "$config")
fi
"${gitleaks[@]}" \
  --log-opts="$log_opts" \
  --redact \
  --no-banner \
  --no-color \
  --report-format json \
  --report-path "$report" \
  "$repo"
