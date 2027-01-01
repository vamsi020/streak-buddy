#!/usr/bin/env bash
# Enforce the client job matrix without treating arbitrary cancellation as a
# macOS runner-capacity waiver.
set -euo pipefail

android_web_result="${ANDROID_WEB_RESULT:-}"
ios_result="${IOS_RESULT:-}"
is_dependabot_pr="${IS_DEPENDABOT_PR:-false}"
client_changed="${CLIENT_CHANGED:-true}"

# Backend/workflow/docs-only pull requests do not need full platform builds.
if [[ "$client_changed" == false ]]; then
  [[ "$android_web_result" == skipped && "$ios_result" == skipped ]] || {
    echo 'Client jobs must be skipped when no client paths changed.' >&2
    exit 1
  }
  exit 0
fi

[[ "$android_web_result" == success ]] || {
  echo "Android/web client check did not pass: $android_web_result" >&2
  exit 1
}

if [[ "$ios_result" == success ]]; then
  exit 0
fi

# The workflow deterministically skips ios-build for Dependabot PRs before a
# macOS runner is requested. No other skipped or cancelled result is accepted.
if [[ "$is_dependabot_pr" == true && "$ios_result" == skipped ]]; then
  echo 'iOS check skipped for Dependabot-authored PR; human PR and main checks remain mandatory.'
  exit 0
fi

echo "iOS client check did not pass: $ios_result" >&2
exit 1
