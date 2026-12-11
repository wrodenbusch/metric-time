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

# the installer's list of its own functions must be exactly the functions it creates
created="$(grep -oP '^CREATE FUNCTION emt\.\K[a-z_0-9]+' "$here/../emt.sql" | sort)"
listed="$(sed -n '/^INSERT @own (name) VALUES/,/;$/p' "$here/../emt.sql" | grep -oP "\(N'\K[a-z_0-9]+" | sort)"
if [ "$created" != "$listed" ]; then
    echo "FAIL installer list differs from the functions created:"; diff <(echo "$listed") <(echo "$created") || true; exit 1
fi
echo "ok   installer list names exactly the $(echo "$created" | wc -l) functions the script creates"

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

# should-fix 3 (review): the installer leaves everything else in schema emt alone, and refuses
# before dropping anything when an object of the user's depends on its functions.
sqlcmd -Q "CREATE DATABASE emt_foreign_db;"
sqlcmd -d emt_foreign_db -Q "EXEC (N'CREATE SCHEMA emt'); EXEC (N'CREATE FUNCTION emt.my_own_fn() RETURNS int AS BEGIN RETURN 42; END');"
sqlcmd -d emt_foreign_db -i /tmp/emt.sql >/dev/null
sqlcmd -d emt_foreign_db -i /tmp/emt.sql >/dev/null
sqlcmd -d emt_foreign_db -h -1 -W -Q "SET NOCOUNT ON; IF emt.my_own_fn() <> 42 OR emt.stamp_ns(0, 3) <> '1970@003.000' THROW 50001, 'FAIL foreign function', 1; PRINT 'ok   a function of the user''s in schema emt survives two installs';"
sqlcmd -d emt_foreign_db -Q "CREATE TABLE dbo.keep (ns decimal(38, 0), s AS emt.stamp_ns(ns, 3) PERSISTED);"
before="$(sqlcmd -d emt_foreign_db -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt')")"
if out="$(sqlcmd -d emt_foreign_db -i /tmp/emt.sql 2>&1)"; then echo "FAIL install should refuse while dbo.keep depends on emt"; exit 1; fi
echo "$out" | grep -q 'emt: nothing was changed: \[dbo\]\.\[keep\]' || { echo "FAIL unexpected message: $out"; exit 1; }
after="$(sqlcmd -d emt_foreign_db -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.objects WHERE schema_id = SCHEMA_ID(N'emt')")"
[ "$before" = "$after" ] || { echo "FAIL the refused install dropped objects ($before -> $after)"; exit 1; }
echo "ok   install refuses, dropping nothing ($after objects kept), while a computed column depends on emt"

# How far does error 245 from a strict function reach outside TRY...CATCH? (reported in README)
out="$(docker exec "$name" /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -P "$pw" -C -I -d emt_test_db \
    -Q "SELECT emt.parse_ns(N'nope') AS a; PRINT 'next statement in the same batch ran';" 2>&1 || true)"
echo "$out" | grep -q 'Msg 245' || { echo "FAIL expected error 245, got: $out"; exit 1; }
if echo "$out" | grep -q 'next statement in the same batch ran'; then
    echo "note error 245 ends only the statement: the rest of the batch runs"
else
    echo "note error 245 aborts the whole batch: the following statement did not run"
fi
echo "ALL SQL SERVER CHECKS PASSED"
