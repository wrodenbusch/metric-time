# Status — Zig library (`libs/zig`)

The Zig library implements SPEC draft 7 and passes every section of the shared vectors, including the
new deciday and centiday units, durations in words and moons: 20 of 20 tests pass with Zig 0.17.1 on
Linux x86-64 in Debug and ReleaseFast, and as a 32-bit x86 build. It is not yet published: the package is meant to be
fetched as a release tarball of this directory, and that release has not been made.

Everything below was run on Linux x86-64 with **Zig 0.17.1** only, downloaded from ziglang.org into
`/tmp` with its SHA-256 checked against the site's `index.json` (there is no official Docker image for
Zig). Zig's standard library and build system change between releases. `src/emt.zig` uses no `std` at
all, so it should be the most durable part; `build.zig`, `src/main.zig` and `src/tests.zig` are
written for 0.17.1 and will probably need changes on other versions.

## Verified (2026-12-11, UTC)

| What | How | Result |
|---|---|---|
| Formatting | `zig fmt --check src build.zig build.zig.zon` | clean |
| Shared vectors (`spec_version` 1.0-draft7, checked against `emt.spec_version`), read at run time from `../../vectors/vectors.json` (or `$EMT_VECTORS`) with `std.json` | `zig build test --summary all` (Debug, so integer overflow and out-of-bounds are checked) | **20 of 20 tests pass.** 6576 of 6576 instants field-for-field, 0 skipped; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok`, 26 `duration_bad`, 200 `duration_roundtrip`, 1000 `spoken`; draft 6: 377 `words` rows (labels, all six styles written, five styles read back, "Autumn" read as "Fall"), 17 `words_bad` rejected, 60 `recur_quarter`, 25 `recur_year`, 60 `next_quarterly`; draft 7: 5 `units`, 52 `duration_units` (6 forms each, written and read back), 50 `duration_words` (14 forms each, written and read back), 19 `duration_words_ok`, 24 `duration_words_bad` rejected, 377 `moons` (labels, words, read back), 14 `moons_bad` rejected. |
| The same suite in other modes | `zig build test -Doptimize=ReleaseFast`; `zig build test -Dtarget=x86-linux-musl -Doptimize=ReleaseSafe` (32-bit) | 20 of 20 in each |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp fraction digits and durations (in d, dd, cd, md, ud) equal the reference formulas in `u128`; parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Ranges, errors, guards | same run | range and precision errors, `i128` edges of duration parsing and formatting, recurrence argument checks, `isStamp` on the spec examples, `std.Uri` reading a stamp after `//` as user and host. |
| Review regressions (`research/reviews/zig.md`) | same run | `"{f}"` prints `2026@346.53400` (S1); `Instant{ .unix_ns = maxInt(i128) }` and `minInt(i128)` read as `max`/`min` in every method, no trap (S2); `emt.Order`, `emt.UnixSeconds` are nameable (S3). |
| Freestanding | `zig build-obj -OReleaseSmall src/emt.zig` for `wasm32-freestanding`, `thumb-freestanding-eabi`, `riscv32-freestanding` | compiles (only code reachable from exports is analysed) |
| Command-line tool | `zig build -Doptimize=ReleaseSafe`, run by hand: `now`, `format`, `parse`, `words -style S`, `parsewords`, `batch` | works; a batch line over 1 MiB is answered `ERR` |
| CLI on 32-bit glibc (review S4) | built with `-Dtarget=x86-linux-gnu`, run in `i386/debian:stable-slim` | `emt now` prints the correct time; the previous build panicked there ("integer does not fit in destination type") |
| CLI for 32-bit ARM glibc | `-Dtarget=arm-linux-gnueabihf` | compiles; never run |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py --n 300000 --seed {1,2} zig=libs/zig/zig-out/bin/emt` | 567,630 and 567,816 answers identical to `reference/emt_ref.py` (all request kinds, including `yearinfo` and `fromfields`); 30,000 + 30,000 stamps formatted by Zig parse back identically |
| Packaging | `tools/release-tarball.sh` builds `zig-out/emt-zig-0.1.0.tar.gz` from a commit; a scratch project ran `zig fetch --save <that file>` and `b.dependency("emt", …)`, then compiled and ran the README examples | works; the fetched copy contains `LICENSE-MIT` and `LICENSE-APACHE` |

## Not verified

- Any Zig version other than 0.17.1; Windows, macOS; running on 32-bit ARM.
- **No independent calendar check inside the Zig tests**: Zig's standard library has no ISO-week
  function to compare against. Agreement with the vectors and the cross-language check stand in.
- Fetching from the real release URL: the GitHub release does not exist yet (see "Publishing").
- The package fingerprint in `build.zig.zon` is the value `zig build` suggested for the name `emt`.
  It is the package's identity; never regenerate it.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`error.Range`); precision to 0–18 digits.
- `parseDuration` returns `i128` and reports `error.Range` beyond it.
- `parseWords`, `labels`, `words` and the recurrence functions return `error.Range` for week-years
  outside that range, where the reference has no limit.

## Publishing (owner's steps)

`zig fetch` takes a git URL or a tarball whose root holds `build.zig.zon`, and cannot name a
subdirectory, so the repository itself cannot be fetched. The package is published as a tarball of this
directory attached to a GitHub release:

1. `libs/zig/tools/release-tarball.sh <commit>` — writes `libs/zig/zig-out/emt-zig-0.1.0.tar.gz`
   (only the files in `.paths`) and prints its SHA-256 and Zig package hash.
2. TODO(owner): tag `zig-v0.1.0` at that commit, push the tag, create a GitHub release for it and
   attach the tarball.
3. TODO(owner): in a scratch project run
   `zig fetch --save https://github.com/wrodenbusch/metric-time/releases/download/zig-v0.1.0/emt-zig-0.1.0.tar.gz`
   and check that the hash matches step 1.

## Licence

Dual-licensed MIT OR Apache-2.0 (`LICENSE-MIT`, `LICENSE-APACHE`). Both files are listed in
`.paths` in `build.zig.zon`, so they ship inside the package, and every source file starts with
`// SPDX-License-Identifier: MIT OR Apache-2.0`.
