#!/usr/bin/env bash
# Runs the hub's row-level-security abuse tests against a throwaway Postgres in Docker:
# Supabase stand-ins → every migration in order → supabase/tests/*_test.sql. Never touches the real project.
# Usage: scripts/test-rls.sh [--skip <migration-file-substring>]...
set -euo pipefail
cd "$(dirname "$0")/.."

skip=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --skip) skip+=("$2"); shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

name="unio-rls-$$"
docker run -d --rm --name "$name" -e POSTGRES_PASSWORD=unused postgres:15 >/dev/null
trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
for _ in $(seq 1 30); do
  docker exec "$name" pg_isready -U postgres -q 2>/dev/null && break
  sleep 1
done
sleep 1

psql_file() { docker exec -i "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -X < "$1"; }

psql_file supabase/tests/00_supabase_stubs.sql
for migration in supabase/migrations/*.sql; do
  for s in "${skip[@]+"${skip[@]}"}"; do
    if [[ "$migration" == *"$s"* ]]; then echo "↷ skipped $migration"; continue 2; fi
  done
  echo "▶ $migration"
  if ! out=$(psql_file "$migration" 2>&1); then echo "$out"; echo "✘ migration failed: $migration"; exit 1; fi
  grep -v 'does not exist, skipping' <<<"$out" || true
done
for test in supabase/tests/*_test.sql; do
  echo "▶ $test"
  psql_file "$test"
done
echo "✔ RLS tests passed"
