---
id: 013-pulse-writes-use-dedicated-rpcs-separate-from-sync-push-sync
title: Pulse Writes Use Dedicated RPCs Separate From sync_push/sync_pull
status: accepted
date: 2026-12-29
---

## Context

Spec 003 first granted clients direct INSERT/UPDATE on `pulse_writings`, which bypasses the weekly quota and contradicts ADR 004 (RPC-only writes). The existing `sync_push`, its event ledger and the client drain reject unknown entity types.

## Decision

Writings are written and read through dedicated `pulse_push` / `pulse_pull` `SECURITY DEFINER` RPCs. No direct table write grants. The client outbox routes pulse events to these RPCs, then calls `classify-pulse-writing`. `sync_push` / `sync_pull` are unchanged.

## Alternatives considered

- Extend `sync_push`/`sync_pull`: modifies a large tested RPC, its ledger constraint and Slice 2 parity fixtures.
- Classification function stores ciphertext: couples durability of a writing to classification success.

## Consequences

Slice 2 sync stays isolated; quota is enforced in one place. A second cursor and event path must be maintained. Revisit if more entity families need their own pipelines.
