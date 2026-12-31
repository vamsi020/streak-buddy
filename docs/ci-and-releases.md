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

Release-version automation must create/update its reviewed PR and create the generated tag using a short-lived GitHub App installation token, not the built-in `GITHUB_TOKEN`: events authored with `GITHUB_TOKEN` do not start the subsequent PR-check or tag-release workflows. Install the dedicated app only on this repository with `contents: write` (version/release files and tag creation), `issues: write` (release PR labels/metadata), and `pull_requests: write` (open/update the release PR); repository metadata read is the only other required permission. Store `RELEASE_APP_ID` and `RELEASE_APP_PRIVATE_KEY` only in the `release-automation` GitHub Environment—not repository or organization secrets. The release-version job must declare that environment; restrict it to the protected default branch and require an authorized reviewer before the job gets the App key. A same-repository PR may edit workflow YAML, so environment ref restrictions—not the workflow's lack of a current secret reference—are the enforcement boundary. Mint the installation token just in time and pass it only to the PR/tag operation; never persist or log the private key or token. Other workflows retain their own least-privilege `GITHUB_TOKEN` permissions.

Protected GitHub Environments and credential roles:

| Environment | Credential role |
| --- | --- |
| `release-automation` | GitHub App ID/private key used only by the default-branch release-version job; protected-ref restriction to `main` and authorized reviewer required. |
| `supabase-staging` | Staging-only Supabase access token and database password; project reference identifies the staging project. Restrict to the default branch. |
| `supabase-production` | Production-only Supabase access token and database password; project reference identifies production. Required reviewers and protected ref restrictions are mandatory. |
| `mobile-internal` | Android keystore/password/alias and Google Play service-account credentials; Apple distribution signing material/profile and App Store Connect API credentials. Restrict to protected `vX.Y.Z` tags and require an authorized reviewer; uploads are limited to Play internal and TestFlight. |

Values belong only in the matching protected environment and are provisioned by maintainers outside this repository. Do not copy any of these values into repository/organization-wide Actions secrets; a PR-authored workflow that requests one of these environments must be rejected by that environment's protected-ref rules before secret access. `SUPABASE_URL` and `SUPABASE_ANON_KEY` are public client configuration, not service credentials; do not put production values/private data into web builds or previews. No workflow may expose service-role keys, database passwords, signing keys or store credentials to PR code.

## Android release signing

`android/app/build.gradle.kts` keeps local/debug build behavior independent of CI secrets. Android release output is unsigned when no release properties are supplied. Signing is enabled only when all four Gradle properties are present, non-empty and the keystore file exists:

- `androidReleaseStoreFile`
- `androidReleaseStorePassword`
- `androidReleaseKeyAlias`
- `androidReleaseKeyPassword`

In CI, Gradle maps `ORG_GRADLE_PROJECT_androidReleaseStoreFile`, `ORG_GRADLE_PROJECT_androidReleaseStorePassword`, `ORG_GRADLE_PROJECT_androidReleaseKeyAlias` and `ORG_GRADLE_PROJECT_androidReleaseKeyPassword` to these properties. Partial or invalid signing configuration fails without printing values. Trusted release jobs must materialize the keystore in a temporary runner path, disable shell tracing while handling secrets, and supply these inputs only in `mobile-internal`. Never use the debug keystore for release, commit a key, or cache/artifact signing material. Unsigned CI packages are diagnostics, not store-ready artifacts.

## Gradle dependency and distribution verification

`android/app/gradle.lockfile` locks resolved Android dependencies, while `android/gradle/verification-metadata.xml` records SHA-256 verification metadata for Gradle plugins and artifacts. The Android lint/UTP declarations and plugin build scripts can request older versions that Gradle substitutes before resolution; the generated checksum catalog may contain those rejected requests even though the resolved graph contains only the patched versions. Regenerate and normalize reviewed metadata only after the floor task has emitted a successful resolved-version proof:

The security floor policy accepts stable versions only: numeric dotted versions for Bouncy Castle, jose4j and JDOM; numeric dotted `-jre` versions for Guava; and `x.y.z.Final` versions for Netty. Any qualifier or unrecognized spelling (including `-RC`, `-SNAPSHOT`, alpha/beta, and unknown suffixes) is replaced with that module's stable floor during dependency resolution. A versionless request for a floored module/group fails closed rather than bypassing the floor. Verification rejects a selected non-stable version, and metadata normalization removes non-stable checksum entries only after the resolution proof verifies stable selected versions. Numeric comparison preserves stable patched-floor and newer stable releases; malformed proof versions abort normalization.

```bash
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle-streak-buddy}"
scripts/ci/install-gradle-security-init.sh
cd android
./gradlew --no-daemon --write-verification-metadata sha256 \
  :app:bundleRelease :app:verifySecurityDependencyFloors
cd ..
python3 scripts/ci/prune-unresolved-gradle-security-checksums.py \
  android/gradle/verification-metadata.xml \
  build/reports/security-dependency-floors.tsv
cd android
./gradlew --no-daemon :app:bundleRelease :app:verifySecurityDependencyFloors
```

The v2 cleanup proof records explicit coverage for Android lint/UTP/buildscript configurations and the Flutter included build; it includes every selected Netty module/version found in Android's scanned configurations and a count checked by the normalizer. The included-build verifier checks its project and buildscript configurations for every selected Netty module. The cleanup script requires this complete coverage proof, confirms patched components remain present, and removes below-floor or non-stable Netty checksum entries only when the module is enumerated in the proof. A Netty module absent from the proof is unproven and its checksum entries are preserved. Other floored modules retain the existing required-module proof contract. Malformed, incomplete, duplicate, or non-stable proof entries fail closed. The post-cleanup release build and floor task run with dependency verification enabled; they fail if a removed checksum is actually needed. Repeat the write-and-normalize steps and compare `android/gradle/verification-metadata.xml` byte-for-byte before accepting metadata changes. The OSV summarizer is not configured to ignore metadata matches and still fails for any HIGH/CRITICAL advisory in the resulting metadata or either lockfile. The Gradle 9.5.0 wrapper pins its distribution with `distributionSha256Sum` in `android/gradle/wrapper/gradle-wrapper.properties`. Dependabot's Gradle updates monitor the wrapper and Android build inputs; the wrapper checksum verifies the downloaded Gradle distribution itself, while verification metadata checks plugin and artifact contents. Review checksum/metadata changes together with dependency updates.

OSV scans `pubspec.lock`, `android/app/gradle.lockfile`, and every package/version in `android/gradle/verification-metadata.xml`. Verification metadata is a checksum catalog, not a resolved-version lock, but its findings are not suppressed: any HIGH/CRITICAL advisory (CVSS >= 7.0 or upstream HIGH/CRITICAL severity) in any scanned input fails the gate, including checksum-catalog-only matches. All lower-severity findings remain visible in the summary for triage. The scanner must report nonempty inventories for all three inputs, and missing, malformed, or errored coverage fails closed.

Android's Gradle resolution floors cover lint and UTP configurations across Android subprojects, their buildscript classpaths, and Flutter's separately included Gradle plugin build. A local Maven POM routes the Android Gradle Plugin IDs used by this app and its Flutter plugins through one patched dependency graph; the init script enforces the same floors on Gradle project and buildscript configurations. Before invoking Gradle directly or through Flutter (which launches Gradle itself), install the repository init script into the active Gradle user home; the CI client-build job does this before verification and AAB packaging:

```bash
export GRADLE_USER_HOME="${GRADLE_USER_HOME:-$HOME/.gradle-streak-buddy}"
scripts/ci/install-gradle-security-init.sh
cd android
./gradlew --no-daemon :app:verifySecurityDependencyFloors
./gradlew --no-daemon :app:bundleRelease
```

The verified minimums are Guava `33.7.2-jre`, Netty `4.1.137.Final`, Bouncy Castle `1.85`, jose4j `0.9.6`, and JDOM `2.0.6.1`. `:app:verifySecurityDependencyFloors` checks all lint/UTP configurations, buildscript classpaths, and the Flutter included-build dependency configurations before writing the proof consumed by metadata normalization. The app's strict Gradle lock and dependency-verification checks remain enabled. `android/gradle.properties` aligns the Flutter included build's AGP input with the app's pinned AGP version.

## Temporary material and cleanup

Any downloaded/decode-to-disk signing asset or temporary keychain/profile exists only on its trusted ephemeral runner, with restrictive permissions. Cleanup runs on success, failure and cancellation (workflow `always()`/shell trap); secrets are masked and never printed, cached, summarized or uploaded as artifacts. Deploy jobs use only environment-scoped credentials and must not persist credentials in the workspace. CI artifacts contain public version/SHA/platform metadata only. Remote deployment is serialized per environment and must not be cancelled after migration mutation begins.

This contract does not create workflows, provision GitHub protections/secrets, deploy remotely or upload store artifacts. Web remains build/artifact/isolated-preview only, not a production security boundary or production deployment target.
