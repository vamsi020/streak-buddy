# Streak Buddy — Project Context

## Product Summary
Cross-platform activity tracking and social streak application combining flexible habit tracking, social accountability (group challenges, live leaderboards, squad chat), and privacy-first offline operation with optional zero-PII anonymity.

## Target MVP Stack
- **Mobile Client**: Flutter (Dart) — single cross-platform codebase (iOS & Android)
- **Local Storage & Sync**: Drift (SQLite; Slice 1 schema v3) + platform secure storage (iOS Keychain / Android Keystore via `flutter_secure_storage` v11 native AES-GCM defaults, not `EncryptedSharedPreferences`) for local cryptographic keys + background sync queue
- **Backend (BaaS)**: Supabase (All-in-One)
  - **Database**: PostgreSQL + JSONB
  - **API & Security**: PostgREST + Row Level Security (RLS) — no custom middleware for MVP
  - **Media & Assets**: Supabase Storage (workout proof photos, share cards) with RLS policies
  - **Serverless Compute**: Supabase Edge Functions (atomic Claim Account merge, push notification triggers, webhooks)
  - **Realtime**: Supabase Realtime WebSockets (live leaderboards, squad chat)

## Phased MVP Delivery Roadmap
- **Slice 1 (Complete)**: Foundation & Offline-First Core — Flutter scaffold, Drift/SQLite local DB, zero-PII anonymous onboarding & secure-enclave keypair, flexible habits, daily check-ins, deterministic streak engine with shields/rest days, milestone badges.
- **Slice 2 (Next)**: Cloud Sync, Auth & Claim Account — Supabase schema + RLS, background sync queue, atomic Claim Account Edge Function/RPC (union-of-dates merge), Public vs. Anonymous (pseudonym) visibility tiers, photo proof uploads (Supabase Storage).
- **Slice 3**: Social, Challenges & Realtime — Co-op & Competitive group challenges, live leaderboards (Supabase Realtime), squad chat, custom stakes, branded share cards.
- **Slice 4**: Engagement & Polish — Push notifications (Supabase Edge Functions/webhooks), optional wearable integrations, polish & release prep.

## Non-Negotiable Constraints
- Keep MVP infra cost minimal (~<$50/month at low traffic) by maximizing native Supabase capabilities (RLS, Storage, Realtime, Edge Functions) with no custom middleware.
- Offline-first: app must work without internet connectivity or mandatory login.
- Repository conventions: Conventional Commits, branch-to-PR delivery via `gh`, spec-driven workflow.
