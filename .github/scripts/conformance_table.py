#!/usr/bin/env python3
"""Writes the "Conformance" section of the root README from .github/workflows/conformance.yml.

    python .github/scripts/conformance_table.py            rewrite README.md in place
    python .github/scripts/conformance_table.py --check    exit 1 if README.md is out of date

The table says what the workflow RUNS on each push. It cannot know whether a run passed; the
badge shows that. Needs PyYAML.
"""
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github" / "workflows" / "conformance.yml"
README = ROOT / "README.md"
BEGIN, END = "<!-- conformance:begin -->", "<!-- conformance:end -->"
REPO = "wrodenbusch/metric-time"
SKIP = {"changes", "vectors"}
OSES = [("ubuntu-latest", "Linux"), ("windows-latest", "Windows"), ("macos-latest", "macOS")]
LABELS = {
    "python": "Python", "js": "JavaScript / TypeScript", "extension": "Browser extension", "go": "Go",
    "rust": "Rust", "cpp": "C++", "dotnet": ".NET", "dotnet-framework": ".NET", "java": "Java",
    "ruby": "Ruby", "php": "PHP", "perl": "Perl", "dart": "Dart", "r": "R", "julia": "Julia",
    "elixir": "Elixir", "swift": "Swift", "sql": "SQL", "c": "C", "kotlin": "Kotlin", "lua": "Lua",
    "haskell": "Haskell", "zig": "Zig", "flutter": "Flutter", "scala": "Scala", "clojure": "Clojure",
    "spreadsheets": "Spreadsheets (LibreOffice Calc; Excel untested)",
}
WHERE = {
    "python": "libs/python", "js": "libs/js", "extension": "apps/browser-extension", "go": "libs/go",
    "rust": "libs/rust", "cpp": "libs/cpp", "dotnet": "libs/dotnet", "dotnet-framework": "libs/dotnet",
    "java": "libs/java", "ruby": "libs/ruby", "php": "libs/php", "perl": "libs/perl", "dart": "libs/dart",
    "r": "libs/r", "julia": "libs/julia", "elixir": "libs/elixir", "swift": "libs/swift", "sql": "libs/sql",
    "c": "libs/c", "kotlin": "libs/kotlin", "lua": "libs/lua", "haskell": "libs/haskell", "zig": "libs/zig",
    "flutter": "libs/flutter", "scala": "libs/scala", "clojure": "libs/clojure", "spreadsheets": "libs/spreadsheets",
}
# what a matrix value means, in words, per job
DETAIL = {
    "python": lambda m: "Python " + m["python"], "js": lambda m: "Node " + m["node"],
    "java": lambda m: "JDK " + m["java"], "ruby": lambda m: "Ruby " + m["ruby"],
    "php": lambda m: "PHP " + m["php"], "julia": lambda m: "Julia " + m["julia"],
    "cpp": lambda m: {"gcc": "GCC (with the date, Abseil, Boost and Qt adapters)", "apple-clang": "Apple Clang", "msvc": "MSVC"}[m["compiler"]],
    "c": lambda m: {"gcc": "GCC", "apple-clang": "Apple Clang", "msvc": "MSVC (CMake build only)"}[m["compiler"]],
    "lua": lambda m: "5.4, 5.3, 5.1, LuaJIT" if m["os"].startswith("ubuntu") else "Homebrew's Lua and LuaJIT",
    "go": lambda m: "Go " + m["go"] + (" (with PostgreSQL adapter tests)" if m["os"].startswith("ubuntu") else ""),
    "elixir": lambda m: "1.18 / OTP 27" + (" (with Ecto/PostgreSQL tests)" if m["os"].startswith("ubuntu") else "") if not m["os"].startswith("macos") else "Homebrew's Elixir",
    "rust": lambda m: "stable" + (" (all features, sqlx/diesel database tests, WebAssembly build)" if m["os"].startswith("ubuntu") else " (default and no-default features)"),
    "perl": lambda m: "Strawberry Perl (adapter tests allowed to fail)" if m["os"].startswith("windows") else "system perl",
}
FIXED = {  # jobs without a matrix dimension worth naming: what runs there
    "extension": "Chromium (tests), Firefox (lint and install only)", "dotnet": ".NET 8",
    "dotnet-framework": ".NET Framework 4.8 (vectors only, through the netstandard2.0 build)", "dart": "stable",
    "r": "release", "swift": "6.x", "kotlin": "JDK 21", "haskell": "GHC 9.14", "zig": "0.17.1", "flutter": "Flutter 3.44 (widget and golden tests, headless)", "sql": "PostgreSQL 17 and 14, MySQL 8.0, MariaDB 11.4, SQL Server 2022, SQLite",
    "scala": "Scala 3.3, JDK 17", "clojure": "Clojure 1.12, JDK 21", "spreadsheets": "LibreOffice Calc",
}


# combinations another workflow runs instead of this one: (job, os) -> what to say
ELSEWHERE = {
    ("c", "windows-latest"): "MSVC and MinGW, in `os.yml`",
}


def legs(job_id, job):
    """-> list of (os, detail, experimental)"""
    experimental = bool(job.get("continue-on-error"))
    matrix = (job.get("strategy") or {}).get("matrix")
    if not matrix:
        return [(job["runs-on"], FIXED.get(job_id, ""), experimental)]
    combos = []
    axes = {k: v for k, v in matrix.items() if k != "include"}
    if axes:
        keys = list(axes)
        def expand(i, current):
            if i == len(keys):
                combos.append(dict(current))
                return
            for value in axes[keys[i]]:
                current[keys[i]] = value
                expand(i + 1, current)
        expand(0, {})
    combos += [dict(entry) for entry in matrix.get("include", [])]
    out = []
    for combo in combos:
        detail = DETAIL[job_id](combo) if job_id in DETAIL else FIXED.get(job_id, "")
        out.append((combo["os"], detail, experimental))
    return out


def table():
    workflow = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))
    rows = {}
    for job_id, job in workflow["jobs"].items():
        if job_id in SKIP:
            continue
        key = (LABELS[job_id], WHERE[job_id])
        cells = rows.setdefault(key, {os: [] for os, _ in OSES})
        for os, detail, experimental in legs(job_id, job):
            os = "ubuntu-latest" if os.startswith("ubuntu-") else os  # pinned Ubuntu images are still Linux
            cells[os].append(detail + (" (experimental: allowed to fail)" if experimental else ""))
    lines = ["| Library | " + " | ".join(name for _, name in OSES) + " |", "|---|" + "---|" * len(OSES)]
    for (label, where), cells in rows.items():
        row = []
        for os, _ in OSES:
            seen = list(dict.fromkeys(cells[os]))
            job_id = next((j for j, lab in LABELS.items() if lab == label and WHERE[j] == where), None)
            fallback = ELSEWHERE.get((job_id, os), "not run")
            row.append("; ".join(seen) if seen else fallback)
        lines.append(f"| {label} (`{where}`) | " + " | ".join(row) + " |")
    return "\n".join(lines)


def section():
    return f"""{BEGIN}
## Conformance

[![conformance](https://github.com/{REPO}/actions/workflows/conformance.yml/badge.svg)](https://github.com/{REPO}/actions/workflows/conformance.yml)

Every push runs each library's own test suite against `vectors/vectors.json` on GitHub's hosted
runners, and regenerates the vectors from the reference implementation to check that the
committed file is what the reference produces. A change inside one library runs that library; a
change to `SPEC.md`, `reference/` or `vectors/` runs all of them.

This table is generated from `.github/workflows/conformance.yml`. Each entry is a combination
the workflow runs on every push, and every one of them must pass for the badge to be green,
except those marked "allowed to fail", which run but do not count. So the badge, not the table,
tells you whether they pass today. "not run" means nobody has tried that combination here.
`apps/apple`, `apps/android` and `os/` have their own workflows.

{table()}
{END}"""


def main():
    text = README.read_text(encoding="utf-8")
    new = section()
    if BEGIN in text and END in text:
        updated = re.sub(re.escape(BEGIN) + r".*?" + re.escape(END), lambda _: new, text, flags=re.S)
    else:
        marker = "\nWebsite: https://earthmetrictime.com"
        updated = text.replace(marker, "\n" + new + "\n" + marker, 1) if marker in text else text.rstrip("\n") + "\n\n" + new + "\n"
    if "--check" in sys.argv:
        if updated != text:
            print("README.md's Conformance section is out of date: run .github/scripts/conformance_table.py")
            return 1
        print("README.md's Conformance section matches the workflow")
        return 0
    README.write_text(updated, encoding="utf-8")
    print(table())
    return 0


if __name__ == "__main__":
    sys.exit(main())
