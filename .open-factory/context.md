# Streak Buddy — Project Context

## Product Summary
Cross-platform activity tracking and social streak application combining flexible habit tracking, social accountability (group challenges, live leaderboards, squad chat), private encrypted anonymous reflections (Social Pulse Core), and privacy-first offline operation with optional zero-PII anonymity.

## Target MVP Stack
- **Mobile Client**: Flutter (Dart) — single cross-platform codebase (iOS & Android)
- **Local Storage & Sync**: Drift (SQLite; schema v6 with `cloud_account.last_pulse_rev`, 5 Social Pulse tables incl. `pulse_writings` with `idx_pulse_writings_week_active`, and isolated pulse outbox events) + platform secure storage (`flutter_secure_storage` v11 native AES-GCM defaults, `resetOnError: false`, iOS `first_unlock_this_device`) for Ed25519 seed (`streak_buddy.identity.ed25519_seed_v1`), Supabase session (`streak_buddy.cloud.session_v1`), and Pulse DEK/rotation slots (`streak_buddy.pulse.dek_v1`, `streak_buddy.pulse.pending_dek_v1`) + bundled offline catalog (`assets/pulse/catalog.json`)
- **Backend (BaaS)**: Supabase (All-in-One)
  - **Database**: PostgreSQL + JSONB (RLS deny-by-default on all tables; RPC-only writes via `sync_push`/`sync_pull`, `pulse_push`/`pulse_pull`, `pulse_catalog`, service-role `claim_account_merge`, `refresh_pulse_aggregates`, and `compute_pulse_index_snapshot`; `pulse_index_methods`/`pulse_index_snapshots` read-only for `authenticated`)
  - **API & Security**: PostgREST + Row Level Security (RLS) + sanitized `security_barrier` public views (`public_profiles`, `public_habits`, `public_pulse_heatmap` with `k >= 20`, nearest-5 rounding, and residual country rollup granted only to `authenticated`; `public_pulse_heatmap_trend` global weekly trend with `k >= 20` + rounding granted only to `service_role`)
  - **Media & Assets**: Supabase Storage (workout proof photos, share cards) — **deferred out of Slice 2** per ADR 007
  - **Serverless Compute**: Supabase Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`, `classify-pulse-writing`, `get-pulse-heatmap`; zero external runtime deps, Web Crypto Ed25519, zero plaintext/IP logging)
  - **Realtime**: Supabase Realtime WebSockets — planned for upcoming social slices

## Phased MVP Delivery Roadmap
- **Slice 1 (Complete)**: Foundation & Offline-First Core — Flutter scaffold, Drift/SQLite local DB, zero-PII anonymous onboarding & secure-enclave keypair, flexible habits, daily check-ins, deterministic streak engine with shields/rest days, milestone badges.
- **Slice 2 (Complete)**: Cloud Sync, Auth & Claim Account — optional Supabase backend, Drift v5, `SyncMergeRules`, single-flight `SyncEngine`, email OTP Claim Account & new-device recovery, visibility tiers, confirmed cloud deletion controls, Slate Kinetic UI.
- **Social Pulse Core — Spec 003 / Issue #14 (Complete)**: Server-managed offline-cached question pool & versioned topic taxonomy, owner-only AES-256-GCM encrypted writings (immutable 3/week local calendar quota, encrypted draft autosave), Argon2id recovery-code/passphrase key wrapping & resumable ADR 012 re-encryption, dedicated `pulse_push`/`pulse_pull`/`pulse_catalog` RPCs (ADR 013), in-flight `classify-pulse-writing` Edge Function (ADR 008, online-only crisis detection + private helpline sheet), `refresh_pulse_aggregates()` & `public_pulse_heatmap` privacy foundation (ADR 011), and approved Penpot Slice 3 Flutter UI.
- **Social Pulse Heatmap, Trends & Wellbeing Index — Spec 004 / Issue #15 (Complete)**: `get-pulse-heatmap` Edge Function (`window=7d|30d|all`, optional alias-resolved `topic_id`, caller-country framing, `suppressed_notice` from returned cells only, complete-ISO-week drill-down trend + top regions, paginated service-role reads, IPv4-safe request IDs, zero raw IP/unrounded counts), `public_pulse_heatmap_trend` (`service_role` only), versioned Collective Wellbeing Index (`pulse_index_methods` v1, `pulse_index_snapshots`, contributor-equal composite, consistency over prior 3 complete UTC ISO weeks, 95% CI min-width-5, nearest-5), pure-Dart `pulse_heatmap`/`pulse_index`/`pulse_regions` contracts + shared Dart/SQL/Deno fixtures, and approved Slice 4 Flutter UI (`/pulse/heatmap`, `/pulse/heatmap/:topicId`, `/pulse/methodology`, `Collective pulse` entry card on `/pulse`, persistent privacy legend, exact suppressed copy, bundled region display names).
- **Upcoming Social Pulse specs (draft)**: **005** (Habit Groups — Opt-In Squads, Shared Streak & Team Shield), **006** (Reflection Habit & Unified Ritual Home).

## Non-Negotiable Constraints
- Keep MVP infra cost minimal (~<$50/month at low traffic) by maximizing native Supabase capabilities (RLS, Edge Functions, PostgREST RPCs) with no custom middleware.
- Offline-first: app must work without internet connectivity or mandatory login; local data is never deleted automatically by cloud actions.
- Zero plaintext persistence/logging for Social Pulse writings; raw IP discarded at Edge Function boundary; Ed25519 seed stays strictly device-bound (ADR 005).
- Repository conventions: Conventional Commits, branch-to-PR delivery via `gh`, spec-driven workflow.
