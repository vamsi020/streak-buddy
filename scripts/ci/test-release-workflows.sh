#!/usr/bin/env bash
# Local release workflow contract checks; no GitHub API calls or releases.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo_root"
python3 - <<'PY'
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import textwrap

version = Path('.github/workflows/release-version.yml').read_text()
platforms = Path('.github/workflows/release-platforms.yml').read_text()
docs = Path('docs/ci-and-releases.md').read_text()


def require(condition, message):
    if not condition:
        raise SystemExit('FAIL: ' + message)


def job(text, name):
    match = re.search(r'^  ' + re.escape(name) + r':\n(.*?)(?=^  [\w-]+:\n|\Z)',
                      text, re.M | re.S)
    require(match is not None, f'missing job {name}')
    return match.group(1)


# Write access is job-scoped and the only step is the pinned Release Please action.
release = job(version, 'release-please')
require(re.search(r'^  push:\n    branches:\n      - main$', version, re.M), 'release-version main push')
require(re.search(r'^permissions:\n  contents: read$', version, re.M), 'read-only workflow default')
require(re.search(r'^    permissions:\n      contents: write\n      issues: write\n      pull-requests: write\n      # Repository metadata read is implicit, not a workflow permissions key\.$', release, re.M), 'job permissions and implicit metadata read')
require('    environment: release-automation\n' in release, 'release environment')
require(len(re.findall(r'^      - name:', release, re.M)) == 1, 'only Release Please gets job token')
require('googleapis/release-please-action@27f1e904f8f8f51ba798e71484ab92895a74d0dc' in release, 'pinned Release Please')
require('token: ${{ github.token }}' in release and version.count('github.token') == 1, 'explicit built-in token')
require('create-github-app-token' not in version and 'secrets.' not in version, 'no App or secret references')
require('config-file: .release-please-config.json' in release and 'manifest-file: .release-please-manifest.json' in release, 'release configuration')
config = json.loads(Path('.release-please-config.json').read_text())['packages']['.']
require(config['release-type'] == 'dart' and config['include-v-in-tag'] is True and config['include-component-in-tag'] is False, 'stable dart tag configuration')

require(re.search(r'^  push:\n    tags:\n      - v\*\.\*\.\*\n  workflow_dispatch:\s*$', platforms, re.M), 'push and manual triggers')
validate = job(platforms, 'validate-release')
require(not re.search(r'^    (if|environment|continue-on-error):', validate, re.M), 'unconditional unprivileged validation')
steps = re.findall(r'^      - name: ([^\n]+)\n(.*?)(?=^      - name: |\Z)', validate, re.M | re.S)
require(len(steps) == 3 and steps[0][0] == 'Require a tag ref', 'guard is first validation step')
guard = steps[0][1]
require('REF_TYPE: ${{ github.ref_type }}' in guard and 'shell: bash' in guard, 'guard reads GitHub ref type through env')
require(not re.search(r'^        (if|continue-on-error):', guard, re.M), 'guard cannot be skipped or ignored')
match = re.search(r'^        run: \|\n((?:          .*\n)+)', guard, re.M)
require(match is not None, 'extract guard script')
script = textwrap.dedent(match.group(1))

# Execute the actual YAML guard followed by a stand-in checkout sentinel.
with tempfile.TemporaryDirectory(prefix='release-workflows-') as tmp:
    sentinel = Path(tmp) / 'checkout'
    for ref_type, should_pass in [('tag', True), ('branch', False), ('', False), ('sha', False), ('TAG', False)]:
        sentinel.unlink(missing_ok=True)
        env = dict(os.environ, REF_TYPE=ref_type, CHECKOUT_SENTINEL=str(sentinel))
        result = subprocess.run(['bash', '-e', '-c', script + '\nprintf checkout > "$CHECKOUT_SENTINEL"\n'],
                                env=env, capture_output=True, text=True)
        require((result.returncode == 0) == should_pass and sentinel.exists() == should_pass,
                f'guard/checkout sentinel for ref type {ref_type!r}')

checkout = steps[1][1]
require('actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1' in checkout and
        'ref: ${{ github.ref }}' in checkout and 'persist-credentials: false' in checkout, 'tag checkout')
contract = steps[2][1]
for fragment in ['TAG_NAME: ${{ github.ref_name }}', 'SOURCE_SHA: ${{ github.sha }}',
                 'BUILD_NUMBER: ${{ github.run_number }}', 'tag_sha="$(git rev-parse HEAD)"',
                 'scripts/ci/release-contract.sh validate-release', '--tag "$TAG_NAME"',
                 '--tag-sha "$tag_sha"', '--sha "$SOURCE_SHA"', '--build-number "$BUILD_NUMBER"',
                 'echo "commit_sha=$SOURCE_SHA"']:
    require(fragment in contract, f'validation input/output {fragment}')

for name in ('android', 'ios', 'web'):
    body = job(platforms, name)
    require(re.search(r'^    needs:\n      - validate-release$', body, re.M), f'{name} needs validation')
    require('ref: ${{ needs.validate-release.outputs.commit_sha }}' in body and
            'persist-credentials: false' in body, f'{name} exact SHA checkout')
    if name != 'web':
        require("if: vars.ENABLE_MOBILE_STORE_UPLOADS == 'true'" in body and
                'environment: mobile-internal' in body and 'exit 1' in body,
                f'{name} protected disabled stub')
        require('upload-artifact@' not in body, f'{name} has no store upload action')
for name, marker in [('android', 'Android signed AAB built;'),
                     ('ios', 'iOS signed archive/TestFlight upload requires')]:
    body = job(platforms, name)
    require(marker in body and re.search(r'^          exit 1$', body.split(marker, 1)[1], re.M),
            f'{name} unconditional failure in submission stub')
require('actions/upload-artifact@cf430e030ddbb5b0abf93d22962f4752f3646cd9' in job(platforms, 'web'), 'web artifact only')

for fragment in ['Allow GitHub Actions to create and approve pull requests', 'approval-required',
                 'gh workflow run release-platforms.yml --ref v1.2.3', 'empty `gh run list',
                 'someone other than the PR author', 'administrators can bypass',
                 'settings can change externally', 'idempotency', 'no identical-binary']:
    require(fragment.casefold() in docs.casefold(), f'operational documentation: {fragment}')
# These are external prerequisites, not claims that workflow YAML verifies live settings.
require('Workflow YAML cannot detect missing environment protections' in docs, 'external protection caveat')
print('release workflow contract tests passed')
PY
