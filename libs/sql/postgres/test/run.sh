#!/usr/bin/env bash
# Runs the PostgreSQL test suite in a throwaway container:
#   test/run.sh [postgres-image-tag ...]        default: 17 14
# The container gets a unique name, publishes no port, and is removed on exit.
# Nothing here touches any other container, and nothing sets a clock.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
vectors="${EMT_VECTORS:-$root/vectors/vectors.json}"
[ "$#" -gt 0 ] || set -- 17 14

for tag in "$@"; do
    name="emt-pg-test-$tag-$$-$RANDOM"
    echo "=== postgres:$tag ($name) ==="
    docker run -d --name "$name" -e POSTGRES_PASSWORD=throwaway "postgres:$tag" >/dev/null
    trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
    # one blocking wait for the server (the image restarts it once during initialisation)
    docker exec "$name" sh -c 'for i in $(seq 1 120); do
        if [ -S /var/run/postgresql/.s.PGSQL.5432 ] && psql -U postgres -h 127.0.0.1 -qtAc "select 1" >/dev/null 2>&1; then exit 0; fi
        sleep 0.5; done; exit 1'
    docker cp "$vectors" "$name:/tmp/vectors.json"
    docker cp "$here/../emt.sql" "$name:/tmp/emt.sql"
    docker cp "$here/test.sql" "$name:/tmp/test.sql"
    docker exec "$name" chmod a+r /tmp/vectors.json /tmp/emt.sql /tmp/test.sql
    docker exec "$name" psql -U postgres -qtAc "select version()"
    docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/emt.sql
    docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/test.sql
    # the install script must be idempotent: install again over itself and re-test
    docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/emt.sql
    docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -q -f /tmp/test.sql 2>&1 | tail -1
    docker rm -f "$name" >/dev/null
    trap - EXIT
done
echo "ALL POSTGRES VERSIONS PASSED: $*"
