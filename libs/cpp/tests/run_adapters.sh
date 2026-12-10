#!/bin/sh
# Builds and runs the tests of the optional adapter headers. All four libraries must be
# installed (Howard Hinnant's date, Abseil, Boost.DateTime, Qt 6 Core); on Debian:
#   apt-get install g++ cmake make libhowardhinnant-date-dev libabsl-dev libboost-date-time-dev qt6-base-dev tzdata
# Usage: tests/run_adapters.sh [scratch-dir]
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=${1:-$(mktemp -d)}
cmake -S "$here" -B "$work/adapters" -DCMAKE_BUILD_TYPE=RelWithDebInfo -DEMT_BUILD_TESTS=OFF -DEMT_BUILD_TOOLS=OFF \
  -DEMT_BUILD_ADAPTER_TESTS=ON -DEMT_REQUIRE_ALL_ADAPTERS=ON -DEMT_WERROR=ON -DEMT_SANITIZE=ON >/dev/null
cmake --build "$work/adapters" -j "${JOBS:-8}"
ctest --test-dir "$work/adapters" --output-on-failure -V | grep -E "vector instants|rows also|resolution|tests passed|Failed|FAIL|not run" 
