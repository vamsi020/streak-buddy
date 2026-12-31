---
id: 017-github-actions-ci-and-controlled-release-pipelines
title: GitHub Actions CI and Controlled Release Pipelines
status: accepted
source: documented
date: 2026-12-31
---

## Context
Streak Buddy has a Flutter iOS/Android client, extensive Supabase SQL/RLS/RPC and Edge Function code, and currently has no GitHub workflows. Automated validation must improve confidence without exposing signing/deployment credentials to PR code or creating unreviewed production changes. The user selected full PR validation, local backend integration tests, staged backend deployment, gated production deployment, and signed app uploads to internal testing tracks; CI secrets are not yet provisioned.

## Decision
Use GitHub Actions with distinct trust boundaries: (1) PR and main CI validates Dart/Flutter, tests, SQL/RLS against a disposable local Supabase stack, Deno functions, and unsigned Android/iOS builds plus security checks; it never receives deploy/store-signing secrets. (2) Merge to the protected default branch may deploy Supabase migrations and Edge Functions to a dedicated staging project using a protected staging environment. (3) Production backend promotion is a separate manual, protected-environment operation against an already-stage-deployed commit, with human approval and serialized deployment. (4) Versioned mobile releases build signed Android/iOS artifacts and upload only to Google Play internal testing and TestFlight; production store rollout remains a manual store promotion. Store/deploy credentials are provisioned outside PR workflows and scoped per GitHub Environment.

## Alternatives considered
- **One workflow with all jobs and credentials available:** rejected because fork or compromised PR code must never access production/store credentials.
- **Automatically deploy every merge to production and release stores:** rejected because database and store releases need an explicit promotion decision and rollback/monitoring window.
- **Keep all deployment manual:** rejected because repeatable staging and internal-track delivery are explicit product goals.

## Consequences
- **Easier:** repeatable validation and staging, clear PR/deployment trust boundaries, exact commit promotion, and low-risk internal app testing.
- **Harder or constrained:** requires staging Supabase project, protected environments, signing assets and store API credentials; iOS release requires macOS runners and native signing setup. Database migrations must be backward-compatible across staged and production clients; rollback is forward-fix/restore rather than blindly reversing migrations.
- **Revisit trigger:** add automatic public store rollout only after internal-track adoption, staged backend promotion and recovery are operationally proven, or replace GitHub Actions if signing/deployment secret exposure cannot meet least-privilege requirements.
