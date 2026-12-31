---
id: 019-environment-scoped-github-release-credentials-and-approvals
title: Environment-Scoped GitHub Release Credentials and Approvals
status: accepted
source: documented
date: 2026-12-31
---

## Context
CI is triggered by same-repository and fork pull requests. A read-only workflow token alone cannot stop a same-repository PR from editing a PR-triggered workflow to reference repository-wide secrets. Release automation, Supabase deploys, and app signing require privileged credentials, while the CI PR contract must not expose them. GitHub Environment branch restrictions and reviewers are the available boundary for these provider-managed secrets.

## Decision
Do not store GitHub App private keys, Supabase access/database credentials, Android signing material, Apple signing/API credentials, or store upload keys as repository-wide or organization-wide workflow secrets. Store them only in their purpose-specific GitHub Environments. The release-version job declares the release-automation environment, whose only allowed deployment ref is the protected default branch and which requires maintainer approval; its App ID/private key are available only there. supabase-staging allows the protected default branch, supabase-production requires its existing protected-ref and reviewer gate, and mobile-internal accepts protected version tags only and requires approval before signing/upload. CI PR jobs declare none of these environments and use only read-only GITHUB_TOKEN permissions. Provisioning these environments/protections is an authorized maintainer setup step, not a workflow side effect.

## Alternatives considered
- **Repository-wide secrets plus PR workflow conditionals:** rejected because a same-repository PR can alter workflow YAML and bypass prompt/conditional-only isolation.
- **GITHUB_TOKEN for release PR/tag creation:** rejected because it cannot safely scope the app’s write authority and its events do not trigger downstream workflows.
- **Automatic privileged jobs without environment review/ref restrictions:** rejected because secrets could be requested from untrusted refs or a forged release tag.

## Consequences
- **Easier:** a deterministic platform boundary prevents untrusted PR refs from receiving release/deployment/signing keys; every secret has a named owner/environment and approval record.
- **Harder or constrained:** maintainers must create/configure four protected environments and configure branch/tag restrictions/reviewers before release/deploy jobs can succeed; release PR creation and internal uploads may pause for approval.
- **Revisit trigger:** revisit only if a stronger centralized trust boundary (e.g. isolated release service or signed workflow policy) replaces GitHub Environment protections without granting credentials to PR code.
