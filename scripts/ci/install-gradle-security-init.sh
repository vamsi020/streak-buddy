#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
gradle_user_home="${GRADLE_USER_HOME:-${HOME:?HOME must be set}/.gradle}"
init_dir="$gradle_user_home/init.d"
mkdir -p "$init_dir"
install -m 0644 "$repo_root/scripts/ci/gradle-security.init.gradle" \
  "$init_dir/streak-buddy-security.gradle"
printf 'Installed composite Gradle security floors into %s\n' "$init_dir/streak-buddy-security.gradle"
