# Pre-release review: Zig library (`libs/zig`, intended 0.1.0)

**Verdict: READY AFTER FIXES.** The arithmetic is correct and I could not break it. What blocks a
0.1 tag is packaging: the package can't be fetched as published, and it ships without its licence.

Reviewer: independent, no prior involvement. Date 2026-12-10 (UTC). Toolchain: Zig 0.17.1
x86_64-linux from ziglang.org, SHA-256 checked against `index.json`, unpacked under `/tmp` only.
The tests ran in a copy of the directory under `/tmp`. Nothing in the repository was modified.

## What I ran

| Check | Result |
|---|---|
| `zig build test` in Debug, ReleaseFast, and `-Dtarget=x86-linux-musl -Doptimize=ReleaseSafe` (32-bit) | 10/10 pass in each mode, against `vectors/vectors.json` |
| `zig fmt --check src build.zig build.zig.zon` | clean |
| `emt.zig` compiled with `build-obj` for `wasm32-freestanding`, `thumb-freestanding-eabi`, `riscv32-freestanding` (ReleaseSmall) | compiles; it really does use no `std` |
| A separate consumer package with a `.path` dependency on the library, running the README example | works: `2026@346.534`, then `2026@346.784` |
| 29 edge-case parse strings and 13 duration strings run through Zig and through `reference/emt_ref.py` | every string gives the same result in both (same accept/reject, same nanoseconds). Strings tested: `MJD61384.5`, `mjd 61384.5`, `mjd-0.999999999999999999`, `mjd-0.000`, `2026@346.534\n`, `+2026@346`, `2026@0346`, `-0000@000`, `010000@000`, `2026emt346.999…9` (18 nines), a 19-digit fraction, `2026@370`, `-0d`, `00d`, `1µd`, `µd`, `.5d`, i128-edge durations |
| `std.debug.print("{f}", .{instant})` | **compile error** (see S1) |
| `emt.Instant{ .unix_ns = maxInt(i128) }.fields()` | **panic** at `src/emt.zig:281` in safe modes; undefined behaviour in ReleaseFast (see S2) |

## Correctness against SPEC.md and the reference

I found no correctness defects. Points checked by hand:

- **Floor division.** Every signed division or remainder uses `@divFloor` or `@mod`. That covers `daysFromCivil`, `civilYear`, weekday, `unixDay`, `nsOfDay` and `toUnixSeconds`. Unsigned `/` and `%` appear only on values that cannot be negative.
- **Earliest-instant parse rule.** `fracToNs` (`src/emt.zig:560`) is algebraically identical to `_earliest`. The condition `p - rem < N` is equivalent to `ceil(start) < start + width`. `fracToNsNegative` (`:571`) is the correct mirror for negative MJD: it returns floor when `rem < N` and floor+1 otherwise. I checked the edge where the borrow reaches a whole day (`mjd-0.999…9`, 18 nines, gives `back == ns_per_day`, so `ns_of_day` is 0). It matches the reference. Durations (`:771-774`) apply the same rule to the magnitude.
- **Truncation.** `Out.frac` does long division with no rounding. The negative-MJD ten's-complement in `writeMjd` (`:372-383`) matches `format_mjd`, including the case where the whole part is `-0`.
- **Overflow in release modes.** The intermediate values fit their types: `ns*10` is below 8.64e14 in `u64`, `smallInt(18 digits) * ns_per_day` is below 8.64e31 in `u128`, and `addNs` uses `@addWithOverflow`. `plusYears` bounds `n` before adding. `parseDuration` checks every step. The output buffer has 64 bytes; the largest output (an i128 duration in `ud` with 18 digits) is 53. **This holds only for an `Instant` built through the constructors.** See S2.
- **Range limits.** Week-years are limited to ±999,999,999, and `n > 9` year digits gives `error.Range`. The MJD whole part is capped at 15 digits before `i64` conversion. Both limits are documented in STATUS.md and well beyond the vectors' span of −5000 to 20000.
- **Naming.** There is no plain `year` anywhere in the public API (`week_year`, `WeekYearDay`). The function parameters named `year` in `daysFromCivil` are private and genuinely Gregorian.

## Blockers

**B1. The package cannot be fetched as published.** (`README.md:13-15`, repository layout)
`zig fetch` takes a git URL or a tarball, and the package root must hold `build.zig.zon`. `zig fetch --help` on 0.17.1 offers no way to name a subdirectory. The repository root (`github.com/wrodenbusch/metric-time`) has no `build.zig.zon`. A git tag, or GitHub's tag tarball, therefore gives Zig the monorepo root, and `b.dependency("emt", …)` fails. The README's install line is still a placeholder: `<URL of this repository's libs/zig as a tarball>  # not published yet`.
*Fix:* pick one of these and put the real command in the README:
(a) a small mirror repository whose root is `libs/zig` (for example via `git subtree split --prefix libs/zig`), tagged `v0.1.0`; or
(b) a release asset, `emt-zig-0.1.0.tar.gz` built from `libs/zig`, with `zig fetch --save <asset URL>` in the README.
After publishing, test it from a scratch project, because STATUS.md says this path was never tried.

**B2. The licence files are not in the package, and the shipped STATUS.md says there is no licence.** (`build.zig.zon:6-12`, `STATUS.md:37-39`)
`.paths` lists `build.zig`, `build.zig.zon`, `src`, `README.md` and `STATUS.md`, but not `LICENSE-MIT` or `LICENSE-APACHE`. Zig hashes and extracts only the listed paths, so every consumer's copy has no licence text. STATUS.md *is* shipped, and it says: "The owner has not chosen a licence; there is no LICENSE file". That contradicts the MIT/Apache-2.0 files added at 20:35 UTC. The README has no licence section, and `src/emt.zig` has no SPDX line. People who copy the single file, as the README invites, get no licence at all.
*Fix:* add `"LICENSE-MIT", "LICENSE-APACHE"` to `.paths`. Replace the STATUS.md licence section with "Dual-licensed MIT OR Apache-2.0 (LICENSE-MIT, LICENSE-APACHE)". Add a README "Licence" section. Put `// SPDX-License-Identifier: MIT OR Apache-2.0` as the first line of `src/emt.zig`, `main.zig` and `tests.zig`.

## Should-fix

These are cheap now and breaking after 0.1.

**S1. `Instant.format` takes the name that Zig's formatter reserves.** (`src/emt.zig:394`)
Since 0.15, `{f}` calls `value.format(writer)`. Because `Instant` has a `pub fn format` with a different signature, `std.debug.print("{f}", .{t})` fails to compile ("member function expected 3 argument(s), found 1", `std/Io/Writer.zig:1181`). Users will try this first. Renaming after 0.1 is a breaking change.
*Fix:* rename the current method (`formatAs`, `write` or `render`). Add a std-free hook: `pub fn format(self: Instant, w: anytype) !void { var b: Buffer = undefined; try w.writeAll(self.stamp(&b, 5) catch unreachable); }`. `anytype` keeps the file free of `std`. The default of 5 digits matches SPEC §3.

**S2. Building `Instant` directly bypasses the range check, which causes a panic in safe builds and undefined behaviour in ReleaseFast.** (`src/emt.zig:237`, `:281`, `:286`, `:295-311`)
`unix_ns` is a public field, and Zig users write `.{ .unix_ns = x }` out of habit. The doc comment asks them not to, but nothing enforces it. With `x = maxInt(i128)`, `unixDay()` hits `@intCast` (verified panic). In ReleaseFast the same call is illegal behaviour, and the downstream `@intCast(day)` to `u16` and the `civilYear` arithmetic produce garbage. The README says "nothing panics on bad input", which is true only for parse and the constructors.
*Fix (any one):*
(a) Make the field the documented precondition: "an `Instant` whose `unix_ns` lies outside `[min.unix_ns, max.unix_ns]` is illegal behaviour", and say so in the README.
(b) Clamp in `unixDay`, so methods never trap.
(c) Rename the field so direct construction looks deliberate. This is the most idiomatic option, but it is breaking later, so decide now.
`diffNs` "never overflows" holds only under the same precondition.

**S3. `order()` returns an anonymous enum.** (`src/emt.zig:340`)
Callers can't name the type, store it, or pass it to `std.sort`/`std.math.Order` helpers without `@TypeOf`.
*Fix:* return `std.math.Order` (one `@import("std")` costs nothing at run time), or declare `pub const Order = enum { lt, eq, gt };`. Do the same for the anonymous struct returned by `toUnixSeconds` (`:272`): use `pub const UnixSeconds = struct { … }`.

**S4. The CLI's `timespec` is wrong on 32-bit glibc and some BSDs.** (`src/main.zig:15-16`, `:199-201`)
The struct is hard-coded as `{ sec: i64, nsec: i64 }`. Zig's own std defines `time_t = i32` on x86 Linux (`std/os/linux/x86.zig:212`), so `emt now` on i386 or arm 32-bit glibc reads garbage. Then `@intCast(ts.nsec)` traps, or is undefined in ReleaseFast. The library itself is not affected. I verified the 32-bit library tests with musl, where `time_t` is 64-bit.
*Fix:* use `std.c.timespec` and `std.c.clock_gettime`, or `std.posix.clock_gettime`, so the layout follows the target.

**S5. README and STATUS accuracy.** (`README.md:11`, `STATUS.md`)
- "requires Zig 0.17.1 or later": "or later" is untested. `build.zig` uses the std build API, which changes between releases. Writing my consumer's `build.zig`, I hit `b.args` already missing in 0.17.1. Say "tested with 0.17.1". `emt.zig` itself is std-free and should outlive the build script.
- STATUS.md says "10 tests, all passing". True. Add the ReleaseFast and 32-bit runs I did, or let the owner rerun them.
- STATUS.md's licence section: see B2.

## Nits

- `isStamp` (`src/emt.zig:678`) returns false for well-formed but impossible stamps such as `2025@364` (short year) or 10-digit years. As an e-mail/mention guard (SPEC §4.1) it should probably be syntactic: anything shaped like a stamp is not an address. Either add `looksLikeStamp`, or document that only valid, in-range stamps return true.
- One error set (`Error`) for everything means `parse` callers must handle `Precision` and `NoSuchDay`, which can never occur there. Narrower sets (`ParseError = error{Syntax, Range}`, `FormatError = error{Precision}`) are more idiomatic and are breaking to introduce later.
- SPEC §3 sets default precisions (5 for stamps and MJD, 3 for time alone). Zig has no default arguments, so export `pub const default_precision = 5; pub const default_time_precision = 3;` so callers don't hard-code them.
- `isLongYear` (`:109`) silently returns false outside the range, while `yearLength` returns `error.Range`. Make them consistent, or keep the documented behaviour.
- `parseDuration` rejects a magnitude of exactly 2^127. That is not representable as positive `i128`, but `-2^127` is. Harmless; it is documented as `error.Range`.
- The `tests.zig` vector path (`../../vectors/vectors.json`) is not inside the package, so `zig build test` fails in a fetched copy. Either say so in the README, or drop `src/tests.zig` from `.paths` by listing `src/emt.zig` and `src/main.zig` explicitly.
- CLI `batch` (`src/main.zig:131-136`) silently truncates lines longer than 1 MiB and still answers them. Answer `ERR` for an over-long line instead. This only affects the test harness.
- Fingerprint `0x366670160327abc3`: the upper 32 bits equal `crc32("emt")`, so it is valid for the name `.emt`. Never regenerate it, because it is the package's identity.

## Security

This is a small surface. The library does no allocation, I/O or recursion. Every loop is bounded by the input length or by a precision of at most 18. All parsing is linear and strict: whole-string match, ASCII digits only, explicit length caps before integer conversion. Buffer writes are unchecked but provably at most 53 of 64 bytes for valid instants. The only memory-safety exposure is S2, an `Instant` built directly with a huge `unix_ns` under ReleaseFast. Even then, all writes stay inside the 64-byte buffer, because the largest possible `i64` year has 19 digits. The stamp-as-e-mail guards (`isStamp`, `url`, `restricted`) are present and documented. See the `isStamp` nit.
