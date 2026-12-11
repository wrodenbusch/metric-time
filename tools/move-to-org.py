#!/usr/bin/env python3
"""Move the project from earthmetrictime.com to earthmetrictime.org.

Rewrites, in every tracked text file:
  earthmetrictime.com            -> earthmetrictime.org   (URLs, Go module paths, e-mail, metadata)
  com.earthmetrictime / com/earthmetrictime -> org.earthmetrictime / org/earthmetrictime
                                               (JVM/Android/Clojure/Plasma/launchd reverse-DNS names)
and `git mv`s any tracked path containing either name (e.g. the GNOME extension's uuid directory).

Idempotent: a second run changes nothing. Run from anywhere inside the repository:
    python3 tools/move-to-org.py           # apply
    python3 tools/move-to-org.py --check   # list what would change, exit 1 if anything would

Excluded: historical reports (research/reviews/, research/crosscheck-report.md), the downloaded
research archive (research/sources/), and this script itself.
"""
import os
import re
import subprocess
import sys

ROOT = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True,
                      check=True).stdout.strip()
os.chdir(ROOT)

EXCLUDE_PREFIXES = ("research/sources/", "research/reviews/")
EXCLUDE_FILES = {"research/crosscheck-report.md", "tools/move-to-org.py"}

DOMAIN = re.compile(r"earthmetrictime\.com(?![A-Za-z0-9])")
# Also JVM type descriptors such as "Lcom/earthmetrictime/EmtInstant;" in Kotlin .api dumps.
# (there the "L" may itself follow another descriptor letter, e.g. "JLcom/...").
REVERSE = re.compile(r"(?:(?<![A-Za-z0-9])|(?<=L)(?=com/earthmetrictime/))com([./])earthmetrictime(?![A-Za-z0-9])")


def rewrite(text):
    text = DOMAIN.sub("earthmetrictime.org", text)
    return REVERSE.sub(lambda m: "org" + m.group(1) + "earthmetrictime", text)


def excluded(path):
    return path in EXCLUDE_FILES or path.startswith(EXCLUDE_PREFIXES)


def tracked():
    out = subprocess.run(["git", "ls-files", "-z"], capture_output=True, check=True).stdout
    return [p for p in out.decode().split("\0") if p and not excluded(p)]


def main():
    check = "--check" in sys.argv
    changed_files, moved = [], []

    for path in tracked():
        if os.path.islink(path) or not os.path.isfile(path):
            continue
        with open(path, "rb") as f:
            raw = f.read()
        if b"\0" in raw[:8192]:
            continue  # binary
        try:
            text = raw.decode("utf-8")
        except UnicodeDecodeError:
            continue
        new = rewrite(text)
        if new != text:
            changed_files.append(path)
            if not check:
                with open(path, "wb") as f:
                    f.write(new.encode("utf-8"))

    # Paths: move whole directories/files whose path contains the reverse-DNS name.
    for path in tracked():
        new = rewrite(path)  # e.g. emt-clock@earthmetrictime.com/ and com/earthmetrictime/
        if new != path:
            moved.append((path, new))
            if not check:
                os.makedirs(os.path.dirname(new) or ".", exist_ok=True)
                subprocess.run(["git", "mv", "-k", path, new], check=True)
    if not check:
        # Remove directories left empty by the moves.
        for old, _ in moved:
            d = os.path.dirname(old)
            while d and os.path.isdir(d) and not os.listdir(d):
                os.rmdir(d)
                d = os.path.dirname(d)

    print(f"{len(changed_files)} files rewritten, {len(moved)} paths moved"
          + (" (dry run)" if check else ""))
    if check and (changed_files or moved):
        for p in changed_files:
            print("  edit", p)
        for a, b in moved:
            print("  move", a, "->", b)
        sys.exit(1)


if __name__ == "__main__":
    main()
