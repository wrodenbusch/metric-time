#!/usr/bin/env bash
# One command to verify the spreadsheet formulas with a real LibreOffice Calc, headless, in docker:
#
#   libs/spreadsheets/test/run.sh             run every check
#   libs/spreadsheets/test/run.sh --workbook  also rebuild workbook/emt-demo.ods and .xlsx
#
# Builds a local test image (debian + libreoffice-calc) on first use. The container has a unique
# name, publishes no port and is removed afterwards. Nothing is installed on the host and nothing
# touches a clock. CSV exports and the generated sheets are left in $EMT_OUT (default: a new
# directory under /tmp) for inspection.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../../.." && pwd)"
image="emt-libreoffice-test:1"
out="${EMT_OUT:-$(mktemp -d /tmp/emt-sheets-XXXXXX)}"
mkdir -p "$out"

python3 "$here/../gen/emt_formulas.py" "$out" >/dev/null
for f in formulas.md excel-lambdas.txt; do
    cmp -s "$out/$f" "$here/../$f" || { echo "FAIL $f is stale: run gen/emt_formulas.py"; exit 1; }
done
echo "ok   formulas.md and excel-lambdas.txt match the generator"

docker image inspect "$image" >/dev/null 2>&1 || docker build -q -t "$image" "$here" >/dev/null
run() {
    docker run --rm --name "emt-sheets-$$-$RANDOM" -u "$(id -u):$(id -g)" -e HOME=/tmp/home \
        -e EMT_ROOT=/w -e EMT_OUT=/out -v "$root":/w:ro -v "$out":/out "$image" "$@"
}
run python3 /w/libs/spreadsheets/test/lo_test.py
run sh /w/libs/spreadsheets/test/text_hazards.sh
if [ "${1:-}" = "--workbook" ]; then
    run python3 /w/libs/spreadsheets/gen/build_workbook.py
    mkdir -p "$here/../workbook"
    cp "$out/emt-demo.ods" "$out/emt-demo.xlsx" "$here/../workbook/"
    echo "ok   workbook/emt-demo.ods and workbook/emt-demo.xlsx rebuilt"
fi
echo "output kept in $out"
