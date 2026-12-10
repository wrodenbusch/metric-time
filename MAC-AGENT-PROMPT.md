# Prompt for an agent on a Mac

Paste everything below the line into a coding agent (Claude Code or similar) running on a Mac with Xcode
installed. It tests the parts of Earth Metric Time that GitHub's headless Mac runners could not.

---

You are testing the Apple and macOS parts of Earth Metric Time, a decimal clock and calendar
(`2026@346.534` = week-year 2026, day 346, 53.4% of the UTC day elapsed; `534emt` is the time alone).
Everything was written on Linux by AI agents and so far has only been compiled and run on GitHub's
headless macOS runners and in simulators. Your job is to find out what actually works on this Mac and on
any real iPhone or Apple Watch paired to it, fix what is clearly broken, and report precisely.

## Setup

1. `git clone https://github.com/wrodenbusch/metric-time.git && cd metric-time`
   (or `git pull` if it is already cloned). Work on a new branch: `git checkout -b mac-test-$(date +%Y%m%d)`.
2. Read, in this order: `SPEC.md` (short), `apps/apple/STATUS.md`, `apps/apple/BUILD-ON-MAC.md` (its
   numbered checklist is your main task list), `apps/apple/DESIGN.md`, `os/macos/STATUS.md`,
   `os/cli/README.md`.
3. Record the environment: `sw_vers`, `xcodebuild -version`, `swift --version`, chip (`uname -m`),
   and which physical devices are connected (`xcrun xctrace list devices`).

## Rules

- **Ask the human before changing this Mac's clock, every time.** Setting the clock is part of the test,
  but this is their computer. When they agree: note whether network time is on
  (`sudo systemsetup -getusingnetworktime`), step the clock by a small amount (a few minutes) with the
  project's own tool, read it back with both `emt` and `date -u`, then restore it and turn network time
  back on if it was on. Confirm the clock is correct before you finish.
- Do not install anything system-wide without saying what and why; prefer Homebrew for tools
  (`brew install xcodegen` is expected).
- Do not sign with, or create, any certificate or provisioning profile unless the human asks you to and
  chooses the team. Use automatic signing with their personal team only if they say so.
- Do not publish anything (App Store, TestFlight, Homebrew tap, package registries).
- Commit fixes in small commits with clear messages. Never force-push. Never push to `main`.

## What to test

**A. Swift library and the apps' shared code** — `cd libs/swift && swift test` (expect 54 tests, 0 failures;
it loads `vectors/vectors.json`), then `cd apps/apple/EMTKit && swift test` (expect 39 tests, 0 failures).
Also check by eye that the apps show weeks and quarters counted from 1 ("Thursday · week 50 · Q4") and the
date in words underneath ("the 11th Thursday of Q4 2026"); the screenshots in `apps/apple/screenshots/` are
older and still show 0-based labels — replace them with fresh ones from this Mac.

**B. Apple apps** (follow `apps/apple/BUILD-ON-MAC.md`): generate the project with XcodeGen, build and run
on the iPhone and Apple Watch simulators, and the Mac menu-bar app natively. Then, beyond what CI could do:
1. **On a real iPhone** (if one is connected and the human agrees to signing with their team): install the
   app; add the small, medium, Lock Screen and StandBy widgets; leave them for at least 15 minutes and record
   whether the reading stays correct (compare with `emt` on the Mac), how often it updates, and when it drops
   to the coarser fallback (two digits, one digit, date only). This answers the project's biggest open
   question: whether iOS keeps up with a reading that changes every 86.4 seconds.
2. **On a real Apple Watch** (if paired): the watch app, each complication family on a watch face, the
   Smart Stack widget; same 15-minute observation; check the 40/41 mm layout if that is the size.
3. **VoiceOver**: turn it on and record what it actually says for the clock face; it should say e.g.
   "five thirty-four E M T".
4. **Mac menu-bar app**: it should tick on its own; open the panel; check Dark/Light; test the
   converter. Press **Set Clock** only after asking the human (see Rules), and check the administrator
   prompt, the result and the restore.
5. **Mac desktop widget**: needs signing; only if the human agrees.
6. Work through every remaining item on the `BUILD-ON-MAC.md` checklist and mark each one
   settled / still open.

**C. macOS command-line and integrations** (`os/macos/STATUS.md` has a numbered script — follow it as
literally as you can and note anywhere it is wrong):
1. Build `libs/c` and `os/cli` with the Mac's own clang (`make` in each; `make check` / `make test`).
2. Install the `emt` tool via the Homebrew formula in `os/macos/homebrew/` from the local checkout as the
   STATUS describes, run `emt`, `emt explain 2026@346.534`, `emt cal`, `emt --say`, then uninstall.
3. The xbar/SwiftBar plugin: if xbar or SwiftBar is installed (or the human lets you install one), load the
   plugin in it and confirm it displays and refreshes — CI only checked the script's output, never the
   plugin inside the menu-bar app.
4. The launchd agent example: load it, confirm it fires, unload it.
5. The real clock set with `sudo emt --set` — only with the human's permission, per the Rules.

## Report

Write `apps/apple/MAC-TEST-RESULTS.md` with: the environment; a table of every item above with result
(passed / failed / not attempted) and evidence (command output, or a screenshot saved under
`apps/apple/screenshots/mac-run/`); every fix you made and why; and what still needs doing. Update the
first paragraph of `apps/apple/STATUS.md` and `os/macos/STATUS.md` so they state exactly what has now been
verified on real hardware. Commit, then `git push -u origin HEAD` if the human has GitHub access set up
here (otherwise tell them the branch name). Finish with a short summary for the human: what works on real
devices, what does not, and whether the 86.4-second widget refresh holds up.
