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
    docker rm -f "$name" >/dev/null
    trap - EXIT
done
echo "ALL SERVERS PASSED: $*"
