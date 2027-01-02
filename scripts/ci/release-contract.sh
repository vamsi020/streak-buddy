#!/usr/bin/env bash
# Shared release metadata and Android signing contract for CI callers.
set -euo pipefail

fail() {
  printf 'release-contract: %s\n' "$1" >&2
  exit 1
}

usage() {
  cat >&2 <<'USAGE'
Usage:
  scripts/ci/release-contract.sh version [--pubspec FILE]
  scripts/ci/release-contract.sh validate-release --tag TAG --tag-sha SHA --sha SHA --build-number NUMBER [--pubspec FILE]
  scripts/ci/release-contract.sh web-metadata --sha SHA [--pubspec FILE] [--output FILE]
  scripts/ci/release-contract.sh signing-mode

The signing-mode command reads the four ORG_GRADLE_PROJECT_androidRelease* values
and prints only "unsigned" or "signed". Secret values are never included in errors.
USAGE
  exit 2
}

read_semver() {
  local file=$1 version
  [[ -f "$file" ]] || fail 'pubspec.yaml is unavailable.'
  version=$(sed -nE 's/^version:[[:space:]]*([^[:space:]#]+).*$/\1/p' "$file" | head -n 1)
  [[ -n "$version" ]] || fail 'pubspec.yaml has no readable version.'
  # Tags intentionally support stable X.Y.Z only. Ignore Flutter's +build metadata.
  local semver=${version%%+*}
  [[ "$semver" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || \
    fail 'pubspec.yaml version must be stable semantic version X.Y.Z, optionally followed by +build.'
  printf '%s\n' "$semver"
}

normalize_sha() {
  local value=$1 label=$2
  [[ "$value" =~ ^[[:xdigit:]]{40}$ ]] || fail "$label must be a full 40-character commit SHA."
  printf '%s' "$value" | tr '[:upper:]' '[:lower:]'
}

validate_build_number() {
  local value=$1
  [[ "$value" =~ ^[0-9]+$ ]] || fail 'CI native build number must be a positive decimal integer.'
  # Android versionCode has a bounded positive range; length check avoids shell overflow.
  ((${#value} <= 10)) || fail 'CI native build number is outside the Android versionCode range.'
  local number=$((10#$value))
  ((number > 0 && number <= 2100000000)) || \
    fail 'CI native build number must be between 1 and 2100000000.'
  printf '%s\n' "$number"
}

write_json() {
  local version=$1 sha=$2 output=${3-}
  if [[ -n "$output" ]]; then
    # Metadata contains only validated public release identifiers.
    printf '{"version":"%s","commit_sha":"%s"}\n' "$version" "$sha" > "$output"
  else
    printf '{"version":"%s","commit_sha":"%s"}\n' "$version" "$sha"
  fi
}

command=${1-}
[[ -n "$command" ]] || usage
shift

case "$command" in
  version)
    pubspec='pubspec.yaml'
    while (($#)); do
      case "$1" in
        --pubspec) (($# >= 2)) || usage; pubspec=$2; shift 2 ;;
        *) usage ;;
      esac
    done
    read_semver "$pubspec"
    ;;
  validate-release)
    tag='' tag_sha='' sha='' build_number='' pubspec='pubspec.yaml'
    while (($#)); do
      case "$1" in
        --tag) (($# >= 2)) || usage; tag=$2; shift 2 ;;
        --tag-sha) (($# >= 2)) || usage; tag_sha=$2; shift 2 ;;
        --sha) (($# >= 2)) || usage; sha=$2; shift 2 ;;
        --build-number) (($# >= 2)) || usage; build_number=$2; shift 2 ;;
        --pubspec) (($# >= 2)) || usage; pubspec=$2; shift 2 ;;
        *) usage ;;
      esac
    done
    [[ -n "$tag" && -n "$tag_sha" && -n "$sha" && -n "$build_number" ]] || usage
    version=$(read_semver "$pubspec")
    [[ "$tag" == "v$version" ]] || fail 'release tag does not match pubspec.yaml semantic version.'
    normalized_tag_sha=$(normalize_sha "$tag_sha" 'tag target SHA')
    normalized_sha=$(normalize_sha "$sha" 'selected source SHA')
    [[ "$normalized_tag_sha" == "$normalized_sha" ]] || \
      fail 'release tag target SHA does not match selected source SHA.'
    normalized_build=$(validate_build_number "$build_number")
    printf '{"version":"%s","commit_sha":"%s","native_build_number":%s}\n' \
      "$version" "$normalized_sha" "$normalized_build"
    ;;
  web-metadata)
    sha='' pubspec='pubspec.yaml' output=''
    while (($#)); do
      case "$1" in
        --sha) (($# >= 2)) || usage; sha=$2; shift 2 ;;
        --pubspec) (($# >= 2)) || usage; pubspec=$2; shift 2 ;;
        --output) (($# >= 2)) || usage; output=$2; shift 2 ;;
        *) usage ;;
      esac
    done
    [[ -n "$sha" ]] || usage
    version=$(read_semver "$pubspec")
    normalized_sha=$(normalize_sha "$sha" 'source SHA')
    write_json "$version" "$normalized_sha" "$output"
    ;;
  signing-mode)
    store_file=${ORG_GRADLE_PROJECT_androidReleaseStoreFile-}
    store_password=${ORG_GRADLE_PROJECT_androidReleaseStorePassword-}
    key_alias=${ORG_GRADLE_PROJECT_androidReleaseKeyAlias-}
    key_password=${ORG_GRADLE_PROJECT_androidReleaseKeyPassword-}
    values=0
    for value in "$store_file" "$store_password" "$key_alias" "$key_password"; do
      [[ "$value" =~ [^[:space:]] ]] && ((values += 1))
    done
    if ((values == 0)); then
      printf 'unsigned\n'
    elif ((values != 4)); then
      fail 'Android release signing requires all four explicit trusted CI properties.'
    elif [[ ! -f "$store_file" ]]; then
      fail 'Android release signing keystore file is missing.'
    else
      printf 'signed\n'
    fi
    ;;
  *) usage ;;
esac
