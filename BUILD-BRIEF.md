# Build brief — read this before writing any code

You are one of several agents building the first release of Earth Metric Time in parallel.
Each agent owns its own directories and works in its own git worktree, so nobody collides.

## Ground truth
- `SPEC.md` — the specification. Read all of it; it is short.
- `reference/emt_ref.py` — the reference implementation (about 200 lines). Port from this.
- `vectors/vectors.json` — 6 576 instants plus parse/format/arithmetic cases. **Every library must
  load this file in its test suite and pass it.** Do not copy a subset into your tests; read the file
  (path relative to the repo root). Big integers are decimal strings.
- `VISION.md`, `research/adversarial-review.md`, `research/notation-options.md` — background, only if needed.

If you believe the spec or the reference is wrong, do not silently diverge: implement the reference's
behaviour, and report the issue in your final reply.

## Rules that the spec makes easy to get wrong
- Floor division and floor modulo everywhere (negative instants exist in the vectors).
- Truncate fractions, never round. No binary floating point in the core path.
- Never name anything plain `year`; it is `week_year`. Days, weeks, weekdays and quarters count from 0.
- Strict parsing: reject everything in `parse_bad` / `time_bad`.
- Parsing returns the earliest representable instant inside the named interval (SPEC §3, `_earliest` in the
  reference); the `roundtrip` vectors test this at 12, 14 and 18 digits.
- Stamps are not e-mail addresses (SPEC §4).

## Working conditions
- Work only inside your assigned worktree directory and only in the paths you own. Commit there, on
  the branch already checked out, in small commits with clear messages ending with the line
  `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`. Do **not** push, do not touch other branches,
  do not publish to any package registry or app store, do not create remote repositories.
- Toolchains: this Linux machine has python3, node 22, npm, bun, gcc/g++, cmake, perl and docker. Nothing
  else is installed. For any other toolchain use an official Docker image, e.g.
  `docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD":/w -w /w golang:1.23 go test ./...`.
  Do not stop, remove or modify containers or images you did not create (this is a shared machine).
  Do not use sudo (it needs a password). Do not install system packages.
- **Never change this machine's system clock**, and never run anything with CAP_SYS_TIME or `--privileged`:
  the clock is shared with the host even inside a container. Clock-setting code is tested by dry-run and by
  asserting the permission-denied path only.
- Honesty about verification is a deliverable. Each package/app directory gets a `STATUS.md` stating exactly
  what was compiled, what was run, what passed (with counts), and what has never been executed. Code that
  could not be built here (Apple, Windows) is written carefully and labelled **UNTESTED** at the top of
  its STATUS.md, with exact commands for someone on that platform to build and test it.
- Licence: the owner has not chosen one. Do not add a LICENSE file; where a manifest requires a licence
  field use the ecosystem's "unlicensed / proprietary" value and note it in STATUS.md.
- Do not put any person's name, e-mail or the machine's hostname in code, manifests or requests to outside
  services. Author fields: "Earth Metric Time contributors". Project URL: https://earthmetrictime.com
- Waiting: run builds and tests as single blocking commands. Never poll in a loop.
- Each package needs a README written for a user of that ecosystem: what it is in two sentences, install,
  five-line example, the adapter table, and the `week_year` warning.
- Quality over breadth within your area: a smaller set of things that demonstrably pass the vectors beats
  a larger set that probably works. But do cover every item in your assignment, marking what is unverified.

## Final reply (to the coordinator, under 400 words)
What you built, per item: verified (how, counts) or unverified; any spec/reference problem found; anything
you were asked for and did not do; the branch name and last commit hash.
