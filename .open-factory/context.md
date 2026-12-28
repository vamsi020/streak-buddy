# Streak Buddy — Project Context

## Product Summary
Cross-platform activity tracking and social streak application combining flexible habit tracking, social accountability (group challenges, live leaderboards, squad chat), and privacy-first offline operation with optional zero-PII anonymity.

## Target MVP Stack
- **Mobile Client**: Flutter (Dart) — single cross-platform codebase (iOS & Android)
- **Local Storage & Sync**: Drift (SQLite; schema v5 with `cloud_account` singleton incl. persisted `primary_handle` and `sync_outbox` retry/dead-letter columns + drain index) + platform secure storage (iOS Keychain / Android Keystore via `flutter_secure_storage` v11 native AES-GCM defaults, not `EncryptedSharedPreferences`) for local cryptographic keys (`streak_buddy.identity.ed25519_seed_v1`) and Supabase sessions (`streak_buddy.cloud.session_v1`) + single-flight in-app opportunistic sync worker with startup session restore and mutation-debounced auto-sync
- **Backend (BaaS)**: Supabase (All-in-One)
  - **Database**: PostgreSQL + JSONB (RLS enabled on all tables, RPC-only writes via `sync_push`/`sync_pull` and service-role `claim_account_merge`)
  - **API & Security**: PostgREST + Row Level Security (RLS) + sanitized `security_barrier` public views (`public_profiles`, `public_habits`) granted only to `authenticated` — no custom middleware for MVP
  - **Media & Assets**: Supabase Storage (workout proof photos, share cards) — **deferred out of Slice 2** to a later slice
  - **Serverless Compute**: Supabase Edge Functions (`bind-device-identity`, `claim-account`, `delete-cloud-account`; zero external runtime deps, Web Crypto Ed25519)
  - **Realtime**: Supabase Realtime WebSockets (live leaderboards, squad chat) — planned for Slice 3

## Phased MVP Delivery Roadmap
- **Slice 1 (Complete)**: Foundation & Offline-First Core — Flutter scaffold, Drift/SQLite local DB, zero-PII anonymous onboarding & secure-enclave keypair, flexible habits, daily check-ins, deterministic streak engine with shields/rest days, milestone badges.
- **Slice 2 (Complete)**: Cloud Sync, Auth & Claim Account — optional Supabase backend (RLS, sanitized public views, `sync_push`/`sync_pull`, `claim_account_merge`, Edge Functions), Drift schema v5, pure-Dart `SyncMergeRules` + cross-language parity fixtures, single-flight `SyncEngine`, email OTP Claim Account & new-device recovery, pseudonymous visibility tiers (`anonymous`/`public`), confirmed cloud deletion controls, Slate Kinetic Penpot handoff & Flutter UI. *(Photo proofs explicitly deferred per ADR 007.)*
- **Slice 3 (Next)**: Social, Challenges & Realtime — Co-op & Competitive group challenges, live leaderboards (Supabase Realtime), squad chat, custom stakes, branded share cards.
- **Slice 4**: Engagement & Polish — Push notifications (Supabase Edge Functions/webhooks), optional wearable integrations, polish & release prep.

## Non-Negotiable Constraints
- Keep MVP infra cost minimal (~<$50/month at low traffic) by maximizing native Supabase capabilities (RLS, Edge Functions, PostgREST RPCs) with no custom middleware.
- Offline-first: app must work without internet connectivity or mandatory login; local data is never deleted automatically by cloud actions.
- Repository conventions: Conventional Commits, branch-to-PR delivery via `gh`, spec-driven workflow.
