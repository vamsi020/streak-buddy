---
id: 014-reflection-streak-uses-a-weekly-cadence-and-a-synced-activit
title: Reflection Streak Uses a Weekly Cadence and a Synced Activity Date Log
status: accepted
date: 2026-12-30
---

## Context

Writings keep only `created_at` and an overwritten `updated_at`, so past extension days cannot be derived. New writings are capped at 3 per week.

## Decision

The reflection streak counts consecutive local Monday–Sunday weeks with at least one create or extend. A date-only log records the local dates of that activity and syncs as a set union. It holds no text, writing IDs or topics.

## Alternatives considered

- Daily cadence: after the weekly cap it can only be kept by extending old writings.
- Local-only log: the streak resets on a new device.
- Derive from writing creation dates: extensions would not count and deletes would rewrite history.

## Consequences

A new table, RLS, claim-merge and cloud-deletion handling. The server learns which days a user wrote. Dates remain after a writing is deleted. Revisit if a daily cadence is wanted.
