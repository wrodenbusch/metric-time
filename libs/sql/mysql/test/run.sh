#!/usr/bin/env bash
# Runs the test suite in a throwaway container:   test/run.sh [image ...]
#   default: mysql:8.0 mariadb:11.4     (a bare tag such as 8.0 means mysql:8.0)
# Unique container name, no published port, removed on exit. Touches no other container.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../../.." && pwd)"
vectors="${EMT_VECTORS:-$root/vectors/vectors.json}"
[ "$#" -gt 0 ] || set -- mysql:8.0 mariadb:11.4

for image in "$@"; do
    case "$image" in *:*) ;; *) image="mysql:$image" ;; esac
    name="emt-mysql-test-$$-$RANDOM"
    echo "=== $image ($name) ==="
    docker run -d --name "$name" -e MYSQL_ROOT_PASSWORD=throwaway -e MYSQL_DATABASE=emt_test \
        -e MARIADB_ROOT_PASSWORD=throwaway -e MARIADB_DATABASE=emt_test "$image" \
        --log-bin-trust-function-creators=1 --max-allowed-packet=256M >/dev/null
    trap 'docker rm -f "$name" >/dev/null 2>&1 || true' EXIT
    # the MariaDB image ships the client as `mariadb`, the MySQL image as `mysql`
    cli="$(docker exec "$name" sh -c 'command -v mariadb || command -v mysql')"
    # one blocking wait: the image starts a temporary server first, so wait for TCP on 3306
    docker exec "$name" sh -c "for i in \$(seq 1 240); do
        if $cli -h127.0.0.1 -uroot -pthrowaway -e 'select 1' >/dev/null 2>&1; then exit 0; fi; sleep 0.5; done; exit 1"
    docker exec -u root "$name" mkdir -p /var/lib/mysql-files
    docker cp "$vectors" "$name:/var/lib/mysql-files/vectors.json"
    docker cp "$here/../emt.sql" "$name:/tmp/emt.sql"
    docker cp "$here/test.sql" "$name:/tmp/test.sql"
    docker exec -u root "$name" chmod a+rx /var/lib/mysql-files
    docker exec -u root "$name" chmod a+r /var/lib/mysql-files/vectors.json
    run() { docker exec "$name" sh -c "$cli -h127.0.0.1 -uroot -pthrowaway --default-character-set=utf8mb4 --max-allowed-packet=256M -N -B emt_test < $1" 2>&1 | { grep -v 'Using a password' || true; }; }
    docker exec "$name" "$cli" -h127.0.0.1 -uroot -pthrowaway -N -B -e "select version()" 2>/dev/null
    run /tmp/emt.sql
    run /tmp/emt.sql          # idempotent: installs over itself
    run /tmp/test.sql
    # Regression tests for the 2026-12-10 review. A second database is installed by a throwaway
    # account whose session runs under NO_BACKSLASH_ESCAPES and ANSI_QUOTES (stored routines keep
    # the sql_mode they were created under); the account is then dropped (the functions are
    # SQL SECURITY INVOKER, so they must keep working), and the whole suite runs again there.
    sql() { docker exec "$name" "$cli" -h127.0.0.1 -uroot -pthrowaway -N -B -e "$1" 2>&1 | { grep -v 'Using a password' || true; }; }
    sql "CREATE DATABASE emt_test2; CREATE USER 'emt_installer'@'%' IDENTIFIED BY 'throwaway2';
         GRANT CREATE ROUTINE, ALTER ROUTINE ON emt_test2.* TO 'emt_installer'@'%';"
    docker exec "$name" sh -c "{ echo \"SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES,ANSI_QUOTES';\"; cat /tmp/emt.sql; echo 'SELECT @@SESSION.sql_mode;'; } \
        | $cli -h127.0.0.1 -uemt_installer -pthrowaway2 --default-character-set=utf8mb4 -N -B emt_test2" 2>&1 | { grep -v 'Using a password' || true; } \
        | sed 's/^/installer session sql_mode restored to: /'
    sql "DROP USER 'emt_installer'@'%'"
    # a caller holding nothing but EXECUTE on the database
    sql "CREATE USER 'emt_caller'@'%' IDENTIFIED BY 'throwaway3'; GRANT EXECUTE ON emt_test2.* TO 'emt_caller'@'%';"
    got="$(docker exec "$name" "$cli" -h127.0.0.1 -uemt_caller -pthrowaway3 --default-character-set=utf8mb4 -N -B emt_test2 \
        -e "SELECT CONCAT(emt_stamp(emt_parse('2026@346.534'), 3), ' | ', emt_words(emt_parse('2026@346'), 'quarter'))" 2>&1 | grep -v 'Using a password')"
    [ "$got" = "2026@346.534 | the 11th Thursday of Q4 2026" ] || { echo "FAIL EXECUTE-only caller after the installer was dropped: $got"; exit 1; }
    echo "ok   EXECUTE-only caller, installer account dropped: $got"
    docker exec "$name" sh -c "$cli -h127.0.0.1 -uroot -pthrowaway --default-character-set=utf8mb4 --max-allowed-packet=256M -N -B emt_test2 < /tmp/test.sql" 2>&1 \
        | { grep -v 'Using a password' || true; } | tail -3
    docker rm -f "$name" >/dev/null
    trap - EXIT
done
echo "ALL SERVERS PASSED: $*"
