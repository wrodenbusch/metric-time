#!/usr/bin/env bash
# Batch-protocol driver (PROTOCOL.md) for the PostgreSQL functions in libs/sql/postgres/emt.sql.
# Starts a throwaway postgres container (unique name, no published port, removed on exit), loads the
# library and postgres-batch.sql, bulk-loads the request lines with COPY and answers them in one query.
# Image: $EMT_PG_IMAGE (default postgres:17).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="$here/../../../sql/postgres/emt.sql"
name="emt-cc-pg-$$-$RANDOM"
tmp="$(mktemp -d)"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
cat > "$tmp/in.txt"
docker run -d --name "$name" -e POSTGRES_PASSWORD=throwaway "${EMT_PG_IMAGE:-postgres:17}" >/dev/null
docker exec "$name" sh -c 'for i in $(seq 1 240); do
    if [ -S /var/run/postgresql/.s.PGSQL.5432 ] && psql -U postgres -h 127.0.0.1 -qtAc "select 1" >/dev/null 2>&1; then exit 0; fi
    sleep 0.5; done; exit 1'
docker cp "$lib" "$name:/tmp/emt.sql" >/dev/null
docker cp "$here/postgres-batch.sql" "$name:/tmp/batch.sql" >/dev/null
docker cp "$tmp/in.txt" "$name:/tmp/in.txt" >/dev/null
docker exec "$name" chmod a+r /tmp/emt.sql /tmp/batch.sql /tmp/in.txt
docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/emt.sql >&2
# CSV with delimiter and quote bytes that never occur in a request: every line arrives verbatim.
docker exec -i "$name" psql -U postgres -v ON_ERROR_STOP=1 -qtAX <<'SQL'
\set QUIET on
\i /tmp/batch.sql
CREATE TEMP TABLE req (id bigserial PRIMARY KEY, line text);
\copy req(line) FROM '/tmp/in.txt' WITH (FORMAT csv, DELIMITER E'\x01', QUOTE E'\x02')
SELECT pg_temp.answer(coalesce(line, '')) FROM req ORDER BY id;
SQL
