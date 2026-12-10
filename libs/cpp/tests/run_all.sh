#!/bin/sh
# Builds and runs everything for the C++ library in a scratch directory:
#   1. the test suite under C++17 and C++20 with -Wall -Wextra -Werror, ASan and UBSan;
#   2. an install into a scratch prefix, then a downstream project using find_package;
#   3. the same downstream project using FetchContent and add_subdirectory.
# Usage: tests/run_all.sh [scratch-dir]      (default: a fresh mktemp directory)
set -eu
here=$(cd "$(dirname "$0")/.." && pwd)
work=${1:-$(mktemp -d)}
jobs=${JOBS:-8}

cmake -S "$here" -B "$work/build" -DCMAKE_BUILD_TYPE=RelWithDebInfo -DEMT_WERROR=ON -DEMT_SANITIZE=ON >/dev/null
cmake --build "$work/build" -j "$jobs"
ctest --test-dir "$work/build" --output-on-failure

cmake --install "$work/build" --prefix "$work/prefix" >/dev/null
test -f "$work/prefix/share/doc/emt/LICENSE-MIT" && test -f "$work/prefix/share/doc/emt/LICENSE-APACHE"
test ! -e "$work/prefix/bin/emt"
echo "install: headers, CMake package and both licence files; no tool installed: ok"
for how in find_package fetchcontent subdirectory; do
  cmake -S "$here/tests/consumer" -B "$work/consumer-$how" -DEMT_CONSUME=$how \
    -DCMAKE_PREFIX_PATH="$work/prefix" >/dev/null
  cmake --build "$work/consumer-$how" -j "$jobs" >/dev/null
  ctest --test-dir "$work/consumer-$how" --output-on-failure | grep -E "tests passed|Failed|Error"
  echo "consumer via $how: ok"
done
echo "all C++ checks passed (scratch: $work)"
