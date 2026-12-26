---
id: tooling
title: Project Tooling Profile
status: active
paths: [opencode.json]
updated: 2026-12-26T20:54:25.465Z
---

# Tooling

## Purpose

Project-local CLI, native, and opt-in MCP tooling selected through `/tooling`.

## Contracts

| Capability | Level | Provider | Kind | Scope | Fallback / Degraded assurance |
| --- | --- | --- | --- | --- | --- |
| VCS & Issues | required | GitHub CLI | cli | cli | Manual git and GitHub web UI if offline or unauthenticated |
| Browser / E2E | preferred | Flutter Web and Chrome | native | cli | Flutter widget and integration tests plus manual Chrome inspection |
| Accessibility / Screenshots | preferred | Playwright MCP | mcp | project | Configured in project opencode.json; falls back to Flutter widget semantics tests and manual Chrome inspection until connected |
| Component Catalog | optional | Flutter Widget Tests | native | project | Manual route inspection in Chrome |
| API / HTTP | optional | curl and jq | cli | cli | Dart unit and integration tests with mocked HTTP clients |
| Database (Local) | required | Drift SQLite and sqlite3 CLI | native | cli | In-memory SQLite test harness |
| Database (Slice 2 Supabase) | preferred | Supabase CLI | cli | cli | Not installed yet; use hosted Supabase dev project with curl or psql when Slice 2 begins |
| Docs | optional | Flutter and Dart local docs | native | cli | Manual package inspection in local pub cache |
| Mobile Devices | preferred | Android Debug Bridge (adb) | cli | cli | Linux host lacks Xcode/iOS builds; use Web UI and widget tests for rapid iteration and harden iOS/Android on macOS or device |
| Containers | optional | Docker CLI (Podman) and Compose | cli | cli | Hosted Supabase dev project |
| Logs | optional | Flutter logs and adb logcat | cli | cli | Chrome DevTools console output |

## Invariants

- Approved selections only; project-local `opencode.json` stays the source of truth for MCP server configuration.
- No secrets, commands, URLs, headers, or environment values are recorded in this domain.
- Missing or unavailable preferred tools always carry an explicit fallback or degraded-assurance rule.
- Chrome interactive testing uses existing local Google Chrome CLI workflow; Playwright MCP is configured for headless agent browser automation.

## Pitfalls

- Global-only tools are unmanaged and must not be claimed as project-configured.
- `opencode.json` adds the Playwright MCP entry but does not auto-install packages or guarantee connected status until OpenCode loads the updated project config.
- Re-running `/tooling` must update rows instead of duplicating them.
