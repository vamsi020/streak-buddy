---
id: 020-built-in-github-token-release-automation-with-fail-closed-ma
title: Built-in GITHUB_TOKEN Release Automation with Fail-Closed Manual Dispatch
status: superseded
source: documented
date: 2027-01-02
---

## Context
The current release design used a GitHub App installation token for release-version PR/tag writes and environment-scoped provider credentials for privileged deployment. ADR 019 rejected GITHUB_TOKEN partly because GITHUB_TOKEN events do not trigger downstream workflows. GitHub behavior provides a viable release pattern: use GITHUB_TOKEN for the Release Please PR on main, accept that token-created PR events require workflow approval under GitHub's PR approval rule, and use workflow_dispatch for an explicit, reviewed manual platform release fallback. This repository's release-automation environment has no protections configured and the default-branch ruleset has no required status checks or approving reviews, so the workflow and environment configuration cannot claim enforcement until maintainers configure it externally.

## Decision
For release-version automation, use repository-scoped built-in GITHUB_TOKEN with least-privilege contents write and pull-requests write only where required. Release Please may open/update the reviewed release PR and publish a merged release/tag only after the repository merge controls run. GITHUB_TOKEN-created PR opened/synchronize/reopened events enter GitHub's approval-required state for workflows; a write user must explicitly approve workflow runs. This is a human review boundary, not a workflow guarantee, and it does not replace branch protections. GITHUB_TOKEN other push events do not trigger downstream workflows; use workflow_dispatch for explicit manual platform release dispatch and preserve automatic push-tag dispatch as appropriate for trusted exact semver tags.

The platform workflow must be separately triggerable by workflow_dispatch and by push of a stable vX.Y.Z tag. Manual dispatch requires an exact existing tag name, not a branch or SHA; the tag must be a stable vX.Y.Z release tag, resolve through the repository to a full immutable commit SHA, match pubspec.yaml, and match github.sha. No privileged credentials enter PR/validation jobs. Store uploads remain in the protected mobile-internal environment, require an exact protected vX.Y.Z ref and approval, and are fail closed against duplicate reruns/uploads; web artifact rebuilding may remain idempotent only for the same tag/SHA tuple. GitHub App private-key secrets are removed from this release PR/tag path. This does not replace ADR 017 backend deployment controls or environment isolation for staging, production, mobile signing, or store credentials.

## Alternatives considered

- **Retain a GitHub App installation token:** rejected for this narrow release-version credential path because it is unnecessary under the user-approved built-in-token design and introduces secret provisioning in release-automation. It remains an option only if future requirements need higher trust than GITHUB_TOKEN's repository permissions.
- **Dispatch platform releases from branches or arbitrary SHA inputs:** rejected because branch tips, mutable tags, and unvalidated reruns are not release provenance.
- **Use automatic push-tag dispatch only:** rejected because a user needs an explicit manual platform release step for recovery and deliberate reruns.
- **Allow store reruns to upload again:** rejected because reruns may duplicate store submissions or consume a build number incorrectly; provider-specific duplicate protection is not sufficient local policy.
- **Claim the environment/ruleset currently enforces the policy:** rejected because verified repository settings show no branch protections, no required checks, and no required reviews, and release-automation has no configured protections.

## Consequences

- Easier: no App private key or App setup is required for Release Please; release PR and manual dispatch remain repository-native and low-friction.
- Harder: maintainers must configure branch/ruleset protections, required CI checks and approving reviews outside the workflow; GITHUB_TOKEN PR workflow approval remains operational. Manual tag handling must be strict and duplicate-safe.
- Trigger to revisit: if GITHUB_TOKEN permissions cannot satisfy audited write requirements, if approval semantics are undesirable or changed, or if a stronger centralized signer/release service is adopted.

## Relationships
- ADR 017 remains accepted for CI/backend/mobile trust boundaries.
- ADR 018 remains substantially accepted for reviewed release PR and shared cross-platform versioning, with this ADR clarifying the credential mechanism and manual dispatch fallback.
- ADR 019 is not fully superseded: environment isolation remains fully accepted. It is partially replaced only for release-automation key storage and GITHUB_TOKEN rejection in the release PR/tag path.
