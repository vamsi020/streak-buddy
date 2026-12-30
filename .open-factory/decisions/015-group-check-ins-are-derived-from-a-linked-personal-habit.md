---
id: 015-group-check-ins-are-derived-from-a-linked-personal-habit
title: Group Check-Ins Are Derived From a Linked Personal Habit
status: accepted
date: 2026-12-30
---

## Context

Habit groups need a shared streak without putting anyone's personal streak at risk, and without making members check in twice.

## Decision

Each member links one personal habit per group. A server trigger on `check_ins` records group check-in dates for active links, including tombstones on undo. Group outcomes never write to personal habits, streaks or shields. Days use each member's local date; a period is judged only after it has ended in every time zone. Group streak and shields are computed from history, never stored. Groups require cloud sync.

## Alternatives considered

- Separate check-in inside the group: double logging and a second sync path.
- Client-emitted group events: new outbox types and conflict rules.
- Compute live from personal check-ins: relinking or deleting a habit would rewrite group history.

## Consequences

No group outbox or check-in merge logic. A trigger sits on the Slice 2 sync write path and must not be able to break personal sync. Late offline syncs can change a previously judged period. Revisit if groups must work without cloud sync.
