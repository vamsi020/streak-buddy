#!/usr/bin/env bash
# Runs the Slice 2 local-stack end-to-end integration test.
# Requires: local Supabase running (`supabase start`), `supabase functions serve`
# running in another terminal, and `deno` on PATH.
set -euo pipefail
cd "$(dirname "$0")/.."
exec deno run --allow-net --allow-env --allow-run --allow-read scripts/e2e-local-stack.ts "$@"
