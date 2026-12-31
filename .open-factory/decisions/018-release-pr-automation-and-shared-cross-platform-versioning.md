---
id: 018-release-pr-automation-and-shared-cross-platform-versioning
title: Release PR Automation and Shared Cross-Platform Versioning
status: accepted
source: documented
date: 2026-12-31
---

## Context
The CI/release plan (ADR 017) initially required a maintainer to create a matching semantic-version tag. The user wants version calculation automated while retaining review control, and wants Android, iOS and web included in one shared release pipeline. The existing Flutter web client is documented as preview-only; README states browser secure storage keeps its AES key alongside ciphertext in localStorage, so it is not an acceptable production boundary for private reflections.

## Decision
Use Conventional Commit history to open/update a release PR that bumps the shared pubspec.yaml semantic version (and release notes). Merging the release PR is the human approval point; automation then creates/publishes the matching version tag and triggers one cross-platform release workflow from that exact commit. That workflow builds Android, iOS and web at the same semantic version; Android/iOS upload only to Play internal testing and TestFlight, while web is built as a versioned artifact and may be used for non-sensitive PR previews only. No production web deployment is included. CI assigns a monotonically increasing store build number.

## Alternatives considered
- **Manual version tags:** reliable but leaves version calculation and tag creation as error-prone manual steps; rejected in favor of a reviewed release PR.
- **Release on every merge without a release PR:** removes the version review point and may create unnecessary store builds; rejected.
- **Production web deployment now:** rejected because the current web secure-storage implementation is explicitly not a production security boundary for private reflections.
- **Independent per-platform versions:** rejected because Android, iOS and web should identify the same source release.

## Consequences
- **Easier:** a single reviewed version change and source SHA coordinate all three platforms; maintainers do not hand-create tags; release history is visible in PR/release notes.
- **Harder or constrained:** requires Conventional Commit discipline, release-PR automation/configuration, a reliable monotonic build number and safe PR-preview hosting; web remains preview/build-only until a separate security design and review.
- **Relationship to ADR 017:** this decision extends ADR 017's CI/deployment trust boundaries; it does not replace staging/production backend gates or internal-only mobile distribution.
- **Revisit trigger:** revisit web hosting only after browser key/session security and privacy guarantees are redesigned and independently reviewed; revisit versioning if the repository changes its commit convention.
