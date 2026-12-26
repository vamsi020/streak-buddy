---
id: 003-flutter-modular-architecture-state-management
title: Flutter Modular Architecture & State Management
status: accepted
source: documented
date: 2026-12-26
---

## Context

Streak Buddy's core product trust depends on a deterministic Streak Engine (daily and weekly streaks, rest days, shields, and milestone badges) that behaves identically across iOS and Android regardless of UI lifecycle events or timezone edge cases. As the app scales from Slice 1 (offline core) through Slice 4 (sync, realtime social challenges, push notifications), tight coupling between Flutter widgets, SQLite queries, and streak math would make testing brittle and slow down vertical feature delivery.

## Decision

Adopt a **feature-first modular Flutter architecture** with strict domain isolation:

1. **Pure-Dart Domain Layer (`lib/domain/`)**: All streak calculations (`StreakEngine`), milestone badge evaluations (`BadgeEvaluator`), local calendar date primitives (`LocalDate`), and domain value models live in `lib/domain/` with **zero imports from `package:flutter`, `package:drift`, or platform plugins**. Every calculation is a pure, deterministic function taking explicit inputs (including `todayLocalDate`) so it can be exhaustively unit-tested without widget harnesses or mocks.
2. **Feature-First Modules (`lib/features/`)**: Organize product slices into cohesive feature folders (`onboarding`, `habits`, `check_ins`, `badges`, `profile`), each structured into `data/` (Drift DAOs/repositories), `application/` (Riverpod providers/controllers), and `presentation/` (screens/widgets).
3. **Shared Core (`lib/core/`)**: House cross-cutting infrastructure (`database/`, `crypto/`, `clock/`, `router/`, `theme/`, `errors/`). Abstract system time behind an injectable `LocalDateClock` interface so tests can deterministically advance days, cross ISO week boundaries, and test midnight rollovers.
4. **State Management & DI — Riverpod (`flutter_riverpod`)**: Use Riverpod providers for dependency injection (database, secure storage, clock, repositories) and reactive state bridging Drift `Stream`s to UI widgets, with clean provider overrides in widget and integration tests.
5. **Routing — GoRouter (`go_router`)**: Use declarative routing with a reactive redirect guard that enforces the Device-Loss Disclosure Gate before allowing navigation to the main dashboard or detail routes.

## Alternatives considered

- **BLoC / Cubit** — Higher event/state boilerplate for straightforward reactive Drift streams and simple local CRUD flows.
- **Provider** — Lacks compile-time provider safety, auto-dispose ergonomics, and clean composable stream dependencies compared to Riverpod.
- **GetX** — Relies on global mutable singletons and tightly couples routing, DI, and UI, degrading test isolation.

## Consequences

- **Easier**: 100% pure-Dart unit testability of streak math and badge rules, clean vertical slices for Slices 1–4, straightforward dependency injection for black-box and widget tests.
- **Harder / Constrained**: Requires discipline (and lint/review enforcement) to prevent Flutter or Drift imports from leaking into `lib/domain/`.
- **Revisit trigger**: If complex cross-feature realtime state synchronization in Slice 3 (live leaderboards + squad chat) warrants introducing dedicated state machines or an event bus inside `application/`.
