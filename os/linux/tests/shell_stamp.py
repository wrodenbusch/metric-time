#!/usr/bin/env python3
"""Check the pure-shell emt_stamp of shell/emt.bash (and emt.zsh when zsh exists)
against vectors/vectors.json: every instants row from 1970 on, to the microsecond."""
import json, shutil, subprocess, sys
vec = json.load(open(sys.argv[1]))
rows = [r for r in vec["instants"] if int(r["unix_ns"]) >= 0]
fails = 0
for shell, script in (("bash", "shell/emt.bash"), ("zsh", "shell/emt.zsh")):
    if not shutil.which(shell):
        print(f"SKIP {shell}: not installed"); continue
    lines = []
    for r in rows:
        us_total = int(r["unix_ns"]) // 1000
        lines.append(f"emt_stamp 3 {us_total // 10**6} {us_total % 10**6}; echo; emt_stamp 5 {us_total // 10**6} {us_total % 10**6}; echo; emt_stamp 0 {us_total // 10**6}; echo")
    out = subprocess.run([shell, "-s"], input=f"source {script}\n" + "\n".join(lines) + "\n", capture_output=True, text=True)
    got = out.stdout.split("\n")
    bad = 0
    for i, r in enumerate(rows):
        if got[3 * i: 3 * i + 3] != [r["stamp3"], r["stamp5"], r["date"]]:
            bad += 1
            if bad <= 5: print("FAIL", shell, r["unix_ns"], got[3 * i: 3 * i + 3], [r["stamp3"], r["stamp5"], r["date"]])
    print(f"{shell} emt_stamp: {len(rows)} instants x 3 forms, {bad} failures {out.stderr[:200]}")
    fails += bad
sys.exit(1 if fails else 0)
