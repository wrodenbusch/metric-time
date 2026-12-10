#!/usr/bin/env bash
# Batch-protocol driver (PROTOCOL.md) for the MySQL / MariaDB functions in libs/sql/mysql/emt.sql.
# Starts a throwaway server container (unique name, no published port, removed on exit), loads the
# library and mysql-batch.sql, inserts the request lines as hex literals (byte-exact) and answers them
# in one query. Image: $EMT_MYSQL_IMAGE (default mysql:8.0; mariadb:11.4 also works).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
lib="$here/../../../sql/mysql/emt.sql"
image="${EMT_MYSQL_IMAGE:-mysql:8.0}"
name="emt-cc-mysql-$$-$RANDOM"
tmp="$(mktemp -d)"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$tmp"' EXIT
python3 -c '
import sys
lines = sys.stdin.buffer.read().split(b"\n")[:-1]
out = sys.stdout
out.write("SET NAMES utf8mb4;\nCREATE TABLE cc_req (id INT PRIMARY KEY, line TEXT CHARACTER SET utf8mb4 COLLATE utf8mb4_bin);\n")
for k in range(0, len(lines), 2000):
    out.write("INSERT INTO cc_req VALUES " + ",".join(
        f"({k + i},CONVERT(X\x27{l.hex()}\x27 USING utf8mb4))" for i, l in enumerate(lines[k:k + 2000])) + ";\n")
' > "$tmp/load.sql"
docker run -d --name "$name" -e MYSQL_ROOT_PASSWORD=throwaway -e MYSQL_DATABASE=emt_cc \
    -e MARIADB_ROOT_PASSWORD=throwaway -e MARIADB_DATABASE=emt_cc "$image" \
    --log-bin-trust-function-creators=1 --max-allowed-packet=256M >/dev/null
cli="$(docker exec "$name" sh -c 'command -v mariadb || command -v mysql')"
docker exec "$name" sh -c "for i in \$(seq 1 240); do
    if $cli -h127.0.0.1 -uroot -pthrowaway -e 'select 1' >/dev/null 2>&1; then exit 0; fi; sleep 0.5; done; exit 1"
docker cp "$lib" "$name:/tmp/emt.sql" >/dev/null
docker cp "$here/mysql-batch.sql" "$name:/tmp/batch.sql" >/dev/null
docker cp "$tmp/load.sql" "$name:/tmp/load.sql" >/dev/null
docker exec -u root "$name" chmod a+r /tmp/emt.sql /tmp/batch.sql /tmp/load.sql
q() { docker exec "$name" sh -c "$cli -h127.0.0.1 -uroot -pthrowaway --default-character-set=utf8mb4 --max-allowed-packet=256M -N -B -r emt_cc $1" 2> >(grep -v 'Using a password' >&2); }
q "< /tmp/emt.sql" >&2
q "< /tmp/batch.sql" >&2
q "< /tmp/load.sql" >&2
q "-e 'SELECT cc_answer(line) FROM cc_req ORDER BY id'"
