#!/usr/bin/env bash
set -euo pipefail

# Runs SQL/RLS verification suites against the local Supabase Postgres instance.
# Override DB_URL to target a different local Postgres database if needed.
DB_URL="${DB_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! command -v psql >/dev/null 2>&1; then
  echo "ERROR: psql is required on PATH to run supabase/tests/run.sh" >&2
  exit 1
fi

for test_file in "$SCRIPT_DIR"/[0-9]*.sql; do
  echo "==> Running $(basename "$test_file")"
  psql "$DB_URL" -X -v ON_ERROR_STOP=1 -f "$test_file"
done

"$SCRIPT_DIR/run_concurrent_groups.sh"

echo "All Supabase SQL tests passed."
