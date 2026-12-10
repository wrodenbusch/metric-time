#!/usr/bin/env bash
# Runs the :emt_instant attribute-type tests (test/rails_type_test.rb, including the booted
# Rails application) against real database servers:
#   test/run-db.sh            PostgreSQL 17 and MySQL 8.0
# Throwaway containers on a private docker network; every name starts with emt-rails- and is
# removed on exit; no port is published. Nothing else on the machine is touched.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
id="emt-rails-$$-$RANDOM"
net="$id-net"; pg="$id-pg"; my="$id-mysql"
home="${EMT_RUBY_HOME:-/tmp/emt-ruby-home}"; mkdir -p "$home"
cleanup() { docker rm -f "$pg" "$my" >/dev/null 2>&1 || true; docker network rm "$net" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker network create "$net" >/dev/null
docker run -d --name "$pg" --network "$net" --network-alias pg -e POSTGRES_PASSWORD=throwaway -e POSTGRES_DB=emt_test postgres:17 >/dev/null
docker run -d --name "$my" --network "$net" --network-alias mysql -e MYSQL_ROOT_PASSWORD=throwaway -e MYSQL_DATABASE=emt_test mysql:8.0 >/dev/null
# one bounded wait per server (each image restarts its server once while initialising)
docker exec "$pg" sh -c 'for i in $(seq 1 120); do
    if psql -U postgres -h 127.0.0.1 -d emt_test -qtAc "select 1" >/dev/null 2>&1; then exit 0; fi; sleep 0.5; done; exit 1'
docker exec "$my" sh -c 'for i in $(seq 1 240); do
    if mysql -h127.0.0.1 -uroot -pthrowaway emt_test -e "select 1" >/dev/null 2>&1; then exit 0; fi; sleep 0.5; done; exit 1'
docker exec "$pg" psql -U postgres -qtAc "select version()" | cut -d' ' -f1-2
docker exec "$my" mysql -h127.0.0.1 -uroot -pthrowaway -N -B -e "select concat('MySQL ', version())" 2>/dev/null

docker run --rm --name "$id-ruby" --network "$net" -u "$(id -u):$(id -g)" \
    -e HOME=/tmp/home -e GEM_HOME=/tmp/home/gems -e BUNDLE_PATH=/tmp/home/bundle -e BUNDLE_WITH=db \
    -v "$home":/tmp/home -v "$root":/w -w /w/libs/ruby ruby:3.3 sh -c '
        set -e
        bundle install >/tmp/home/bundle-db.log 2>&1 || { tail -30 /tmp/home/bundle-db.log; exit 1; }
        echo "=== PostgreSQL: timestamptz(6) and string columns ==="
        EMT_DATABASE_URL=postgresql://postgres:throwaway@pg/emt_test bundle exec ruby -Ilib -Itest test/rails_type_test.rb
        echo "=== MySQL: datetime(6) and string columns ==="
        EMT_DATABASE_URL=mysql2://root:throwaway@mysql/emt_test EMT_MYSQL_NATIVE=6208 EMT_MYSQL_EXACT=2657 bundle exec ruby -Ilib -Itest test/rails_type_test.rb
    '
echo "RAILS DATABASE TESTS PASSED"
