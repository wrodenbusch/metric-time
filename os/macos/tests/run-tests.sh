#!/bin/sh
# What can be checked about the macOS pieces without a Mac.  Runs on Linux.
#   - the menu-bar plugin's pure-sh arithmetic against the full vectors, under every
#     POSIX shell found (dash, bash, busybox sh, zsh) -- macOS's /bin/sh is bash 3.2 in
#     POSIX mode, which is NOT among them;
#   - the plugin's output shape;
#   - the launchd plist parses as a property list;
#   - the Homebrew formula's Ruby syntax, if ruby is installed.
set -u
cd "$(dirname "$0")/.."
VECTORS=${VECTORS:-../../vectors/vectors.json}
fail=0

python3 - "$VECTORS" "${REFDIR:-../../reference}" <<'PY' || fail=1
import json, shutil, subprocess, sys
sys.path.insert(0, sys.argv[2])
import emt_ref
vec = json.load(open(sys.argv[1]))
rows = [r for r in vec["instants"] if int(r["unix_ns"]) >= 0]
bad_total = 0
shells = [("dash", ["dash"]), ("bash", ["bash"]), ("bash --posix", ["bash", "--posix"]),
          ("busybox sh", ["busybox", "sh"]), ("zsh (sh emulation)", ["zsh", "--emulate", "sh"])]
tested = 0
for name, argv in shells:
    if not shutil.which(argv[0]):
        print(f"SKIP {name}: not installed"); continue
    # source the plugin's functions once, then compute every row in one shell process
    script = "set -- --stamp 0\n" + "".join(
        l for l in open("xbar/emt.30s.sh") if True).split('if [ "${1:-}" = "--stamp" ]')[0]
    script += "\n".join(f"emt_stamp {int(r['unix_ns']) // 10**9}; echo" for r in rows) + "\n"
    # draft 6: the display line and the quarter form for every words row from 1970 on
    wrows = [r for r in vec["words"] if r["week_year"] >= 1970]
    for r in wrows:
        sec = emt_ref.to_unix_ns(r["week_year"], int(r["day"].split()[-1])) // 10**9
        script += f"emt_fields {sec}; emt_words; printf '%s|%s\\n' \"$DISPLAY\" \"$WORDS\"\n"
    out = subprocess.run(argv + ["-s"], input=script, capture_output=True, text=True)
    got = out.stdout.split("\n")
    # the plugin only has whole seconds (date +%s), so the expected reading is the reference's
    # stamp of the vector instant floored to the second; day and week-year are the vector's own
    bad = 0
    for i, r in enumerate(rows):
        want = emt_ref.format_stamp(int(r["unix_ns"]) // 10**9 * 10**9, 3)
        if i >= len(got) or got[i] != want or got[i].split(".")[0] != r["date"]:
            bad += 1
    for j, r in enumerate(wrows):
        k = len(rows) + j
        if k >= len(got) or got[k] != r["display"] + "|" + r["quarter"]:
            bad += 1
            if bad < 5:
                print(f"  FAIL words {r['day']}: {got[k] if k < len(got) else None!r}")
    print(f"{name}: plugin stamp for {len(rows)} instants and display line + words for {len(wrows)} words rows (1970 on), {bad} failures {out.stderr[:200]}")
    bad_total += bad; tested += 1
sys.exit(1 if bad_total or not tested else 0)
PY

out=$(sh xbar/emt.30s.sh)
echo "$out" | head -1 | grep -Eq '^[0-9]{4}@[0-9]{3}\.[0-9]{3} \| font=' && echo "ok plugin title line" || { echo "FAIL plugin title: $out"; fail=1; }
[ "$(echo "$out" | grep -c '^---$')" = 2 ] && echo "ok plugin menu separators" || { echo "FAIL separators"; fail=1; }
[ "$(sh xbar/emt.30s.sh --stamp 1796906937)" = "2026@346.533" ] && echo "ok plugin --stamp" || { echo "FAIL --stamp"; fail=1; }
[ "$(sh xbar/emt.30s.sh --stamp 1798761600)" = "2026@368.000" ] && echo "ok 1 January 2027 is 2026@368" || { echo "FAIL new year"; fail=1; }
[ "$(sh xbar/emt.30s.sh --words 1796906937 | tr '\n' '|')" = "Thursday · week 50 · Q4|the 11th Thursday of Q4 2026|" ] && echo "ok plugin --words" || { echo "FAIL --words: $(sh xbar/emt.30s.sh --words 1796906937)"; fail=1; }
[ "$(sh xbar/emt.30s.sh --words 1798761600 | tr '\n' '|')" = "Friday · leap week|leap Friday 2026|" ] && echo "ok plugin --words in the leap week" || { echo "FAIL --words leap"; fail=1; }

python3 - <<'PY' && echo "ok launchd plist parses" || fail=1
import plistlib
d = plistlib.load(open("launchd/org.earthmetrictime.example-daily.plist", "rb"))
a = d["ProgramArguments"]
assert d["Label"] == "org.earthmetrictime.example-daily" and d["KeepAlive"] is True
assert a[1:5] == ["at", "--wait", "250emt", "--"], a
PY

if command -v ruby >/dev/null 2>&1; then
    ruby -c homebrew/emt.rb >/dev/null && echo "ok Homebrew formula: Ruby syntax" || { echo "FAIL formula syntax"; fail=1; }
else
    echo "SKIP ruby not installed: formula syntax not checked here"
fi
[ "$fail" = 0 ] && echo "macos static tests: all passed" || echo "macos static tests: FAILED"
exit "$fail"
