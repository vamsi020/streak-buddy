# CI and release contracts

This document freezes the shared metadata and trust contracts for the GitHub Actions implementation. Workflows must consume these interfaces rather than derive their own versions, provenance, or signing behavior.

## Release identity and validation

| Value | Frozen contract |
| --- | --- |
| Release tag | Stable `vX.Y.Z`; it must match the stable semantic part of `pubspec.yaml` `version:`. Pre-release tags are not accepted. The pubspec `+build` suffix is not the release version. |
| Source provenance | A full 40-character Git commit SHA. The SHA resolved from the immutable tag and the checked-out/selected source SHA must match exactly before credentials or release actions are used. |
| Native build number | A positive decimal CI input sourced from `GITHUB_RUN_NUMBER` in the single `release-platforms` workflow. Android and iOS use this same number. Do not substitute pubspec's placeholder `+build` or `run_attempt`; reruns keep the same number. Store duplicate prevention is not implemented and must be designed and verified before enabling real uploads. Android's supported range is 1–2,100,000,000. |
| Web metadata | JSON object `{"version":"X.Y.Z","commit_sha":"<40-char SHA>"}` stored with the versioned web artifact. It is provenance metadata, not a production deployment instruction. |
| Backend promotion | The requested commit SHA must equal the immutable SHA with successful CI and successful staging deployment evidence. A branch name or a different commit cannot inherit that evidence. Production uses the same SHA, behind `supabase-production` approval. |

`scripts/ci/release-contract.sh` is the canonical local/CI interface:

```bash
scripts/ci/release-contract.sh version
scripts/ci/release-contract.sh validate-release \
  --tag "$GITHUB_REF_NAME" --tag-sha "$RESOLVED_TAG_SHA" \
  --sha "$GITHUB_SHA" --build-number "$GITHUB_RUN_NUMBER"
scripts/ci/release-contract.sh web-metadata --sha "$GITHUB_SHA" \
  --output web-release-metadata.json
bash scripts/ci/test-release-contract.sh
bash scripts/ci/test-release-workflows.sh
```

`version` prints the validated semantic `X.Y.Z` version from `pubspec.yaml`. `validate-release` reads `pubspec.yaml` by default, verifies the tag/version/SHA tuple and build number, and prints only validated public metadata. `web-metadata` emits (or writes) the two web provenance fields. Validation errors are static and never reproduce the rejected value. These helpers validate input consistency; workflow jobs remain responsible for resolving the tag to its actual commit and checking backend deployment evidence.

Shared Flutter/Dart/Xcode toolchain setup and version reading live in the local composite action `.github/actions/setup-flutter/action.yml`, reused across `ci.yml` and `release-platforms.yml`. Remote Supabase migration and Edge Function deployment logic lives in `scripts/ci/deploy-supabase.sh`, reused across staging and production deploy workflows.

## Required checks and trust boundaries

Maintainers must verify the default-branch ruleset requires at least one approving review from someone other than the PR author and these stable check names. At the most recent reported API verification, the active ruleset required one review and all three checks from GitHub Actions (integration ID `15368`). These settings can change externally; workflow YAML cannot enforce or verify them:

- `CI / client` — Flutter validation and unsigned Android/iOS plus web builds when a PR changes client, platform, dependency, asset, test, or shared build-contract paths. Backend/workflow/docs-only PRs deterministically skip these expensive jobs and still require backend and security checks. Pushes to `main` always run the full client builds to establish exact-commit evidence.
- `CI / backend` — disposable local Supabase, SQL/RLS, Deno and local integration checks.
- `CI / security` — secret, dependency and workflow/action security checks.

PR jobs (including fork PRs) have read-only repository access, no signing/store/deployment credentials, no remote Supabase side effects and no `pull_request_target` execution of PR code. A release upload or backend deployment is never a PR side effect. Deployment jobs check successful evidence for the exact SHA before remote mutation.

## Backend CI: disposable local Supabase

`CI / backend` runs on pull requests and pushes to `main`. It uses the read-only checkout token, declares no GitHub Environment, and receives no PR secrets or hosted-project credentials. Deno `2.9.10` and Supabase CLI `3.8.0` are pinned in `.github/workflows/ci.yml`; their setup actions are pinned to immutable commit SHAs.

The job runs `scripts/ci/run-local-supabase-ci.sh` on a fresh GitHub-hosted runner with a **slim local service profile**. Supabase still starts locally inside the runner; it does not connect to a developer workstation or hosted project. The CLI excludes Realtime, Storage API, Imgproxy, Postgres Meta, Studio, Logflare, Vector, and Supavisor, while retaining Postgres, PostgREST, Auth, Kong/API routing, Mailpit, and Edge Functions required by the SQL/RLS and E2E checks. Its order is intentional:

1. Start only the required local Supabase services and run `supabase db reset --local --no-seed` so only committed migrations are applied.
2. Run `./supabase/tests/run.sh` against `127.0.0.1:54322`, followed by `deno test --allow-read supabase/functions/`.
3. Verify the CLI-reported API, database, and Mailpit endpoints are loopback addresses before running the demo-only `scripts/seed-local-demo.sql` against local Postgres.
4. Serve local Edge Functions and wait up to 120 seconds for `bind-device-identity` to return the function's JSON `invalid_token` response to a local anonymous JWT. This response proves the request reached the Edge Function handler rather than being rejected early by the gateway. Then run `./scripts/run-local-e2e.sh`.
5. Stop the Edge Functions process group and local Supabase stack on normal exit, failures, and signals. Each stack-stop attempt is bounded to 120 seconds; if helper cleanup fails, the unique runner-temporary marker remains for the workflow's bounded unconditional retry. The marker is content-checked so cleanup only retries the current run's stack. Startup, migration reset, SQL, Deno, seed, Edge readiness, E2E, and cleanup all have bounds.

Startup/function-server output is withheld because the local CLI can print generated credentials. Ambient `SUPABASE_*` variables are removed before any CLI/test process, and the runner verifies that `psql`, `curl`, `setsid`, and `timeout` exist before lifecycle work. SQL/Deno/E2E results are still visible. No `supabase link`, remote database reset, deployment action, protected environment, or deployment secret is used. Do not run this lifecycle helper against a developer's existing stack: its cleanup intentionally stops the local project on that runner. To test its failure and cancellation handling without Docker or Supabase state, run `scripts/ci/test-local-supabase-ci.sh`; it uses fake commands in a temporary directory.

Release-version runs Release Please with the built-in, write-capable `GITHUB_TOKEN` (`contents`, `issues`, and `pull-requests` write; repository metadata read is implicit, not a workflow permissions key), passed only to that pinned action. No GitHub App is used. Retain `release-automation` as an external main-ref and reviewer admission boundary; it does not scope the token's repository permissions. At the most recent reported API verification, it required reviewer `vamsi020` and had a custom `main` branch policy, with administrator bypass enabled and reviewer self-approval allowed (`prevent_self_review=false`). Thus the environment reviewer may approve their own deployment and administrators can bypass the environment protection. This is separate from the `main` PR rule requiring approval from someone other than the PR author. Maintainers must verify these external settings before use because they can change. A same-repository PR can edit workflow YAML, so configure environment restrictions externally rather than relying on workflow conditions.

Maintainers must verify **Settings → Actions → General → Workflow permissions → Allow GitHub Actions to create and approve pull requests** is enabled. At the most recent reported API verification, it was enabled and default Actions permissions were read-only. For a `GITHUB_TOKEN`-created PR, GitHub places `opened`, `synchronize`, and `reopened` workflow runs in an approval-required state; an authorized user with write access may approve them. This is GitHub behavior, not workflow-enforced branch protection. Verify the checks and independent review above before merging the generated release PR. GitHub does not trigger downstream workflows from token-created push/tag events: manually dispatch the platform workflow for the resulting tag as described below. See [GitHub's event-triggering exceptions](https://raw.githubusercontent.com/github/docs/main/data/reusables/actions/actions-do-not-trigger-workflows.md).

Protected GitHub Environments and credential roles:

| Environment | Credential role |
| --- | --- |
| `release-automation` | No App credentials; the release-version job retains this environment for the required external `main` ref restriction and authorized reviewer admission. Its `GITHUB_TOKEN` is a repository credential. |
| `supabase-staging` | Staging-only Supabase access token and database password; project reference identifies the staging project. Restrict to the default branch. |
| `supabase-production` | Production-only Supabase access token and database password; project reference identifies production. Required reviewers and protected ref restrictions are mandatory. |
| `mobile-internal` | Android keystore/password/alias and Google Play service-account credentials; Apple distribution signing material/profile and App Store Connect API credentials. Restrict to protected `vX.Y.Z` tags and require an authorized reviewer before provisioning credentials. The current stubs cannot submit. |

Values belong only in the matching protected environment and are provisioned by maintainers outside this repository. Do not copy any of these values into repository/organization-wide Actions secrets; maintainers must configure each environment's protected-ref rules to reject PR-authored workflows before secret access and account for any permitted bypass. `SUPABASE_URL` and `SUPABASE_ANON_KEY` are public client configuration, not service credentials; do not put production values/private data into web builds or previews. No workflow may expose service-role keys, database passwords, signing keys or store credentials to PR code.

## Android release signing

`android/app/build.gradle.kts` keeps local/debug build behavior independent of CI secrets. Android release output is unsigned when no release properties are supplied. Signing is enabled only when all four Gradle properties are present, non-empty and the keystore file exists:

- `androidReleaseStoreFile`
- `androidReleaseStorePassword`
- `androidReleaseKeyAlias`
- `androidReleaseKeyPassword`

In CI, Gradle maps `ORG_GRADLE_PROJECT_androidReleaseStoreFile`, `ORG_GRADLE_PROJECT_androidReleaseStorePassword`, `ORG_GRADLE_PROJECT_androidReleaseKeyAlias` and `ORG_GRADLE_PROJECT_androidReleaseKeyPassword` to these properties. Partial or invalid signing configuration fails without printing values. Trusted release jobs must materialize the keystore in a temporary runner path, disable shell tracing while handling secrets, and supply these inputs only in `mobile-internal`. Never use the debug keystore for release, commit a key, or cache/artifact signing material. Unsigned CI packages are diagnostics, not store-ready artifacts.

## Dependency and secret scanning

- **Secret scanning:** `scripts/ci/scan-git-history-secrets.sh` runs Gitleaks across the event commit range (PR base..merge or push before..after, or full reachable history on branch creation) with `--redact`. Reviewed non-secret test fixtures and key-name constants are allowlisted in `.gitleaks.toml`.
- **Vulnerability scanning:** OSV-Scanner checks `pubspec.lock` via `scripts/ci/summarize-osv-report.py`, failing when CVSS >= 7.0 or explicit advisory severity is `HIGH`/`CRITICAL`. Lower-severity and unscored findings stay visible in the job summary.
- **Trivy, zizmor, and actionlint:** Trivy scans repository secrets and `HIGH`/`CRITICAL` lockfile vulnerabilities, `zizmor` runs online workflow security audits with a read-only token, and `actionlint` lints `.github/workflows/*.yml`.
- **Gradle wrapper:** `android/gradle/wrapper/gradle-wrapper.properties` pins `distributionSha256Sum`, and `.github/dependabot.yml` monitors Pub, Gradle, and GitHub Actions updates.
- **Dependabot iOS capacity override:** Dependabot-authored PRs skip the GitHub-hosted macOS `ios-build` job before requesting a runner, because a version-only PR must not be left indefinitely queued by shared capacity. The aggregate client gate accepts only the deterministic `skipped` state for that bot actor; `failure`, `cancelled`, and other outcomes still fail. Human-authored PRs and `main` continue to require the unsigned iOS build.

## Workflows and release flow

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| `.github/workflows/ci.yml` | PRs & pushes to `main` | `CI / client` (Flutter codegen/analyze/test, unsigned AAB, no-codesign iOS, offline web), `CI / backend` (slim runner-local Supabase + SQL/RLS + Deno + E2E), `CI / security` (Gitleaks, Trivy, OSV on `pubspec.lock`, `zizmor`, `actionlint`). |
| `.github/workflows/release-version.yml` | Pushes to `main` | Runs Release Please with `GITHUB_TOKEN` in `release-automation` to open/update one reviewed release PR (`pubspec.yaml` + `CHANGELOG.md`). Merging the release PR leads to a `vX.Y.Z` tag and GitHub Release. |
| `.github/workflows/deploy-backend-staging.yml` | Successful `CI` push on `main` or manual `main` run | Serialized deploy of migrations and Edge Functions to `supabase-staging`; both paths verify successful CI for the exact immutable `main` commit. |
| `.github/workflows/deploy-backend-production.yml` | Manual `workflow_dispatch` | Verifies exact 40-char SHA passed `main` CI and staging deploy (`workflow_run` or `workflow_dispatch`), pauses for `supabase-production` approval, then deploys migrations and Edge Functions via `scripts/ci/deploy-supabase.sh`. |
| `.github/workflows/release-platforms.yml` | Push tag `v*.*.*` or manual dispatch | Rejects non-tag refs before checkout, then validates the stable tag/pubspec/SHA/build-number tuple and builds the offline web release artifact. Android and iOS are gated by `ENABLE_MOBILE_STORE_UPLOADS=true` and remain fail-closed stubs, even with credentials. |

### Dispatch a platform release

The workflow must exist on the default branch before manual dispatch. GitHub documents CLI/API branch or tag dispatch after the workflow has run at least once. If tag dispatch needs first-use registration/discovery, an eligible `main` dispatch can bootstrap/test it: the tag guard fails before checkout, environment admission or production mutation. An empty `gh run list --workflow release-platforms.yml` alone does not prove registration or lack of it; inspect workflow state and prior run/discovery evidence separately.

After bootstrap, dispatch the exact existing stable tag (do not assume the UI offers tag selection):

```bash
gh workflow run release-platforms.yml --ref v1.2.3
```

GitHub may accept a branch or SHA as a dispatch ref; anything not classified as a tag fails before checkout. GitHub may reject nonexistent or malformed refs before the workflow runs. The validation job checks out `github.ref` without persisted credentials, compares the resolved commit with `github.sha`, and checks the stable tag, pubspec and shared run number before any platform job. Push-tag behavior remains available for qualifying tag pushes, but not for tags created by `GITHUB_TOKEN`.

Android/iOS stubs reference and verify environment credentials if enabled; Android can build a signed AAB, but both paths end in failure without any store submission. Do not enable real store uploads until provider-specific idempotency is designed and verified. Duplicate provider submissions and duplicate GitHub Releases are not prevented by this change. Web is artifact-only, with no identical-binary or deterministic-rebuild guarantee.

## Backend runner note

GitHub's `ubuntu-latest` runner already includes Docker. `CI / backend` uses it to run a disposable, slim local Supabase stack (Postgres, PostgREST, Auth, Kong, Mailpit, Edge Functions) inside that ephemeral VM — no hosted Supabase project and no Docker/Podman setup on developer machines is needed.

## Temporary material and cleanup

Any downloaded/decode-to-disk signing asset or temporary keychain/profile exists only on its trusted ephemeral runner, with restrictive permissions. Cleanup runs on success, failure and cancellation (workflow `always()`/shell trap); secrets are masked and never printed, cached, summarized or uploaded as artifacts. Deploy jobs use only environment-scoped credentials and must not persist credentials in the workspace. CI artifacts contain public version/SHA/platform metadata only. Remote deployment is serialized per environment and must not be cancelled after migration mutation begins.

## Maintainer provisioning checklist (external)

Before production use, maintainers must verify and, if necessary, configure these GitHub settings outside the repository. Workflow YAML cannot detect missing environment protections; do not treat environment declarations as proof they are active. Settings can change externally; the last verified `release-automation` policy allows reviewer self-approval and administrator bypass, unlike the independent PR approval requirement.

1. Keep default Actions permissions read-only and enable **Allow GitHub Actions to create and approve pull requests** in Actions general workflow permissions.
2. Protect `main` with at least one approving review from someone other than the PR author and the `CI / client`, `CI / backend`, and `CI / security` checks from GitHub Actions.
3. Configure four protected GitHub Environments with **environment-scoped secrets only** (never repo/org-wide):
   - `release-automation` — restricted to protected `main`, required reviewer; no App credentials. Verify the branch policy, reviewer, self-approval and administrator bypass settings before use.
   - `supabase-staging` (`SUPABASE_PROJECT_REF` var, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`) — restricted to `main`.
   - `supabase-production` (`SUPABASE_PROJECT_REF` var, `SUPABASE_ACCESS_TOKEN`, `SUPABASE_DB_PASSWORD`) — restricted to `main`, required reviewer.
   - `mobile-internal` (Android keystore/passwords/alias, Google Play JSON; iOS cert/profile/ASC key) — protected `vX.Y.Z` tag refs and required reviewer are mandatory before credentials or store work. These external protections must be configured; the workflow does not provide or verify them.
4. Keep web build/artifact/isolated-preview only — not a production security boundary or production deployment target.
