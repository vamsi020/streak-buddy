# CI and release contracts

This document freezes the shared metadata and trust contracts for the GitHub Actions implementation. Workflows must consume these interfaces rather than derive their own versions, provenance, or signing behavior.

## Release identity and validation

| Value | Frozen contract |
| --- | --- |
| Release tag | Stable `vX.Y.Z`; it must match the stable semantic part of `pubspec.yaml` `version:`. Pre-release tags are not accepted. The pubspec `+build` suffix is not the release version. |
| Source provenance | A full 40-character Git commit SHA. The SHA resolved from the immutable tag and the checked-out/selected source SHA must match exactly before credentials or release actions are used. |
| Native build number | A positive decimal CI input sourced from `GITHUB_RUN_NUMBER` in the single `release-platforms` workflow. Android and iOS use this same number. Do not substitute pubspec's placeholder `+build` or `run_attempt`; reruns keep the same number and duplicate store uploads must fail safely. Android's supported range is 1–2,100,000,000. |
| Web metadata | JSON object `{"version":"X.Y.Z","commit_sha":"<40-char SHA>"}` stored with the versioned web artifact. It is provenance metadata, not a production deployment instruction. |
| Backend promotion | The requested commit SHA must equal the immutable SHA with successful CI and successful staging deployment evidence. A branch name or a different commit cannot inherit that evidence. Production uses the same SHA, behind `supabase-production` approval. |

`scripts/ci/release-contract.sh` is the canonical local/CI interface:

```bash
scripts/ci/release-contract.sh validate-release \
  --tag "$GITHUB_REF_NAME" --tag-sha "$RESOLVED_TAG_SHA" \
  --sha "$GITHUB_SHA" --build-number "$GITHUB_RUN_NUMBER"
scripts/ci/release-contract.sh web-metadata --sha "$GITHUB_SHA" \
  --output web-release-metadata.json
bash scripts/ci/test-release-contract.sh
```

`validate-release` reads `pubspec.yaml` by default, verifies the tag/version/SHA tuple and build number, and prints only validated public metadata. `web-metadata` emits (or writes) the two web provenance fields. Validation errors are static and never reproduce the rejected value. These helpers validate input consistency; workflow jobs remain responsible for resolving the tag to its actual commit and checking backend deployment evidence.

## Required checks and trust boundaries

The protected default branch requires these stable check names:

- `CI / client` — Flutter validation and unsigned Android/iOS plus web builds.
- `CI / backend` — disposable local Supabase, SQL/RLS, Deno and local integration checks.
- `CI / security` — secret, dependency and workflow/action security checks.

PR jobs (including fork PRs) have read-only repository access, no signing/store/deployment credentials, no remote Supabase side effects and no `pull_request_target` execution of PR code. A release upload or backend deployment is never a PR side effect. Deployment jobs check successful evidence for the exact SHA before remote mutation.

Release-version automation must create/update its reviewed PR and create the generated tag using a short-lived GitHub App installation token, not the built-in `GITHUB_TOKEN`: events authored with `GITHUB_TOKEN` do not start the subsequent PR-check or tag-release workflows. Install the dedicated app only on this repository with `contents: write` (version/release files and tag creation), `issues: write` (release PR labels/metadata), and `pull_requests: write` (open/update the release PR); repository metadata read is the only other required permission. Keep the App ID and private key as Actions secrets (`RELEASE_APP_ID`, `RELEASE_APP_PRIVATE_KEY`) available only to the trusted default-branch release-version job. Mint the installation token just in time and pass it only to the PR/tag operation; never persist or log the private key or token. Other workflows retain their own least-privilege `GITHUB_TOKEN` permissions.

Protected GitHub Environments and credential roles:

| Environment | Credential role |
| --- | --- |
| `supabase-staging` | Staging-only Supabase access token and database password; project reference identifies the staging project. |
| `supabase-production` | Production-only Supabase access token and database password; project reference identifies production. Required reviewers and protected ref restrictions are mandatory. |
| `mobile-internal` | Android keystore/password/alias and Google Play service-account credentials; Apple distribution signing material/profile and App Store Connect API credentials. Trusted release-tag jobs only; uploads are limited to Play internal and TestFlight. |

Values belong only in the matching protected environment and are provisioned by maintainers outside this repository. `SUPABASE_URL` and `SUPABASE_ANON_KEY` are public client configuration, not service credentials; do not put production values/private data into web builds or previews. No workflow may expose service-role keys, database passwords, signing keys or store credentials to PR code.

## Android release signing

`android/app/build.gradle.kts` keeps local/debug build behavior independent of CI secrets. Android release output is unsigned when no release properties are supplied. Signing is enabled only when all four Gradle properties are present, non-empty and the keystore file exists:

- `androidReleaseStoreFile`
- `androidReleaseStorePassword`
- `androidReleaseKeyAlias`
- `androidReleaseKeyPassword`

In CI, Gradle maps `ORG_GRADLE_PROJECT_androidReleaseStoreFile`, `ORG_GRADLE_PROJECT_androidReleaseStorePassword`, `ORG_GRADLE_PROJECT_androidReleaseKeyAlias` and `ORG_GRADLE_PROJECT_androidReleaseKeyPassword` to these properties. Partial or invalid signing configuration fails without printing values. Trusted release jobs must materialize the keystore in a temporary runner path, disable shell tracing while handling secrets, and supply these inputs only in `mobile-internal`. Never use the debug keystore for release, commit a key, or cache/artifact signing material. Unsigned CI packages are diagnostics, not store-ready artifacts.

## Temporary material and cleanup

Any downloaded/decode-to-disk signing asset or temporary keychain/profile exists only on its trusted ephemeral runner, with restrictive permissions. Cleanup runs on success, failure and cancellation (workflow `always()`/shell trap); secrets are masked and never printed, cached, summarized or uploaded as artifacts. Deploy jobs use only environment-scoped credentials and must not persist credentials in the workspace. CI artifacts contain public version/SHA/platform metadata only. Remote deployment is serialized per environment and must not be cancelled after migration mutation begins.

This contract does not create workflows, provision GitHub protections/secrets, deploy remotely or upload store artifacts. Web remains build/artifact/isolated-preview only, not a production security boundary or production deployment target.
