#!/usr/bin/env bash
# Contract tests for Spec 007 Subtask 1; keep checks independent of GitHub Actions.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
contract="$repo_root/scripts/ci/release-contract.sh"
fixture="$repo_root/test/ci/fixtures/pubspec-valid.yaml"
invalid_fixture="$repo_root/test/ci/fixtures/pubspec-invalid.yaml"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

reject() {
  local output="$tmp/rejected.txt"
  if "$@" >"$output" 2>&1; then
    printf 'FAIL: expected rejection: %s\n' "$1" >&2
    exit 1
  fi
}

sha='0123456789abcdef0123456789abcdef01234567'
other_sha='1123456789abcdef0123456789abcdef01234567'

# Matching tag, pubspec version, resolved tag commit and positive CI run number.
[[ "$("$contract" version --pubspec "$fixture")" == '1.2.3' ]]
reject "$contract" version --pubspec "$invalid_fixture"
metadata=$("$contract" validate-release --pubspec "$fixture" --tag v1.2.3 \
  --tag-sha "$sha" --sha "$sha" --build-number 27)
[[ "$metadata" == '{"version":"1.2.3","commit_sha":"0123456789abcdef0123456789abcdef01234567","native_build_number":27}' ]]

reject "$contract" validate-release --pubspec "$fixture" --tag v9.9.9 \
  --tag-sha "$sha" --sha "$sha" --build-number 27
reject "$contract" validate-release --pubspec "$fixture" --tag v1.2.3 \
  --tag-sha "$other_sha" --sha "$sha" --build-number 27
reject "$contract" validate-release --pubspec "$invalid_fixture" --tag v1.2.3 \
  --tag-sha "$sha" --sha "$sha" --build-number 27
for number in '' 0 -1 nope 2100000001; do
  reject "$contract" validate-release --pubspec "$fixture" --tag v1.2.3 \
    --tag-sha "$sha" --sha "$sha" --build-number "$number"
done
reject "$contract" validate-release --pubspec "$fixture" --tag v1.2.3 \
  --tag-sha "$sha" --sha "$sha"

web_json=$("$contract" web-metadata --pubspec "$fixture" --sha "$sha")
[[ "$web_json" == '{"version":"1.2.3","commit_sha":"0123456789abcdef0123456789abcdef01234567"}' ]]
"$contract" web-metadata --pubspec "$fixture" --sha "$sha" --output "$tmp/web-metadata.json"
[[ "$(cat "$tmp/web-metadata.json")" == "$web_json" ]]
reject "$contract" web-metadata --pubspec "$fixture" --sha short

[[ $(env -u ORG_GRADLE_PROJECT_androidReleaseStoreFile \
  -u ORG_GRADLE_PROJECT_androidReleaseStorePassword \
  -u ORG_GRADLE_PROJECT_androidReleaseKeyAlias \
  -u ORG_GRADLE_PROJECT_androidReleaseKeyPassword \
  "$contract" signing-mode) == unsigned ]]

# Whitespace-only properties match Gradle's isNotBlank() behavior.
[[ $(env ORG_GRADLE_PROJECT_androidReleaseStoreFile='   ' \
  ORG_GRADLE_PROJECT_androidReleaseStorePassword=$'\t' \
  ORG_GRADLE_PROJECT_androidReleaseKeyAlias=' ' \
  ORG_GRADLE_PROJECT_androidReleaseKeyPassword=$'\n' \
  "$contract" signing-mode) == unsigned ]]

# Partial trusted inputs fail without reproducing any secret-like value.
secret_marker='DO_NOT_PRINT_SIGNING_SECRET'
reject env ORG_GRADLE_PROJECT_androidReleaseStoreFile="$tmp/keystore" \
  ORG_GRADLE_PROJECT_androidReleaseStorePassword="$secret_marker" \
  "$contract" signing-mode
! grep -Fq "$secret_marker" "$tmp/rejected.txt"

# A whitespace-only password is absent, not a complete signing configuration.
reject env ORG_GRADLE_PROJECT_androidReleaseStoreFile="$tmp/keystore" \
  ORG_GRADLE_PROJECT_androidReleaseStorePassword='   ' \
  ORG_GRADLE_PROJECT_androidReleaseKeyAlias='release' \
  ORG_GRADLE_PROJECT_androidReleaseKeyPassword='protected-value' \
  "$contract" signing-mode
! grep -Fq 'protected-value' "$tmp/rejected.txt"

touch "$tmp/keystore"
[[ $(env ORG_GRADLE_PROJECT_androidReleaseStoreFile="$tmp/keystore" \
  ORG_GRADLE_PROJECT_androidReleaseStorePassword='protected-value' \
  ORG_GRADLE_PROJECT_androidReleaseKeyAlias='release' \
  ORG_GRADLE_PROJECT_androidReleaseKeyPassword='protected-value' \
  "$contract" signing-mode) == signed ]]
reject env ORG_GRADLE_PROJECT_androidReleaseStoreFile="$tmp/missing-keystore" \
  ORG_GRADLE_PROJECT_androidReleaseStorePassword='protected-value' \
  ORG_GRADLE_PROJECT_androidReleaseKeyAlias='release' \
  ORG_GRADLE_PROJECT_androidReleaseKeyPassword='protected-value' \
  "$contract" signing-mode
! grep -Fq 'protected-value' "$tmp/rejected.txt"

# Prevent reintroduction of the unsafe fallback while keeping debug builds intact.
! grep -Fq 'signingConfigs.getByName("debug")' "$repo_root/android/app/build.gradle.kts"
grep -Fq 'androidReleaseStorePassword' "$repo_root/android/app/build.gradle.kts"

printf 'release-contract tests passed\n'
