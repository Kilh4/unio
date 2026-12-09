#!/usr/bin/env bash
# Runs every migration plus the SQL tests against a throwaway local Postgres database.
# Usage: PGHOST=/tmp/pg PGPORT=54329 PGUSER=postgres supabase/tests/run-local.sh
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
db="unio_test_$$"
createdb "$db"
trap 'dropdb --if-exists "$db"' EXIT
psql_run() { psql -X -q -v ON_ERROR_STOP=1 -d "$db" "$@"; }
psql_run -f "$here/supabase_stubs.sql"
for f in "$here"/../migrations/*.sql; do
  case "$f" in *_schedule.sql) continue ;; esac # needs pg_cron and pg_net, which only exist on Supabase
  # Supabase runs "alter type ... add value" outside a transaction; so do we.
  psql_run -f "$f"
done
for t in "$here"/*.test.sql; do
  echo "== $(basename "$t")"
  psql_run -o /dev/null -f "$t" 2>&1 | sed "s/^psql:.*NOTICE:  /  /"
done
echo "All SQL tests passed."
