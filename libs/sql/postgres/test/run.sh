#!/usr/bin/env bash
# Runs the PostgreSQL test suite in a throwaway container:
#   test/run.sh [postgres-image-tag ...]        default: 17 14
# The container gets a unique name, publishes no port, and is removed on exit.
# Nothing here touches any other container, and nothing sets a clock.
#
# Per server version:
#   1. the installer refuses a pre-existing schema "emt" owned by another role (review should-fix 6)
#   2. the plain script: install, test.sql, install again over itself, test.sql again
#   3. a role without superuser can call the functions (review should-fix 5)
#   4. the extension: control file and sql/emt--0.1.0.sql copied into the server's extension
#      directory, CREATE EXTENSION emt in a fresh database (by a superuser and, as a trusted
#      extension, by a database owner without superuser), test.sql there
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
pg="$(cd "$here/.." && pwd)"
root="$(cd "$here/../../../.." && pwd)"
vectors="${EMT_VECTORS:-$root/vectors/vectors.json}"
[ "$#" -gt 0 ] || set -- 17 14

# the extension script must be the one generated from the current emt.sql
tmp="$(mktemp -d)"
cp "$pg/emt.sql" "$pg/gen-extension.sh" "$tmp/"
"$tmp/gen-extension.sh" 0.1.0
if ! cmp -s "$tmp/sql/emt--0.1.0.sql" "$pg/sql/emt--0.1.0.sql"; then
    echo "FAIL: sql/emt--0.1.0.sql is stale; run ./gen-extension.sh (or make sql/emt--0.1.0.sql)" >&2
    rm -rf "$tmp"; exit 1
fi
rm -rf "$tmp"
echo "ok   sql/emt--0.1.0.sql is up to date with emt.sql"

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
    docker cp "$pg/emt.sql" "$name:/tmp/emt.sql"
    docker cp "$here/test.sql" "$name:/tmp/test.sql"
    docker exec "$name" chmod a+r /tmp/vectors.json /tmp/emt.sql /tmp/test.sql
    q() { docker exec "$name" psql -U postgres -v ON_ERROR_STOP=1 -qtA "$@"; }
    q -c "select version()"

    # 1. refuse to adopt someone else's schema
    q -c "CREATE ROLE emt_other NOLOGIN;"
    q -c "CREATE DATABASE emt_owncheck;"
    q -d emt_owncheck -c "CREATE SCHEMA emt AUTHORIZATION emt_other;"
    if out="$(q -d emt_owncheck -f /tmp/emt.sql 2>&1)"; then
        echo "FAIL: installed into a schema owned by another role" >&2; exit 1
    fi
    echo "$out" | grep -q 'already exists and is owned by role emt_other' \
        || { echo "FAIL: unexpected installer error: $out" >&2; exit 1; }
    [ "$(q -d emt_owncheck -c "select count(*) from pg_proc where pronamespace = 'emt'::regnamespace")" = 0 ] \
        || { echo "FAIL: functions were left in the foreign schema" >&2; exit 1; }
    echo "ok   installer refuses a schema emt owned by another role, and leaves nothing behind"

    # 2. plain script
    q -f /tmp/emt.sql
    q -f /tmp/test.sql
    q -f /tmp/emt.sql            # idempotent: install again over itself and re-test
    q -f /tmp/test.sql 2>&1 | tail -1

    # 3. an ordinary role can use the functions
    q -c "CREATE ROLE emt_app LOGIN NOSUPERUSER;"
    got="$(q -c "SET ROLE emt_app; SELECT emt.stamp(timestamptz '2026-12-10 12:48:57.6+00', 3) || ' ' || emt.words(2026, 346);")"
    [ "$got" = "2026@346.534 the 11th Thursday of Q4 2026" ] || { echo "FAIL: emt_app got '$got'" >&2; exit 1; }
    echo "ok   a role without superuser calls emt.stamp and emt.words (USAGE on schema emt granted to PUBLIC)"

    # 4. the extension
    ext="$(docker exec "$name" pg_config --sharedir)/extension"
    docker cp "$pg/emt.control" "$name:$ext/emt.control"
    docker cp "$pg/sql/emt--0.1.0.sql" "$name:$ext/emt--0.1.0.sql"
    docker exec -u root "$name" chmod a+r "$ext/emt.control" "$ext/emt--0.1.0.sql"
    q -c "CREATE DATABASE emt_ext;"
    q -d emt_ext -c "CREATE EXTENSION emt;"
    [ "$(q -d emt_ext -c "select extversion from pg_extension where extname = 'emt'")" = "0.1.0" ] \
        || { echo "FAIL: extension version" >&2; exit 1; }
    q -d emt_ext -f /tmp/test.sql 2>&1 | tail -1
    q -d emt_ext -c "DROP EXTENSION emt;"
    q -d emt_ext -c "CREATE EXTENSION emt;"
    [ "$(q -d emt_ext -c "SET ROLE emt_app; SELECT emt.date(timestamptz '2027-01-01 00:00+00')")" = "2026@368" ] \
        || { echo "FAIL: extension not usable by emt_app" >&2; exit 1; }
    echo "ok   CREATE EXTENSION emt (0.1.0): suite passes; drop/create; usable by an ordinary role"
    # trusted extension: a database owner without superuser may create it
    q -c "CREATE ROLE emt_dbowner LOGIN NOSUPERUSER;"
    q -c "CREATE DATABASE emt_ext2 OWNER emt_dbowner;"
    docker exec "$name" psql -U emt_dbowner -d emt_ext2 -v ON_ERROR_STOP=1 -qtA -c "CREATE EXTENSION emt;"
    [ "$(docker exec "$name" psql -U emt_dbowner -d emt_ext2 -qtA -c "SELECT emt.stamp(timestamptz '2026-12-10 12:48:57.6+00', 3)")" = "2026@346.534" ] \
        || { echo "FAIL: trusted extension" >&2; exit 1; }
    echo "ok   trusted: a non-superuser database owner runs CREATE EXTENSION emt"

    docker rm -f "$name" >/dev/null
    trap - EXIT
done
echo "ALL POSTGRES VERSIONS PASSED: $*"
