#!/bin/sh
# Runs inside the test container: starts a virtual X display and the experiment that looks at
# what LibreOffice Calc does with stamp-shaped text (typed, set through the API, imported from CSV).
set -e
Xvfb :99 -screen 0 1280x900x24 -nolisten tcp >/tmp/xvfb.log 2>&1 &
xvfb=$!
trap 'kill $xvfb 2>/dev/null || true' EXIT
export DISPLAY=:99
python3 /w/libs/spreadsheets/test/text_hazards.py
