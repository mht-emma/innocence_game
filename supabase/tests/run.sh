#!/usr/bin/env bash
# Tests SQL locaux (PostgreSQL 16) : base vierge + imitation de Supabase + migrations + tests.
# Usage : PGHOST=/tmp PGPORT=54329 PGUSER=postgres bash supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=innocence_test_run
psql -q -c "drop database if exists $DB" -c "create database $DB" >/dev/null
run() { psql -d $DB -v ON_ERROR_STOP=1 -q -f "$1" 2>&1 | grep -E "ok —|ÉCHEC|ERROR|══" || true; }
psql -d $DB -v ON_ERROR_STOP=1 -q -f supabase/tests/00_supabase_stub.sql >/dev/null
for f in supabase/migrations/*.sql; do psql -d $DB -v ON_ERROR_STOP=1 -q -f "$f" >/dev/null 2>&1 || { echo "Migration en échec : $f"; psql -d $DB -v ON_ERROR_STOP=1 -q -f "$f"; exit 1; }; done
# Deuxième passage : les migrations doivent être ré-exécutables
psql -d $DB -v ON_ERROR_STOP=1 -q -f supabase/INSTALL.sql >/dev/null 2>&1 || { echo "INSTALL.sql n'est pas ré-exécutable"; exit 1; }
for t in supabase/tests/[1-9]*.test.sql; do echo "▶ $t"; run "$t" | sed 's/^psql:[^:]*:[0-9]*: //; s/^NOTICE:  /  /'; done
