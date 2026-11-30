#!/usr/bin/env bash
# Checks the migration's privacy rules against a throwaway local Postgres.
# Usage: supabase/tests/run.sh   (needs Postgres 15+ binaries on PATH)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dir="$(mktemp -d)"
trap 'pg_ctl -D "$dir/data" stop -m immediate >/dev/null 2>&1 || true; rm -rf "$dir"' EXIT
initdb -D "$dir/data" -A trust >/dev/null
pg_ctl -D "$dir/data" -o "-p 5499 -k $dir -c listen_addresses=''" -l "$dir/log" start >/dev/null
psql -h "$dir" -p 5499 -d postgres -q -c 'create database t'
psql -h "$dir" -p 5499 -d t -q -v ON_ERROR_STOP=1 \
  -f "$here/supabase_stub.sql" -f "$here/../migrations/20261130000000_init.sql"
out="$(psql -h "$dir" -p 5499 -d t -q -t -A -F ' ' -f "$here/rls_test.sql" 2>&1)"
echo "$out"
if echo "$out" | grep -Eq ' f$|FAIL|ERROR'; then echo "RLS tests FAILED"; exit 1; fi
echo "All RLS checks passed"
