#!/usr/bin/env bash
# Runs the Slice 2 + Spec 004 local-stack end-to-end integration test
# (including synthetic-data heatmap/index privacy checks via psql).
# Requires: local Supabase running (`supabase start`), `supabase functions serve`
# running in another terminal, `psql` on PATH, and `deno` on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
exec deno run --allow-net --allow-env --allow-run --allow-read scripts/e2e-local-stack.ts "$@"
