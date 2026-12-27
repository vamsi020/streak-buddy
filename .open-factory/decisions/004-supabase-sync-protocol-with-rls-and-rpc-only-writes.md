---
id: 004-supabase-sync-protocol-with-rls-and-rpc-only-writes
title: Supabase Sync Protocol with RLS and RPC-Only Writes
status: proposed
source: documented
date: 2026-12-27
---

## Context

Slice 2 must drain the local Drift `sync_outbox` to Supabase for optional cloud sync using native Supabase capabilities (Postgres, PostgREST, RLS, Edge Functions, Storage) with no custom middleware, while preserving Slice 1's deterministic streak/shield/badge semantics across multiple devices and offline edits. Direct client writes to business tables would let clients bypass merge ordering, idempotency, and monotonicity rules, and RLS alone cannot express union-of-dates/tombstone merge semantics.

## Decision

Sync runs through two Postgres `SECURITY DEFINER` RPCs exposed by PostgREST: `sync_push(p_device_public_key, p_events)` and `sync_pull(p_device_public_key, p_since_rev, p_limit)`. Events are applied in FIFO batch order with per-event savepoints, idempotency via a server `sync_events(event_id)` ledger, deterministic merge rules, and incremental `server_rev` cursors. Base sync tables enable RLS and grant clients `SELECT` only for their own `auth.uid()` rows; all `INSERT/UPDATE/DELETE` privileges are revoked so clients cannot bypass RPC semantics. Edge Functions handle only Ed25519 signature verification and Auth admin actions (Claim binding/merge orchestration). Server stores raw entities; streak/shield/badge values are recomputed client-side via `StreakEngine`/`BadgeEvaluator` and reconciled after pull/claim. Base table snapshots use soft-delete tombstones and a monotonic server revision sequence; "sync identifies check-ins by `(habit_id, local_date)` and shield usages by `(habit_id, covered_date)` rather than by row id.

## Alternatives considered

- **Direct PostgREST table upserts from clients** — simpler, but cannot enforce union-of-dates and tombstone LWW merge rules, per-event idempotency, or prevent clients from bypassing merge order; rejected.
- **Custom backend middleware** — violates the no-custom-middleware and <$50/month constraints; rejected.
- **Supabase Realtime-based sync in Slice 2** — unnecessary cost/complexity before Slice 3 social features; incremental pull on triggers suffices; deferred.
- **Server-side streak computation** — duplicates deterministic Slice 1 engine logic across stacks and risks divergence; rejected.

## Consequences

- **Easier:** Idempotent, ordered, transactional sync; strong RLS isolation; deterministic multi-device convergence; no extra server infrastructure; incremental pull works on app lifecycle triggers.
- **Harder / Constrained:** All schema/merge rule changes require updating SQL RPCs plus shared client merge tests; clients cannot use PostgREST for direct writes; pull staging must respect dependency order for local FK safety; base tables remain non-writable via PostgREST.
- **Revisit trigger:** If Slice 3 Realtime social feeds or very large histories require streaming deltas or column-level authorization that RPC+views cannot support economically.
