# Status — Zig library (`libs/zig`)

Everything below was run on Linux x86-64 with **Zig 0.17.1** only. There is no official Docker image
for Zig, so the compiler was downloaded from ziglang.org (SHA-256 checked against the site's
`index.json`) into a local image based on `debian:stable-slim`.

Zig's standard library and build system change between releases. `src/emt.zig` uses no `std` at all,
so it should be the most durable part; `build.zig`, `src/main.zig` and `src/tests.zig` are written
for 0.17.1 and will probably need changes on other versions.

## Verified

| What | How | Result |
|---|---|---|
| Formatting | `zig fmt --check src build.zig build.zig.zon` | clean |
| Shared vectors, read at run time from `../../vectors/vectors.json` (or `$EMT_VECTORS`) with `std.json` | `zig build test --summary all` (Debug mode, so integer overflow and out-of-bounds are checked) | **6576 of 6576 instants pass field-for-field, 0 skipped**; all 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 17 `duration_ok`, 20 `duration_bad`, 200 `duration_roundtrip` (SPEC draft 5), 1000 `spoken` pass. 10 tests, all passing. |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp fraction digits and durations equal the reference formulas in `u128`; parse(format) lands in the interval, exactly from 14 digits; format(parse(s)) == s. |
| Ranges, errors, guards | same run | range and precision errors, `i128` edges of duration parsing and formatting, `isStamp` on the spec examples, `std.Uri` reading a stamp after `//` as user and host. |
| Command-line tool | `zig build -Doptimize=ReleaseSafe` (also `-Dtarget=x86_64-linux-musl` for a static binary), run by hand | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py zig=libs/zig/zig-out/bin/emt go=…` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`; stamps formatted by Zig parse identically in Go and vice versa. |

## Not verified

- Any Zig version other than 0.17.1; Windows, macOS, 32-bit targets, WebAssembly.
- **No independent calendar check inside the Zig tests**: Zig's standard library has no ISO-week
  function to compare against. Agreement with the vectors and the cross-language check stand in.
- Consuming the package from another project with `zig fetch` / `b.dependency` (the README snippet)
  was not tried; the repository has no public URL.
- The package fingerprint in `build.zig.zon` is the value `zig build` suggested for the name `emt`.
- The CLI's `now` was only checked to be a plausible current time.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999 (`error.Range`); precision to 0–18 digits.
- `parseDuration` returns `i128` and reports `error.Range` beyond it.

## Licence

The owner has not chosen a licence; there is no LICENSE file (`build.zig.zon` has no licence field).
