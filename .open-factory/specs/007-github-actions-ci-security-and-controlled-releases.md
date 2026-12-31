---
id: 007-github-actions-ci-security-and-controlled-releases
title: GitHub Actions CI, Security, and Controlled Releases
status: in_progress
created: 2026-12-31T08:43:25.567Z
updated: 2026-12-31T12:45:08.688Z
issue: 22
---

# GitHub Actions CI, Security, and Controlled Releases

## Problem

Streak Buddy has a Flutter iOS/Android client and a Supabase backend with a substantial SQL/RLS/RPC surface and Deno Edge Functions, but the repository currently has no GitHub workflows. Developers manually run Flutter checks, local Supabase SQL tests, Deno tests, and local-stack E2E. There is no repeatable validation gate, staging deployment path, or safe route from a verified commit to internal mobile testing.

Manual release work risks client/backend drift, shipping migrations without SQL/RLS tests, building a store artifact from a different commit than its backend, and exposing signing/deployment credentials to untrusted pull-request code. The current Android release configuration signs with the debug key, so it is not safe for store release as-is. iOS can build without codesigning for CI, but release identifiers/signing credentials must be provisioned before store uploads.

## Goals

- Validate Flutter/Dart, generated-code drift, SQL/RLS, Edge Functions, local Supabase integration, dependency/secret hygiene, and Android/iOS/web buildability on PRs.
- Ensure untrusted PR code, including fork PRs, never receives app-signing, store-upload, or Supabase deployment credentials.
- Deploy successful eligible merges to a dedicated Supabase staging project.
- Allow auditable production backend promotion of the exact staging-verified commit behind a protected GitHub Environment approval.
- Calculate a shared semantic version from Conventional Commits through a reviewed release PR, then build Android, iOS and web from one tagged commit in a unified cross-platform release workflow.
- Upload signed mobile builds to Google Play internal testing and TestFlight; create web build/preview artifacts only. Public rollout remains manual and production web deployment is excluded.
- Preserve source/version/test/deployment provenance, serialize remote deployments, and document setup and recovery.

## Non-goals

- Automatic public production store rollout or production backend deploy on every merge/tag.
- Production web deployment or treating Flutter web preview as a production security boundary (README currently says preview only and documents browser secure-storage limitations).
- Provisioning cloud projects, Apple/Google developer accounts, signing assets, repository secrets, GitHub protection settings, or preview-host credentials; authorized maintainers do this outside PR workflows.
- Automated backup/restore orchestration or irreversible database rollback; use forward-fix or approved provider restore.
- Product behavior/schema changes or adding a mandatory runtime dependency.
- Publishing code, issues, or PRs, or running deployments during specification work.

## Data model and storage contract

No application database schema or end-user data changes. Persisted artifacts are workflow/release configuration and provider/GitHub deployment metadata.

Add/update these repository-owned files:

- .github/workflows/ci.yml — PR and default-branch validation, including web build and safe preview behavior.
- .github/workflows/release-version.yml — analyzes Conventional Commits on the default branch and opens/updates a reviewed version/release-notes PR; after that PR is merged, creates the matching Git tag/release.
- .github/workflows/deploy-backend-staging.yml — default-branch staging deployment.
- .github/workflows/deploy-backend-production.yml — manually dispatched protected production promotion.
- .github/workflows/release-platforms.yml — one tagged-release workflow with parallel Android, iOS, and web build jobs; only mobile jobs upload to internal stores.
- .github/dependabot.yml — scheduled supported dependency/action update PRs, subject to repository policy.
- docs/ci-and-releases.md (or established equivalent) — commands, version rules, environment/secret inventory, setup, preview, release, deploy, recovery runbooks.
- android/app/build.gradle.kts and workflow settings as needed: release signing must use explicitly supplied CI signing configuration, never the debug keystore. Local/debug builds work without CI secrets.
- Optional Fastlane configuration for Play internal and TestFlight uploads; no credentials or private keys in repository files.

Pin third-party Actions to immutable commit SHAs with readable version comments; pin Flutter/Dart, Supabase CLI, Deno, Java/Android and Xcode-compatible toolchains. Cache dependency downloads only, never secrets or signed outputs. CI artifacts include commit SHA, shared semantic version/build number and platform, are short-retention diagnostics, and are explicitly not store-ready. Signed release artifacts use documented audit retention and contain no credentials.

Version rules: Conventional Commit history determines the next semantic version (feat = minor, fix = patch, breaking change = major; other types follow documented release-tool configuration). The release PR updates the semantic version in pubspec.yaml and release notes. The merged release PR is the only normal path to automatic tag creation; the release workflow verifies the tag and pubspec semantic version match. A monotonically increasing CI build number is supplied to Android/iOS as native build number. Web metadata uses the shared semantic version and source SHA. Tag reruns must not overwrite an existing store build.

GitHub Environments and inputs to provision (values are never stored in this spec or committed):

- supabase-staging: nonproduction project reference, Supabase access token and database password, scoped to staging.
- supabase-production: production project reference, Supabase access token and database password; required reviewer approval and protected branch/tag restrictions.
- mobile-internal: Android keystore material/password/alias and Google Play service-account credential; Apple App Store Connect API key, issuer/key identifiers, iOS distribution signing material and provisioning profile (or equivalent secure signing service). Available only to trusted release-tag runs.
- Client SUPABASE_URL and SUPABASE_ANON_KEY are public client configuration, not service credentials. The web preview must use offline-only/non-sensitive configuration and no production credentials. Never compile service-role keys, DB passwords, signing keys, or Supabase access tokens into Flutter.
- If a hosted PR-preview provider is used, its deployment token is separately scoped to trusted same-repository preview jobs; fork PRs build an artifact only. Do not expose production data or secrets to previews.

The repository currently has pubspec.yaml version 1.0.0+1. A release PR updates the semantic part (for example 1.1.0+1); CI supplies the actual monotonically increasing native build number so Android/iOS store builds are unique. The release tag (v1.1.0) must match the semantic portion. Web is built at that same release version but is not production-deployed.

## Public contracts and boundaries

### Workflow inventory and triggers

There are five workflow files; the three platform targets share a single release workflow, and Dependabot configuration is not a workflow:

1. PR/default-branch CI: on pull requests targeting the repository default branch and pushes to that branch. No remote deployment, store upload, or secret-requiring signing. Fork PRs use read-only permissions. Never use pull_request_target to execute PR code. Build web on PRs; when preview hosting is configured, publish only a non-sensitive preview for trusted same-repository PRs. Fork PRs receive a downloadable build artifact instead.
2. Release-version automation: on successful default-branch pushes, analyze Conventional Commit history and open/update a release PR that bumps pubspec.yaml semantic version and release notes. A maintainer reviews and merges that PR. Merging it causes automation to create the matching tag/release; do not hand-create a second competing tag.
3. Staging backend deployment: after successful CI on a default-branch push, deploy that exact triggering commit to dedicated staging. Skip if required CI for that SHA failed, was cancelled, or did not run.
4. Production backend promotion: workflow_dispatch only, taking an immutable commit SHA or release tag. Validate exact SHA has successful staging deployment and required checks; require protected supabase-production environment approval before deployment.
5. Cross-platform release: triggered by the tag/release generated from the merged release PR. Verify tag, pubspec semantic version and source SHA, then run Android, iOS and web jobs in parallel from the same commit/version. Android/iOS upload only to Google Play internal testing and TestFlight. Web produces a versioned artifact only; no production web hosting/deploy.

### PR/default-branch CI jobs

- Toolchain/dependencies: use project-supported Flutter 3.50.x / Dart 3.14.x and pinned Supabase CLI, Deno, Java/Android SDK and macOS/Xcode runner setup. Use pubspec.lock in locked mode and cache package downloads only.
- Dart/Flutter: run flutter pub get with lockfile enforcement (or pinned-SDK equivalent), dart run build_runner build --delete-conflicting-outputs, fail if generated output changes, then flutter analyze and flutter test, including existing test/qa contract/widget suites.
- Backend: on an isolated runner, start local Supabase using checked-in config, reset from committed migrations, run ./supabase/tests/run.sh, deno test --allow-read supabase/functions/, seed only documented local demo fixtures needed by scripts/run-local-e2e.sh, start local Edge Functions, wait for readiness with a bounded timeout, then run ./scripts/run-local-e2e.sh. Always stop local services on success, failure, cancellation, and timeout. Never connect PR jobs to remote Supabase.
- Mobile build smoke: produce a release-format Android AAB with no signing key and build iOS with codesigning disabled on macOS. Remove the existing Android release debug-signing fallback so CI remains unsigned. Configure release signing only when explicit trusted CI inputs exist.
- Web build/preview: compile Flutter web in PR CI using nonsecret offline-only configuration. Upload a versioned/commit-labelled artifact for every PR. If a hosted preview is implemented, publish an isolated preview URL for same-repository PRs only; fork PRs never receive preview deployment credentials. Previews must not use production Supabase, contain seeded private data, or be described as production-ready. Keep existing README caveat visible.
- Security/supply chain: run repository/diff secret scanning (Gitleaks or equivalent), vulnerability scanning against pubspec.lock and Gradle dependency metadata plus GitHub Actions (OSV-compatible scanner), Dependabot for supported ecosystems/actions, and workflow/action linting. Flutter analyze, Deno and SQL privilege/RLS tests remain security-relevant checks. All leaked-secret findings fail; confirmed high/critical vulnerabilities fail. Lower severity findings are reported and triaged; a narrowly scoped, reviewed, expiring exception may apply only to non-secret findings.
- Permissions/concurrency: default workflow permissions to contents: read; grant checks/artifact permissions only to the job that needs them. Cancel superseded PR runs. Per-environment deploy concurrency is serialized and never cancels an in-progress migration deployment.

### Version automation contract

- Use Conventional Commit history from the last published release to calculate the next semantic version. Document how feat, fix, breaking changes, and non-release types map to major/minor/patch/no release.
- The version workflow opens or updates one release PR; it must not create release tags directly from arbitrary feature PRs or silently mutate the default branch. The release PR includes the exact proposed version and release notes for human review.
- On merge, create/publish the version tag/release exactly once from the merge commit. The downstream platform workflow verifies release PR/tag provenance and pubspec.yaml version match before signing or upload. Duplicate/manual tag mismatch fails before credentials are used.
- If a release PR has no version-worthy commits, do not create an empty version bump or tag. Workflow re-runs update the same open release PR rather than creating duplicate PRs.

### Backend deployment contract

- Staging applies committed migrations in order with Supabase CLI migration push, then deploys Edge Functions under supabase/functions using checked-in supabase/config.toml JWT verification settings. Checkout and deploy the triggering SHA; never fetch a moving branch mid-run.
- Production uses the same process and exact source SHA previously deployed successfully to staging. Before remote mutation, summarize safe metadata (SHA, migration range, function names) and verify selected project/environment without displaying credentials. No db reset, destructive ad-hoc SQL, or direct service-role credential exposure in hosted deployment workflows.
- A failed migration/function deploy fails the workflow, masks secrets, blocks dependent steps and does not mark the SHA promotable. Do not automatically run down migrations. Prefer additive/backward-compatible migrations; breaking schema changes require a separate expand/migrate/contract plan.
- Record successful SHA, environment and timestamp in workflow summary/deployment record. Serialize deployments by environment. Production approval cannot be bypassed by workflow inputs.

### Cross-platform release contract

- Android, iOS and web jobs consume the same immutable tag SHA and semantic version. Android/iOS receive the same release identity and distinct monotonically increasing native build number. Web includes semantic version and SHA metadata.
- Android uses a temporary keystore decoded from GitHub secret material, with Gradle signing properties supplied only in the trusted release job; clean up temporary files. Never use debug signing for a release.
- iOS signing occurs only on trusted macOS; import signing material into a temporary keychain, install a profile for the registered bundle identifier, export/archive, then clean temporary keychain/profile files. Prefer App Store Connect API-key upload over Apple ID password/session; use a Google Play service account. Never echo secrets or enable shell tracing while handling them.
- Upload only Android to Play internal testing and iOS to TestFlight. Web build is retained as a versioned downloadable release artifact (and can serve safe PR previews) but is not deployed to production hosting. Record artifact hashes, tag/SHA and run; report each platform separately. Partial success is explicit; retries must be safe or fail on duplicate versions. No workflow permission/step promotes mobile apps to public tracks.
- Missing identifiers, accounts, credentials or protected environments fail closed with setup instructions; never silently debug-sign or upload unsigned output.

### Required GitHub protections

Protect the default branch and require PR CI/security checks before merge; require review for workflow, signing, migration, versioning and deployment changes. Configure production environment with required reviewers and protected ref restrictions; mobile environment restricted to authorized maintainers/protected release tags. Disable Actions write permissions by default, avoid persistent self-hosted runners for untrusted PRs, pin Actions to immutable SHAs, and avoid repository-wide secrets when environment-scoped values suffice.

## Behavioral invariants and state transitions

- PR validation has no remote Supabase/store side effects and no secret-bearing code path, for same-repository and fork PRs.
- CI success and staging evidence are tied to an exact SHA; a different commit, moving branch name or tag cannot inherit a prior success.
- Deployments are single-flight per environment. Production requires exact-SHA staging evidence and protected human approval.
- Automation is forward-only for migrations. Failure does not proceed to dependent deployment/release steps.
- Release inputs are immutable tags/SHA; version/build numbers are validated before signing; duplicate upload cannot silently overwrite a store version.
- Android and iOS results are independent; one platform success never implies the other succeeded. Secrets are temporary, masked, and excluded from logs/caches/artifacts.
- Unsigned CI artifacts are diagnostic only. Signed internal artifacts are never automatically promoted publicly.
- Local Supabase state is disposable and cleaned after each run; demo seed scripts and reset commands never target remote environments.
- Missing credentials disable/fail only protected deployment/release jobs; ordinary PR checks remain runnable without credentials.

## UX and interaction nuances

N/A — repository automation, not a product-facing UI. Maintainers use GitHub Actions summaries and native Environment approvals. Summaries state tested/deployed commit, environment and per-platform result without secret values or raw environment dumps. Failure messages link to setup/runbook guidance while preserving actionable error details without credential leakage.

Design tier: N/A — no product UI or visual design surface; GitHub's built-in approval UI is used without custom presentation.

## Non-functional requirements and security

- Reproducible: pinned supported tools, lockfiles, immutable Action SHAs, exact SHA builds/deploys, tool/source provenance in summaries. Release version must be identical across Android/iOS/web; native build numbers remain unique and monotonic.
- Bounded: explicit timeouts for Supabase startup/function readiness/E2E, guaranteed cleanup, cache misses do not affect correctness.
- Least privilege: read-only by default; distinct staging/production/mobile environments; no secrets to untrusted jobs; short-lived/provider-supported credentials where available. id-token: write only for a documented trusted job that needs it.
- Secret hygiene: never commit, print, cache, artifact or compile Supabase service-role/access tokens, DB passwords, Apple private keys, Android keystores, or store credentials. Public Supabase URL/anon key are not secrets.
- Web privacy boundary: build/preview only with offline or non-sensitive configuration. Never use production Supabase credentials, production user data, or describe the web preview as a secure production app. Current browser secure storage places its encryption key alongside ciphertext in localStorage; production web launch requires separate security architecture, review and approved spec.
- Supply-chain: scan dependency locks, secrets and workflow action usage; pin action SHAs and review automated updates; no broad contents: write permissions.
- Database safety: reviewed migrations, local full migration/privilege/RLS and integration tests before staging, no production reset/automatic down migration, compatibility with supported client versions.
- Logging: redact credentials and sensitive provider responses; summaries contain non-sensitive metadata only.
- Cost: hosted runners and dependency caches; no persistent self-hosted infrastructure. Full local E2E runs on PRs as selected; avoid duplicate scheduled runs unless needed for maintenance.

## Approach and alternatives

Use separate narrowly scoped workflows rather than a single workflow mixing trust and credential levels. PR CI uses existing canonical commands (Flutter analyze/test/codegen, SQL/RLS, Deno, local E2E) and unsigned Android/iOS/web builds. Successful merges deploy to staging. A Conventional Commit-based workflow proposes the next shared version in a release PR; merging the reviewed release PR creates a tag and triggers one Android/iOS/web release workflow from that exact commit. Production backend promotion remains manual and protected. Mobile uploads target internal tracks only; web is build/preview-only.

Fastlane is the recommended store integration adapter for explicit Play/TestFlight lanes; direct provider APIs are acceptable only if they provide equivalent provenance, secret isolation, duplicate handling, and per-platform status. Use an established Conventional Commit release-PR tool/configuration that supports pubspec.yaml, and verify its version parsing in tests. Keep secret values only in protected GitHub Environments.

Rejected: one all-privileged workflow (PR-to-production credential path); every merge directly releases without a reviewable version PR; manual version tags (unnecessary error-prone step); independent platform versions (drift); automatic public store rollout (deferred); production web deploy now (current browser key storage is not a safe private-data boundary); routine down migrations (unsafe for user data/history).

Trade-offs and boundaries are recorded in accepted ADR 017 (CI/deployment trust and promotion) and ADR 018 (reviewed automatic versioning and shared platform release). ADR 018 extends rather than replaces ADR 017.

## Acceptance scenarios

- [ ] Given a same-repo or fork PR, when CI runs, then Flutter generation-drift/analyze/tests, local Supabase SQL/RLS, Deno, local-stack integration, security checks, unsigned Android/iOS builds and web build run; no secret is available and no remote backend/store deployment occurs.
- [ ] Given a trusted same-repository PR and preview hosting is configured, when web CI completes, then it publishes an isolated non-sensitive preview with offline-only configuration and an expiry/cleanup path. A fork PR receives only an artifact and no preview deployment credentials.
- [ ] Given a SQL/RLS, Dart, Edge, security or build failure, when the PR check completes, then required CI fails, no staging deploy follows for that SHA, and the summary identifies the failed check.
- [ ] Given a secret finding, when secret scanning runs, then the required check fails without echoing the value and no deploy/release job starts.
- [ ] Given a confirmed high/critical dependency vulnerability or unsafe/unpinned action, when security checks run, then CI reports the package/action and severity and fails with remediation; accepted lower-severity exceptions are narrow, reviewed and expiring.
- [ ] Given Conventional Commit history with release-worthy changes on the default branch, when version automation runs, then it opens or updates exactly one release PR with the expected semver bump, pubspec.yaml version and release notes; reruns are idempotent and do not directly tag/release.
- [ ] Given history with no release-worthy commits, when version automation runs, then it creates no empty release PR or version tag.
- [ ] Given a reviewed release PR is merged, when release automation runs, then it creates one matching vX.Y.Z tag/release from that merge SHA and the platform workflow starts from that exact SHA. A tag/pubspec mismatch or duplicate tag is rejected before signing credentials are accessed.
- [ ] Given a default-branch SHA with successful CI and configured staging, when staging deploy runs, then only that SHA's migrations/functions deploy to staging and summary records environment, SHA, components and time.
- [ ] Given staging migration/function failure, when deployment runs, then it fails, does not mark SHA promotable, masks credentials, and blocks dependent steps.
- [ ] Given an exact SHA successfully staged, when an authorized maintainer dispatches production promotion, then approval pauses in protected GitHub Environment and production changes only after approval. An unstaged SHA, failed/cancelled run, moving branch reference or unauthorized actor is rejected before mutation.
- [ ] Given any merge, tag or successful staging deploy without explicit production dispatch and approval, then production remains untouched.
- [ ] Given a valid generated release tag and provisioned secrets, when the cross-platform release runs, then Android and iOS are built from the same SHA/version and upload only to Play internal testing/TestFlight, while web builds the same version as an artifact; all outputs include provenance and web is not production-deployed.
- [ ] Given malformed/mismatched version, missing signing input, duplicate build number or provider rejection, when release runs, then it fails closed with actionable setup/retry guidance, never debug-signs or promotes publicly, and reports any platform partial success honestly.
- [ ] Given local integration/signing/upload job success, failure or cancellation, then local Supabase services and temporary signing material are cleaned, and secrets are absent from logs, cache, artifacts and summaries.
- [ ] Given any workflow, then documented demo seeds and destructive local reset run only against disposable local Supabase, never remote staging or production.

## Open questions and decisions log

| Question | Decision | Status |
| --- | --- | --- |
| PR validation depth? | Full Flutter/security/mobile/web build checks plus local Supabase SQL/Edge/E2E; no PR deployment/store upload. | confirmed |
| Backend environment path? | Local validation on PR, automatic deploy to dedicated staging after merge, manual protected production promotion. Staging and credentials must be provisioned. | confirmed |
| Store automation depth? | Versioned signed releases upload to Play internal and TestFlight; public rollout is manual. | confirmed |
| Credentials provisioned? | No; spec defines environment-scoped inventory/setup, values provisioned separately. | confirmed |
| Version automation? | Conventional Commit-derived release PR updates shared pubspec semantic version/release notes; maintainer merges it; automation tags and starts one cross-platform release. | confirmed |
| Web target? | Web build in CI and safe preview/build artifact only; no production deploy until browser security is redesigned and reviewed. | confirmed |
| Store framework and target identifiers? | Fastlane recommended; implementation verifies registered Apple/Google app records and exact blocking thresholds before gates. Confirmed high/critical vulnerabilities and every secret leak block. | assumed |
| PR preview host? | Use downloadable artifact as baseline; select a provider only if safe same-repository previews can run without production credentials. Fork PRs never deploy previews. | assumed |
| Default branch name? | Use GitHub repository default branch dynamically or confirm current branch protection before implementing triggers. | assumed |

## Subtasks

1. **[x] 1 — Freeze release, deployment, and cleanup contracts**
   - **Scope:** Freeze the shared tag/version contract (vX.Y.Z matches pubspec.yaml semantic version), monotonic Android/iOS build-number source, web artifact metadata (version + commit SHA), exact-SHA promotion provenance, required check names, protected environment names/secret roles, workflow trust boundaries, and cleanup guarantees. Remove Android release's debug-signing fallback while preserving local/debug builds; define how explicit release signing inputs are supplied. Add small validation fixtures/helpers so downstream jobs do not invent incompatible conventions. No remote deploy or store upload.
   - **Touchpoints:** docs/ci-and-releases.md (contract baseline), android/app/build.gradle.kts, scripts/ci/ (contract validator/fixtures), test/ci/ (contract checks).
   - **Depends on:** None.
   - **Review checkpoint:** yes (freezes shared release metadata, permissions/secrets boundaries, and native signing behavior used by every later slice).
   - **Done check:** Unit: bash scripts/ci/test-release-contract.sh covers matching/mismatching tag/version, monotonic build-number input, metadata and signing fail-closed cases. Black-box: validator accepts the documented valid release tuple and rejects mismatched tag/SHA or absent trusted signing inputs without printing secrets. Browser/UI: N/A — contract and native build configuration only.

2. **[x] 2 — Add client PR CI and unsigned platform build checks**
   - **Scope:** Add the client-side PR/default-branch checks: locked Flutter dependencies, generated-code drift, analyze/tests, Android unsigned release-format build, iOS no-codesign build, web build, secret/dependency/action scans, and short-lived commit-labelled artifacts. Web uses offline/non-sensitive config; only trusted same-repository PRs may receive an isolated preview if the selected host can avoid production credentials; fork PRs get build artifacts only. No signing, store uploads, or remote backend access.
   - **Touchpoints:** .github/workflows/ci.yml (client/security jobs), android/app/build.gradle.kts (use the frozen contract from Subtask 1), pubspec.lock, Flutter/iOS/web project files only if build setup requires it, scripts/ci/ and test/ci/ helpers.
   - **Depends on:** 1.
   - **Review checkpoint:** yes (required CI/security gate crosses Flutter/native build boundaries and enforces the PR credential trust boundary).
   - **Done check:** Unit: flutter pub get --enforce-lockfile, dart run build_runner build --delete-conflicting-outputs followed by a clean generated diff, flutter analyze, flutter test, Android unsigned AAB build, iOS no-codesign build, and Flutter web build all pass on their pinned runners. Black-box: same-repo and simulated fork PRs receive no store/deploy secrets; PR cannot trigger upload/deploy; secret scanner fails without echoing a test secret; outputs identify SHA/version/platform. Browser/UI: open the built web output in headless browser smoke and assert app bootstrap/no fatal console or page errors; hosted previews, if enabled, are offline-only, isolated and expire/clean up.

3. **[ ] 3 — Add local Supabase integration checks to PR CI**
   - **Scope:** Extend the required CI workflow with a disposable local Supabase lifecycle: reset committed migrations, SQL/RLS test suite, Deno function tests, documented local seed, Edge Function readiness, local-stack E2E, bounded timeouts and unconditional service cleanup. Never use hosted staging/production from this job.
   - **Touchpoints:** .github/workflows/ci.yml (backend job), supabase/config.toml, supabase/tests/run.sh, supabase/tests/, supabase/functions/, scripts/seed-local-demo.sql, scripts/run-local-e2e.sh, scripts/ci/ teardown/readiness helpers.
   - **Depends on:** 1, 2 (adds a distinct backend job to the established required CI workflow/check contract).
   - **Review checkpoint:** yes (crosses local database, Edge runtime and runner lifecycle; cleanup/concurrency faults could leak services or accidentally target remote data).
   - **Done check:** Unit/integration: supabase start; supabase db reset; ./supabase/tests/run.sh; deno test --allow-read supabase/functions/; local seed + Edge Function serve/readiness + ./scripts/run-local-e2e.sh pass on an ephemeral runner. Black-box: force a SQL failure, function-start timeout and cancellation; CI fails closed, reports the failing phase and always tears down local services; verify no remote credentials are present. Browser/UI: N/A — backend contract tests; existing Flutter browser checks are covered by Subtask 2.

4. **[x] 4 — Automate reviewed semantic-version release PRs**
   - **Scope:** Configure Conventional Commit parsing to open/update one release PR that edits the shared pubspec semantic version and release notes; define feat/fix/breaking/no-release mapping and idempotent reruns. After the release PR is merged and required checks pass for its exact commit, create/publish exactly one matching tag/release. Do not tag from feature PRs or bump directly on every merge.
   - **Touchpoints:** .github/workflows/release-version.yml, release-tool configuration (for example release-please config if it supports the repository's Dart package shape), pubspec.yaml, CHANGELOG.md or selected release-notes file, test/ci/ release-version tests.
   - **Depends on:** 1. Can run in parallel with Subtasks 2 and 3 after the contract/check names are frozen.
   - **Review checkpoint:** yes (stateful release PR/tag workflow; incorrect parsing can create duplicate or wrong-version releases).
   - **Done check:** Unit: test Conventional Commit mapping, pubspec update, no-release history, existing-open-PR update and duplicate-run behavior. Black-box: on a disposable test branch, release-worthy commits open/update one PR; non-release commits do not; merging a reviewed release PR after its exact-SHA CI passes creates one matching tag; mismatch or failed checks create no tag. Browser/UI: N/A — GitHub release PR UI is native; inspect the PR title/body/version and release notes as output.

5. **[ ] 5 — Deploy successful default-branch commits to Supabase staging**
   - **Scope:** Add automatic staging deploy after required CI succeeds for the triggering immutable SHA. Apply migrations in order, deploy Edge Functions with checked-in JWT verification configuration, serialize deploys, verify project identity, and record safe provenance. Missing staging environment/secrets or failed CI must fail/skip before remote mutation.
   - **Touchpoints:** .github/workflows/deploy-backend-staging.yml, supabase/migrations/, supabase/functions/, supabase/config.toml, docs/ci-and-releases.md staging setup.
   - **Depends on:** 1, 2, 3.
   - **Review checkpoint:** yes (remote database/function mutation and deployment credentials require exact-SHA and environment isolation review).
   - **Done check:** Unit: workflow/ref validation tests reject moving refs, wrong project, missing required CI evidence and invalid environment configuration. Black-box: deploy to disposable staging only; verify migration/function deployment for exact SHA, serialized concurrency, safe summary and secret redaction; simulate a failed migration and confirm SHA is not promotable and dependent steps stop. Browser/UI: N/A — backend deployment has no product UI.

6. **[ ] 6 — Add manual protected production backend promotion**
   - **Scope:** Add workflow_dispatch for immutable SHA/tag only; require evidence that exact SHA deployed successfully to staging and passed CI, then require protected supabase-production approval before migrations/functions can change production. No automated down migration, db reset or production demo seeding.
   - **Touchpoints:** .github/workflows/deploy-backend-production.yml, GitHub Environment configuration docs, shared scripts/ci/ exact-SHA provenance validation, docs/ci-and-releases.md recovery steps.
   - **Depends on:** 5.
   - **Review checkpoint:** yes (highest-risk production mutation and approval gate).
   - **Done check:** Unit: ref/provenance validation covers staged, unstaged, failed/cancelled and moving-ref cases. Black-box: in isolated test environments verify workflow pauses at protected approval, rejects unstaged SHA before mutation, serializes deployment, and deploys only the staged SHA after approval; inspect masked logs and summary. Browser/UI: N/A for product; manually verify native GitHub Environment approval gate is enforced.

7. **[ ] 7 — Build and distribute one tagged Android/iOS/web release**
   - **Scope:** Implement parallel platform jobs consuming the exact generated release tag/SHA and shared semantic version. Sign Android/iOS only with trusted environment secrets and upload to Play internal/TestFlight; create versioned web artifact only. Validate native build-number uniqueness, tag/pubspec agreement, artifact hashes/provenance, partial platform failure and safe retry. Do not public-promote mobile or deploy web to production.
   - **Touchpoints:** .github/workflows/release-platforms.yml, android/app/build.gradle.kts and Android signing config, ios/ signing/export configuration, pubspec.yaml release metadata, web/ and Flutter web build config, Fastlane/provider upload config if used, scripts/ci/ release validators.
   - **Depends on:** 1, 2, 4, 5 (mobile release follows successful release-version tagging and required CI; staging provenance is verified where backend changes are part of the release). Can be developed in parallel with Subtask 6 after Subtask 5 because production backend promotion is independently gated.
   - **Review checkpoint:** yes (signing secrets, platform-specific packaging, uploads, and multi-job release state are security-sensitive).
   - **Done check:** Unit: validate tag/version, monotonic build numbers, signing input requirements and duplicate-release rejection. Black-box: test store accounts confirm Android reaches only internal testing, iOS only TestFlight, web is a same-SHA artifact, and each target reports independent success/failure; test missing credentials, upload rejection and retry without debug-signing/fallback. Browser/UI: launch the release web artifact in headless browser and verify bootstrap/no fatal errors; confirm no production web hosting or production Supabase config.

8. **[ ] 8 — Complete release runbooks, protections, and end-to-end dry runs**
   - **Scope:** Finish contributor/operator docs and living knowledge promotion; document required checks, environments/secrets by purpose (never values), Conventional Commit version process, manual production approval, internal store distribution, web-preview limitation, cleanup, partial failure and recovery. Verify GitHub branch/environment protections and run a complete isolated dry run across the workflow chain.
   - **Touchpoints:** docs/ci-and-releases.md, README.md, .open-factory/domains/cloud-sync.md, .open-factory/domains/offline-core.md, .open-factory/context.md, GitHub repository settings checklist, workflow summaries.
   - **Depends on:** 2, 3, 4, 5, 6, 7.
   - **Review checkpoint:** batch-to-final (documentation/settings checklist and final evidence; covered by full pre-PR review after security-sensitive workflow reviews above).
   - **Done check:** Unit: documentation links/commands and workflow lint checks pass. Black-box: a maintainer unfamiliar with the setup follows the runbook in a test repository/environment for PR checks, release PR/tag, staging, approval-gated production simulation and three-target internal release; verify no required secret value is documented. Browser/UI: verify web preview instructions and generated preview/artifact behavior; no production web deployment is present.

**Parallelization:** After Subtask 1 freezes interfaces, Subtasks 2 and 4 can proceed in parallel; Subtask 3 follows Subtask 2 because it extends the same ci.yml/check contract. Subtask 5 follows 2 and 3. After 5, Subtasks 6 and 7 can proceed in parallel, with 7 also requiring Subtask 4. Subtask 8 is final integration/documentation and depends on all earlier slices.

## Test plan

- **Workflow/version validation:** lint YAML/actions; inspect triggers, permissions, concurrency, immutable SHA pins, protected environments, and prove no PR job can access deploy/store secrets. Unit-test Conventional Commit-to-semver mapping, release PR idempotence, pubspec update, no-op history, tag/version mismatch rejection, exact SHA provenance and monotonic native build numbers.
- **CI integration:** run PR workflow on a clean ephemeral runner/local Supabase; verify canonical commands, Android/iOS/web builds and E2E order; inject test failure, startup failure and cancellation to prove gating and cleanup. Verify fork PR gets build artifact but no preview token or deployment.
- **Web preview:** verify preview is offline-only/non-sensitive, isolated per PR, has no production Supabase config, and is not promoted/deployed as production. Confirm preview cleanup/expiry and behavior when host is unavailable.
- **Backend release:** use disposable staging and isolated/mock production to verify exact-SHA deployment, migration order, secret masking, concurrency, approval, staging provenance and rejection of unstaged refs. Never test against real production.
- **Cross-platform release:** use test store records and dedicated test signing material; verify single tag/version/SHA, temporary signing cleanup, artifact hashes/provenance, mobile internal tracks, web artifact only, partial failure reporting, duplicate retry handling and no public promotion.
- **Black-box acceptance:** inspect observable GitHub run summaries/artifacts and provider test accounts for PR, release PR, protected backend approval and tagged Android/iOS/web release dry-run.

## Documentation impact

- Update active cloud-sync domain with Supabase migration/function validation, staging/production boundaries, exact-SHA provenance, integration checks and forward-fix/restore recovery.
- Update active offline-core domain with canonical Flutter analyze/test/codegen and Android/iOS/web build boundary; prohibit debug-key release signing and retain browser secure-storage warning.
- Update README.md with CI/required-check overview, shared version/release PR process, web preview limitation and a link to release docs; do not duplicate secret values or the full runbook.
- Add docs/ci-and-releases.md (or established equivalent) covering topology/triggers, Conventional Commit version rules, release PR/tag behavior, GitHub protection/environment setup, secret purpose/provisioning without values, required package/bundle IDs/store setup, web preview security/cleanup, staging-to-production promotion, internal release, partial failure and recovery.
- Update .open-factory/context.md after implementation with GitHub Actions as CI/release mechanism, automatic reviewed version PR, environment/release boundaries, web preview-only security posture, and supported command/toolchain baseline.
- ADR 017 documents CI/deployment trust boundaries; ADR 018 documents release PR automation and shared cross-platform versioning. No architecture model change is planned unless arch-orchestrator establishes a deployment node; architecture changes remain delegated to arch-orchestrator.
- design-system is unaffected: no product UI or tokens change.

## Rollout and rollback

1. Provision dedicated Supabase staging and test store records; configure protected Environments/branch protection and verify package/bundle IDs/account ownership before upload. Select preview hosting only if it can meet the no-production-credentials rule.
2. Land read-only PR validation and unsigned Android/iOS/web builds first. Ensure they work without private credentials; fix baseline failures rather than silently making checks advisory.
3. Enable local SQL/RLS, Deno and local-stack E2E gates; validate timeouts, teardown and resource cost.
4. Dry-run Conventional Commit parsing/release PR creation on a test branch; verify bump mapping, pubspec version edits, release notes, single PR idempotence, merge-to-tag behavior and no accidental public release.
5. Dry-run staging deploy against disposable staging data. Enable automatic staging after confirming migration compatibility and deployment provenance.
6. Enable production promotion only after exact-SHA provenance, human approval, support ownership and backup/forward-fix procedure are tested. Monitor first production use.
7. Configure signing and internal secrets; test a generated version tag across Android/iOS internal tracks and web artifact/preview. Confirm installs/launch/backend compatibility before documenting store-side public promotion.
8. Workflow rollback: revert workflow/config changes or disable protected environment; do not delete user data/secrets automatically. Revert/disable release automation separately if it proposes incorrect versions; do not delete valid historical tags. Edge Function rollback may redeploy known-good prior SHA after operator review. Database recovery is a forward fix or approved provider restore, never automatic down migration. Keep schema compatible with prior supported clients. If an internal build is faulty, halt public promotion and publish a corrected higher build number rather than mutating an existing store build. Production web deployment remains out of scope.

## Release automation identity

Release-version automation uses a short-lived GitHub App installation token for release PR/tag writes. Events created by the built-in GITHUB_TOKEN do not trigger the downstream PR-check or tag-release workflows. The dedicated app is installed only on this repository and receives contents: write, issues: write, pull_requests: write, and metadata: read; no Actions, deployment, or store permissions.

Store RELEASE_APP_ID and RELEASE_APP_PRIVATE_KEY only in a dedicated GitHub Environment named release-automation; do not create repository- or organization-wide copies. The release-version job declares this environment, runs only on pushes to the protected default branch, and accesses no app credentials from PR events. Configure release-automation to allow deployments only from the default branch (currently main) and require an authorized maintainer approval before the job receives the private key. Same-repository PR workflows must not receive this environment's secrets; a PR-authored workflow that attempts to reference it must be blocked by the environment's protected-ref rule.

Keep all other private credentials exclusively in their named environments (supabase-staging, supabase-production, mobile-internal) with corresponding ref/approval policies; never store these secrets at repository/organization scope. Staging is default-branch-only, production is exact-SHA and protected-approval-gated, and mobile-internal accepts protected version tags only with maintainer approval before signing/upload.

Mint the installation token just in time and use it only for Release Please PR/tag operations. Never print or persist the private key/token, expose this environment to PR jobs, or include it in caches/artifacts. The release-version job fails with setup guidance if the environment is not provisioned; ordinary PR CI remains credential-free.

## Dependency and secret scan inputs

Security scanning must cover both the checked-out tree and secrets that were introduced and later removed in commits under review. On pull requests, scan the complete PR commit range from base SHA through the workflow merge SHA; on pushes, scan the pushed commit range (or full history on an initial push). Fetch sufficient Git history, redact matches, and never publish raw secret matches in logs, annotations, artifacts, caches, or summaries. A Gitleaks CLI/action or equivalent is acceptable only if it is history-aware and can run without PR-write permissions or an unprovisioned commercial license.

Vulnerability coverage must use the OSV database/compatible scanner over pubspec.lock, a resolved Gradle dependency lockfile (android/app/gradle.lockfile), and Gradle plugin/artifact metadata (android/gradle/verification-metadata.xml). Gradle dependency locking and verification metadata must be reproducible and checked in. The Gradle wrapper distribution must have a checked-in distributionSha256Sum; Dependabot monitors the wrapper release. Trivy or an equivalent severity-aware scanner must fail on confirmed HIGH/CRITICAL vulnerabilities. The OSV result gate blocks when CVSS is at least 7.0 or the advisory's explicit severity is HIGH/CRITICAL; lower and unscored findings are reported for triage/expiring exception rather than silently discarded. Keep a workflow-aware known-vulnerable GitHub Actions audit (for example zizmor online known-vulnerable-actions) with read-only token permissions. Do not grant security-events write to PR jobs merely to upload SARIF.

## Security-sensitive GitHub Environment configuration

Before enabling credentials, an authorized repository maintainer must configure the four GitHub Environments (release-automation, supabase-staging, supabase-production, and mobile-internal) with the ref restrictions and approval rules described in this spec. Store each credential only as a secret/variable in its corresponding environment, never at repository or organization scope. release-automation is restricted to the protected default branch and requires an authorized reviewer; mobile-internal is restricted to protected vX.Y.Z release tags and requires reviewer approval; supabase-staging is restricted to the default branch; supabase-production is restricted to the default branch and requires reviewers. CI jobs triggered by PRs must declare none of these environments. If environment setup is absent, sensitive jobs fail closed and the maintainer must not bypass the missing protection by copying credentials to repository-wide secrets.

These provider-side settings are prerequisites and are not changed by workflow code. Document their setup and verify with a harmless test job before adding real credentials; never use production, signing, or store credentials in a pull-request test.
