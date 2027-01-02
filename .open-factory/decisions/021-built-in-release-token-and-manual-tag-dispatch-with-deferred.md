---
id: 021-built-in-release-token-and-manual-tag-dispatch-with-deferred
title: Built-in release token and manual tag dispatch with deferred store idempotency
status: accepted
date: 2027-01-02
---

## Context
Release Please currently requires a separately provisioned GitHub App. Maintainers prefer the built-in repository token and a manual platform release step. The token can write to the repository, so main-branch rules and reviews are essential external controls. GitHub requires approval for workflow runs from token-created pull requests and does not trigger tag-push workflows from token-created tags. The active main ruleset has no required checks or approving reviews; release-automation currently has no configured protection.

## Decision
Use the job-scoped GITHUB_TOKEN for Release Please on main with contents, issues and pull-requests write permissions, no App private key. Require external maintainer configuration of branch review and required CI; approve generated PR workflow runs as GitHub requires. Support manual platform dispatch on an exact stable release tag in addition to existing tag-push dispatch; reject non-tag dispatch before checkout, resolve and validate the tag, source SHA, pubspec and shared build number before platform jobs. Keep mobile credentials in their separately protected environment. Existing Android/iOS upload jobs are disabled or unconditional fail-closed stubs: no store submission is implemented. Provider-specific duplicate submission protection must be designed and verified before enabling real store uploads, and is not implemented by this change. Web remains artifact-only without byte reproducibility guarantees.

## Alternatives considered
Retaining a GitHub App introduces credential-management overhead. Dispatching mutable branches weakens release provenance. Automatically relying on token-created tag events does not trigger downstream workflows.

## Consequences
Maintainers must enable Actions-created pull requests in repository settings, configure branch checks and reviews and approve generated PR workflows, then manually dispatch the platform workflow for token-created tags. Protected environment and tag restrictions remain external prerequisites, not guarantees of workflow YAML.

## Relationships
This decision fully replaces ADR 020, clarifying that store idempotency is future work rather than a present provider guarantee. ADR 019 remains accepted for environment isolation, but its App credential and GITHUB_TOKEN rejection are replaced for the Release Please path. ADR 017 and 018 remain accepted for other trust and versioning boundaries.
