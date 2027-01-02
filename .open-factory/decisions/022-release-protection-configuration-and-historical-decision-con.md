---
id: 022-release-protection-configuration-and-historical-decision-con
title: Release protection configuration and historical decision context
status: accepted
date: 2027-01-02
---

## Context
ADR 021 documented a point-in-time discovery that the default-branch ruleset did not require checks or approving reviews and that release-automation had no protection. That observation described the repository before the rollout safeguards were configured; it is not a permanent statement about current external settings.

## Decision
After explicit maintainer approval, the rollout configured the active default-branch ruleset to require one PR approval and the GitHub Actions client, backend and security checks, and configured release-automation to permit only the main branch and require a reviewer. Actions default token permissions remained read-only and the repository setting allowing Actions to create pull requests was enabled. At verification the release environment permitted administrator bypass and reviewer self-approval; PR approval remains separate. These are external, mutable settings, not guarantees encoded by the workflow: maintainers must verify them before use. No staging, production or mobile environment configuration was changed by this decision.

## Alternatives considered
Inferring protection from YAML or treating an old snapshot as current was rejected because either can mislead operators about security controls.

## Consequences
The active release design and provider isolation in ADRs 017, 019 and 021 remain accepted. This clarification does not supersede them; it records that the repository configuration changed after ADR 021 was written. Consult the release runbook for present operational steps and verify actual GitHub settings.
