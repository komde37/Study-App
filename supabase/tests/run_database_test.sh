#!/usr/bin/env bash
# 새 Postgres DB를 만들어 Supabase 흉내(supabase_stub.sql), 마이그레이션, 확인(database_test.sql)을 차례로 돌려요.
# 접속은 psql 환경 변수(PGHOST, PGUSER, PGPASSWORD 등)를 따라요. 관리자 권한이 있는 사용자로 돌려요.
set -euo pipefail

here="$(cd "$(dirname "$0")" && pwd)"
db="planner_test_$$"

dropdb --if-exists "$db"
createdb "$db"
trap 'dropdb --if-exists "$db"' EXIT

run() { psql -X -q -v ON_ERROR_STOP=1 -o /dev/null -d "$db" -f "$1"; }

run "$here/supabase_stub.sql"
for f in "$here"/../migrations/*.sql; do
  run "$f"
done
run "$here/database_test.sql"
