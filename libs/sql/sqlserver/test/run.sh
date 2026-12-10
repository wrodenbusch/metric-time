#!/usr/bin/env bash
# Runs the SQL Server test suite in a throwaway container:
#   test/run.sh [image-tag]        default: 2022-latest
# Unique container name, no published port, removed on exit. Touches no other container and
# never sets a clock. Needs docker, and iconv or python3 on the host (to hand the UTF-8 vectors
# to SQL Server as UTF-16).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
vectors="${EMT_VECTORS:-$root/vectors/vectors.json}"
tag="${1:-2022-latest}"
name="emt-mssql-test-$$-$RANDOM"
pw="Emt-throwaway-$RANDOM-x9A"
tmp="$(mktemp -d)"
trap 'docker rm -f "$name" >/dev/null 2>&1 || true; rm -r "$tmp"' EXIT

# OPENROWSET(BULK ... SINGLE_NCLOB) wants UTF-16LE with a byte-order mark
printf '\377\376' > "$tmp/vectors16.json"
if command -v iconv >/dev/null 2>&1; then
    iconv -f UTF-8 -t UTF-16LE "$vectors" >> "$tmp/vectors16.json"
else
    python3 -c 'import sys; sys.stdout.buffer.write(open(sys.argv[1], encoding="utf-8").read().encode("utf-16-le"))' "$vectors" >> "$tmp/vectors16.json"
fi

docker run -d --name "$name" -e ACCEPT_EULA=Y -e MSSQL_SA_PASSWORD="$pw" -e MSSQL_PID=Developer \
    "mcr.microsoft.com/mssql/server:$tag" >/dev/null
sqlcmd() { docker exec "$name" /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$pw" -C -b -I "$@"; }
# one blocking wait for the server
docker exec "$name" sh -c "for i in \$(seq 1 120); do
    /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P '$pw' -C -b -Q 'SELECT 1' >/dev/null 2>&1 && exit 0; sleep 1; done; exit 1"
docker cp "$tmp/vectors16.json" "$name:/tmp/vectors16.json"
docker cp "$here/../emt.sql" "$name:/tmp/emt.sql"
docker cp "$here/test.sql" "$name:/tmp/test.sql"
docker exec -u 0 "$name" chmod a+r /tmp/vectors16.json /tmp/emt.sql /tmp/test.sql
sqlcmd -h -1 -W -Q "SET NOCOUNT ON; SELECT CAST(SERVERPROPERTY('ProductVersion') AS varchar(40)) + ' ' + CAST(SERVERPROPERTY('Edition') AS varchar(60)); CREATE DATABASE emt_test_db;"
sqlcmd -d emt_test_db -i /tmp/emt.sql
sqlcmd -d emt_test_db -i /tmp/test.sql
# the install script must be re-runnable: install again over itself and re-test
sqlcmd -d emt_test_db -i /tmp/emt.sql
sqlcmd -d emt_test_db -i /tmp/test.sql | tail -1
