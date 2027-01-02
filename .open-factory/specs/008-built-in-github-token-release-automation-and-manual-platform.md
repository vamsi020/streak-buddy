---
id: 008-built-in-github-token-release-automation-and-manual-platform
title: Built-in GITHUB_TOKEN Release Automation and Manual Platform Dispatch
status: in_progress
created: 2027-01-02T13:51:26.063Z
updated: 2027-01-02T14:12:36.427Z
issue: 35
---

# Built-in GITHUB_TOKEN Release Automation and Manual Platform Dispatch

## Problem

Release automation currently assumes a separately provisioned GitHub App installation token for Release Please and a push-tag-only platform workflow. The approved goal is to remove the App credential dependency while retaining reviewed release PRs and providing a safe explicit platform dispatch. At discovery, the main ruleset had no required checks or approving reviews and release-automation had no protections. On explicit user approval these live settings were configured during implementation; future operators must verify protections remain active rather than infer them from workflow YAML. The latest main CI push also failed because paths-filter had no checkout, preventing successful required checks and staging deployment.

## Goals

- Replace GitHub App credential use for release-version automation with built-in GITHUB_TOKEN and least-privilege repository write permissions.
- Keep Release Please behind external branch/ruleset merge review and required-CI controls once configured.
- Open/update one reviewed Release Please PR and create/publish the matching stable vX.Y.Z release/tag only after the reviewed merge path.
- Support explicit manual platform dispatch for an exact existing tag and retain automatic push-tag dispatch.
- Validate tag format, pubspec version, resolved commit SHA, selected source SHA, and native build number before privileged store work.
- Keep privileged credentials in protected environments with mandatory protected-ref and reviewer configuration.
- Android and iOS remain disabled/unimplemented and fail closed as before.
- Provider-specific duplicate/submission idempotency is explicitly out of scope and a future prerequisite.

## Non-goals

- Provision or mutate GitHub environments, rulesets, branch protection, secrets, variables, GitHub App settings, or store accounts.
- Change backend staging/production deployment workflows or public web hosting posture.
- Implement Android Fastlane or iOS ExportOptions/store upload code or provider idempotency.
- Add App credentials or external personal access tokens. The built-in GITHUB_TOKEN is a write-capable privileged credential.
- Guarantee GitHub approval or branch controls that are not externally configured.
- Modify local application code or schemas.

## Data model and storage contract
- N/A — this workflow-only change introduces no application database or schema changes.
- Existing files remain canonical: .release-please-config.json, .release-please-manifest.json, pubspec.yaml, CHANGELOG.md, scripts/ci/release-contract.sh.
- Existing workflow files: .github/workflows/release-version.yml and .github/workflows/release-platforms.yml.
- Canonical release tag: stable semantic tag matching ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$.
- Canonical source: full lowercase 40-character commit SHA resolved from the immutable tag target; commit SHA in github.sha must equal it.
- Canonical version: stable semantic part X.Y.Z in pubspec.yaml with no prerelease/build suffix.
- Native build number: positive decimal <= 2,100,000,000; sourced from GITHUB_RUN_NUMBER for the platform workflow and identical across Android/iOS.

## Public contracts and boundaries

### Release-version workflow
- Trigger: push to main.
- Release Please v5 requires contents: write, issues: write, pull-requests: write, and implicit repository metadata read. GitHub Actions workflow permissions have no explicit metadata key. GITHUB_TOKEN is a write-capable privileged repository credential for this workflow; it is not read-only or an environment-scoped provider credential.
- Pass GITHUB_TOKEN only to Release Please. No GitHub App private key or App setup is used.
- GITHUB_TOKEN-created PR opened/synchronize/reopened events enter GitHub's approval-required workflow state. An authorized write user may approve runs. This is external GitHub behavior, not repository-workflow enforcement.
- GITHUB_TOKEN tag/push events do not trigger downstream workflows. The platform workflow must not rely on them.
- Official behavior: https://raw.githubusercontent.com/github/docs/main/data/reusables/actions/actions-do-not-trigger-workflows.md

### Platform workflow
- Support push.tags matching v*.*.* and workflow_dispatch.
- The workflow must exist on the default branch before first manual dispatch. GitHub documents that, after it has run at least once, workflow_dispatch may be invoked via API/CLI for a branch or tag.
- An eligible branch dispatch that safely fails before checkout may bootstrap test registration, but it performs no production release or tag mutation.
- An empty gh run list --workflow release-platforms.yml is not proof that the workflow is unregistered. Check repository workflow state and existing run/discovery evidence separately.
- Manual dispatch is recommended through gh workflow run release-platforms.yml --ref v1.2.3 after bootstrap. Do not assume UI tag selection; only an exact tag ref is the contract. GitHub may accept branch/SHA refs at dispatch; this workflow must reject non-tag refs before checkout.
- Preserve github.ref, github.ref_name, github.sha and github.ref_type. Tag runs should resolve refs/tags/vX.Y.Z to the exact commit.
- validate-release is first and checks github.ref_type == tag before checkout. Branch and other non-tag refs fail before checkout, environment admission, secrets, signing or build.
- After tag validation, checkout github.ref with persist-credentials false, resolve the tag target, and require it equals github.sha and pubspec.yaml semantic version. GitHub itself rejects/accepts the dispatch ref; nonexistent or malformed refs are not validated by application code unless GitHub supplies a resolvable ref.
- Android and iOS remain behind existing disabled/fail-closed flags. No provider submission is part of this spec.
- mobile-internal protected ref and required reviewers are mandatory external prerequisites. The workflow cannot detect absent environment protection.
- Web remains build/artifact-only. No identical-binary or deterministic rebuild claim.
- Provider duplicate prevention/idempotency and duplicate GitHub Release avoidance are explicitly out of scope.


### CI path-filter prerequisite
- CI changes job must check out the event source with persisted credentials disabled before invoking dorny/paths-filter, so push events have a Git repository; remove the unsupported predicate-quantifier input. Preserve read-only permissions and existing PR client classification. Add regression tests for checkout ordering and input removal. This is required before configuring CI checks as branch protection.

## Behavioral invariants and state transitions

- Validation order: dispatch/resolve -> github.ref_type == tag -> exact existing tag -> resolved commit -> github.sha match -> pubspec match -> build-number validity.
- Validation precedes protected environment admission and signing/store actions.
- Every platform job checks out github.ref or needs.validate-release.outputs.commit_sha only after validation.
- Android/iOS remain disabled and fail closed; no rerun/provider-idempotency behavior is introduced.
- Web rebuild behavior makes no identical-binary or byte-reproducibility guarantee.
- No guarantee is made against concurrent provider submissions or duplicate GitHub Releases. Provider-specific idempotency is future work.
- No release is created as a PR or validation side effect.
- Branch dispatch may safely reach validation and fail before checkout; it must not mutate tags, releases or provider state.

## UX and interaction nuances
N/A — non-UI workflow and documentation change.

## Non-functional requirements and security

- GITHUB_TOKEN is write-capable. Its authority must be constrained by external branch/ruleset controls and approval behavior; workflow conditions are not a replacement.
- Release Please permissions: issues: write, contents: write, pull-requests: write, and metadata read.
- release-automation, default-branch required checks and approvals, mobile-internal protected refs and required reviewers are mandatory external prerequisites. The workflow cannot detect or enforce missing protection.
- CI PR jobs remain read-only and declare no privileged environments.
- Preserve persist-credentials false, masked/trace-safe secret handling, temporary key cleanup and exact-SHA checkout after validation.
- Android/iOS remain disabled/unimplemented and fail closed. No provider credential or upload call is introduced.
- Provider duplicate/idempotency behavior is explicitly out of scope.

## Approach and alternatives

Chosen: GITHUB_TOKEN for Release Please, workflow_dispatch for exact-tag manual platform dispatch after first-use bootstrap, push-tag dispatch retained, and existing Android/iOS fail-closed behavior unchanged.

Rejected:
- GitHub App/private key for release PR/tag writes: unnecessary credential lifecycle under this design.
- Branch/SHA-only dispatch as a release: mutable or ambiguous provenance.
- Provider duplicate prevention now: explicitly out of scope; future prerequisite.
- Automatic detection of absent environment protection: not a workflow-guaranteed capability.
- Identical web binaries or duplicate-release/provider guarantees: not promised.

## Acceptance scenarios

- [ ] Happy path: given conventional commits on main, Release Please runs with GITHUB_TOKEN and uses contents, issues, pull-requests write plus metadata read.
- [ ] Approval path: given a GITHUB_TOKEN-created PR, GitHub requires workflow approval and an authorized write user may approve it; external required checks/reviews apply only if configured.
- [ ] No-App path: no GitHub App private key or App setup is used.
- [ ] No downstream trigger: no GITHUB_TOKEN-created tag/push is relied on to start platform release.
- [ ] First-use bootstrap: the workflow exists on the default branch. A branch dispatch that fails safely before checkout may register/test dispatch behavior; it performs no production mutation. An empty gh run list alone is not used as proof of registration or missing workflow.
- [ ] Manual CLI happy path: gh workflow run release-platforms.yml --ref v1.2.3 supplies github.ref_type tag and exact tag/SHA/pubspec validation passes.
- [ ] Branch dispatch: --ref main supplies github.ref_type branch and validate-release fails before checkout, environment, secrets, signing or build.
- [ ] SHA/other dispatch: a ref GitHub does not classify as a valid release tag fails before checkout and privileged operations.
- [ ] Invalid/manual input: if GitHub rejects a malformed/nonexistent ref or supplies no valid tag, no application release checkout or privileged operation occurs.
- [ ] Push-tag happy path: trusted v1.2.3 at the pubspec/SHA tuple passes existing strict validation.
- [ ] Android/iOS disabled: store jobs remain disabled/fail closed and make no provider submission.
- [ ] Provider duplicate: no duplicate-prevention guarantee is asserted; provider idempotency remains future work.
- [ ] Duplicate release: no duplicate GitHub Release guarantee is asserted; handling remains future work.
- [ ] Environment protection: missing external protected-ref/reviewer/environment configuration is a mandatory setup gap, not something the workflow claims to detect.
- [ ] External controls: docs describe verified branch/ruleset/environment safeguards as changeable external configuration and do not imply workflow YAML enforces or detects them.

## Open questions and decisions log

| Question | Decision | Status |
| Manual rerun/provider behavior | No implementation commitment; Android/iOS remain disabled/fail closed; provider idempotency is a future prerequisite | resolved — out of scope |
| Manual dispatch identity | Exact existing stable tag ref; non-tag dispatch rejected after GitHub supplies the run ref | confirmed |
| GITHUB_TOKEN PR behavior | PR workflows enter approval-required state; authorized write users may approve | confirmed |
| GITHUB_TOKEN push/tag behavior | Token-created push/tag events do not trigger downstream workflows; workflow_dispatch remains available after bootstrap | confirmed |
| Protected refs/reviewers/environment protection | Mandatory external maintainer prerequisite; no workflow enforcement/detection | resolved — operational prerequisite |
| Identical web rebuild/duplicate release guarantee | Not promised | resolved — out of scope |
| External CI/ruleset/environment controls | Mandatory external setup before production use | resolved — operational prerequisite |

## Subtasks

- [ ] 1. Replace release-version App provisioning and App action with GITHUB_TOKEN; use contents, issues, pull-requests write and metadata read.
- [ ] 2. Preserve strict Release Please dart/vX.Y.Z configuration and reviewed merge flow.
- [ ] 3. Add workflow_dispatch support and exact-tag CLI/API contract, including accurate first-use bootstrap behavior.
- [ ] 4. Validate github.ref_type == tag before checkout or protected environment admission.
- [ ] 5. Preserve push-tag v*.*.* dispatch and existing strict validation.
- [ ] 6. Replace workflow/docs/App credential language; retain Android/iOS disabled/fail-closed behavior.
- [ ] 7. Add PR-approval, no-App, no-token-downstream-trigger, bootstrap, branch/tag and existing contract tests.
- [ ] 8. Document mandatory external branch/ruleset, environment, protected-ref and reviewer prerequisites without claiming workflow enforcement.

## Test plan

### Unit / integration (engineer)
- Test release-version workflow requires contents, issues and pull-requests write and does not use App credentials.
- Test non-tag ref guards execute before checkout and protected jobs; test stable tag, SHA, pubspec and build-number boundaries using fixtures.
- Verify dispatch and tag-push triggers and document first-use behavior without treating an empty run list as proof of non-registration.
- Check existing Android/iOS gated stubs still unconditionally fail before any provider upload; they retain their existing credential references.

### Black-box contract (qa)
- Verify the declarative public workflow triggers, guard ordering, permissions and external setup instructions. Exercise public release-contract CLI success and rejection paths.
- Verify web is artifact-only and mobile jobs do not submit. Do not mutate remote releases or environments.
- GitHub-hosted PR approval and real manual dispatch are platform-dependent; report explicitly when not exercised.

### Verification commands
- `bash scripts/ci/test-release-contract.sh`
- `bash scripts/ci/test-ci-client-gate.sh`
- `go run github.com/rhysd/actionlint/cmd/actionlint@914e7df21a07ef503a81201c76d2b11c789d3fca .github/workflows/*.yml`
- Run pinned zizmor if available; otherwise disclose the missing local check and rely on the actual PR security job when it completes.
- Run independent QA contract tests; no remote workflow dispatch or secret access.

## Documentation impact

- ADR 021 records the built-in token decision and deferred provider idempotency; ADR 020 is superseded and ADR 019 remains accepted for environment isolation. ADR 022 records the subsequent protection configuration and clarifies ADR 021’s historical context.
- docs/ci-and-releases.md and README.md describe implemented behavior, PR approval, manual dispatch, bootstrap caveats and external configuration prerequisites.
- .open-factory/context.md records delivered release behavior and mutable external trust boundaries.
- No active product domain update is required: release infrastructure is outside cloud-sync and offline-core behavior.

## Rollout and rollback

### Rollout
1. A maintainer enables Actions to create pull requests and configures required CI checks and approving reviews in the default-branch ruleset.
2. A maintainer configures the release environment policy if retained, and configures protected tag refs and required reviewers for mobile-internal before any store credentials are provisioned. Supabase controls remain unchanged.
3. Merge the reviewed workflow change, approve workflow runs on the generated release PR, and merge only after required checks and review pass.
4. After the tag is created, dispatch Release platforms for the exact tag. If GitHub requires an initial run for tag dispatch, run the safely rejected branch dispatch first.

### Rollback
- Revert workflow/documentation changes through a normal reviewed PR; never alter tags/releases or store uploads automatically.
- If built-in token behavior fails, use manual maintainer release-tag operations and exact-SHA platform validation; do not reintroduce App secrets without a new decision.
- Retain existing release artifacts; do not delete or move tags or mutate provider releases as rollback.
