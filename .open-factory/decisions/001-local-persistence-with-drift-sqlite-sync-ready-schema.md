---
id: 001-local-persistence-with-drift-sqlite-sync-ready-schema
title: Local Persistence with Drift (SQLite) & Sync-Ready Schema
status: accepted
source: documented
date: 2026-12-26
---

## Context

Streak Buddy is an offline-first mobile application. Slice 1 must operate completely without network connectivity or a backend account, while Slice 2 will introduce Supabase PostgreSQL cloud sync and an atomic "Claim Account" migration that merges local anonymous history into a cloud account using a union-of-dates strategy. If Slice 1 uses integer auto-increment keys, hard deletes, or non-relational key-value storage, Slice 2 will require a destructive local migration and risk primary-key collisions or resurrected deletions.

## Decision

Adopt **Drift** (`drift`, `drift_flutter`, `sqlite3_flutter_libs`) over SQLite as the single local persistence layer for Streak Buddy, governed by the following sync-ready schema rules:

1. **Client-Generated UUID v4 Primary Keys**: All user-authored and syncable tables (`habits`, `check_ins`, `shield_usages`, `sync_outbox`) use `TEXT` UUID v4 primary keys generated locally on creation, guaranteeing collision-free merges across devices and during Claim Account.
2. **Local-Date Check-In Keys**: `check_ins` stores `local_date` as an ISO-8601 calendar date string (`YYYY-MM-DD`) in the user's device local timezone with a composite `UNIQUE(habit_id, local_date)` constraint. This makes daily check-ins idempotent and maps directly to Slice 2's union-of-dates PostgreSQL merge.
3. **Soft-Delete Tombstones & UTC Audit Timestamps**: Mutable syncable tables (`habits`, `check_ins`) include `created_at`, `updated_at`, and nullable `deleted_at` UTC timestamps (ISO-8601 UTC strings or epoch milliseconds — standardized as UTC ISO-8601 strings in `TEXT` for readability and JSON/PostgreSQL parity). Queries filter `deleted_at IS NULL` by default, while tombstones remain available for Slice 2 sync propagation.
4. **Transactional `sync_outbox` Table**: Include a local `sync_outbox` table (`id`, `entity_type`, `entity_id`, `operation`, `payload_json`, `created_at`, `attempts`, `last_error`) written inside the same SQLite transaction as local mutations. In Slice 1, no network worker drains the outbox; in Slice 2, the background sync worker consumes outbox entries in FIFO order without requiring a schema overhaul.
5. **Versioned Migrations**: Pin `schemaVersion = 1` in Slice 1 and enforce explicit `MigrationStrategy` hooks and schema-export tests for future slices.

## Alternatives considered

- **Hive / Isar** — No SQL relational joins or composite `UNIQUE(habit_id, local_date)` constraints; weak parity with Supabase PostgreSQL; Isar maintenance status carries long-term risk.
- **Raw `sqflite`** — Hand-written SQL strings lack compile-time type checking, schema verification, and built-in reactive `Stream` queries.
- **`shared_preferences`** — Flat key-value store unsuitable for relational habit histories, transactional outbox writes, or indexed date-range queries.

## Consequences

- **Easier**: Compile-time checked SQL queries, reactive streams for Riverpod UI updates, deterministic union-of-dates idempotency, and direct schema parity with Slice 2 Supabase PostgreSQL tables.
- **Harder / Constrained**: Requires `build_runner` code generation (`*.g.dart`) when modifying Drift table definitions; `sync_outbox` payload schemas must remain backwards-compatible across app upgrades.
- **Revisit trigger**: If local analytics or full-text search across thousands of squad messages in Slice 3 requires SQLite FTS5 extensions or a separate local cache database.
