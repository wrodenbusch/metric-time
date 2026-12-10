# Status — Go library (`libs/go`)

Everything below was run on Linux x86-64 in the official `golang:1.23` Docker image (go 1.23.12).
Nothing has been run on any other Go version, operating system or architecture.

## Verified

| What | How | Result |
|---|---|---|
| Formatting | `gofmt -l .` | clean |
| Static checks | `go vet ./...` | clean |
| Shared vectors, read from `../../vectors/vectors.json` | `go test ./...` | **6576 of 6576 instants pass field-for-field, 0 skipped** (5297 fit `int64` nanoseconds; the other 1279 go through the `big.Int` constructor). All 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations` and 407 `roundtrip` rows (SPEC draft 2: parsing returns the earliest nanosecond in the named interval) pass. Draft 3 duration parsing: 17 of 17 `duration_ok` through `ParseBigDuration` (16 through `ParseDuration`; the 17th, 123456789.123456789d, exceeds `time.Duration` and is checked to return `ErrRange` there) and all 20 `duration_bad` rejected. Draft 4 spoken form (`Spoken(534)` / `i.Spoken()`): all 1000 `spoken` rows pass. Draft 5 duration rule (parsing returns the smallest magnitude inside the named interval, so format(parse(s)) == s and 14 digits of a day are exact): all 200 `duration_roundtrip` rows pass; a final combined cross-check of all ten implementations gave 164,048 answers each identical to the reference. |
| Independent calendar check | same run | week-year, ISO week and weekday of all 6576 instants agree with Go's own `time.Time.ISOWeek`. |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp, MJD, time and clock output equal the reference formulas evaluated in `math/big`; parse(format) lands in the right interval; 50,000 random durations equal the reference formula; 100,000 `Sub` results checked against `big.Int` including saturation. |
| Adapters | same run | `time.Time`, text, JSON (value and map key), `database/sql` `Value`/`Scan`/`sql.Null`, `slog`. |
| SPEC §4 guards | same run | `IsStamp` on the three spec examples; `net/url` shows `http://2026@046.534/` is userinfo+host; the URL form survives `net/url`. |
| Examples | same run | 9 `Example…` functions with checked output. |
| Fuzzing | `go test -fuzz=FuzzParse$ -fuzztime=40s`, `-fuzz=FuzzParseTimeOfDay -fuzztime=20s` (after the draft-2 parse rule; 60 s + 30 s before it) | no failures; accepted inputs must re-parse to the identical instant from their 18-digit stamp. Oracle: the reference's regular expressions decide what is well formed. |
| Fuzzing, duration parser | `go test -fuzz=FuzzParseDuration -fuzztime=30s` | no failures; oracle is the reference grammar. |
| Command-line tool | `go build ./cmd/emt`, run by hand and by the cross-check | works |
| Cross-language | `python3 libs/cpp/tests/crosscheck.py` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`; stamps formatted by the C++ tool parse identically in Go, and Go's in Rust. |

Benchmarks (`go test -bench .`, shared 128-core machine, indicative only): `AppendFormat` stamp 130 ns
with 0 allocations, `String()` 450 ns, `Parse` 245 ns, `Fields` 215 ns.

## Not verified

- No Go version other than 1.23.12 (`go.mod` says 1.22 because the tests use `sql.Null`; the library
  itself needs 1.21 for `log/slog`). Not run on 32-bit platforms, Windows or macOS.
- `Value()`/`Scan` were tested against the interfaces, not against a real database driver.
- `emt now` reads the system clock; it was only compared by eye with the UTC time.
- The module path `earthmetrictime.com/go/emt` is not served yet, so `go get` has never been tried.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing returns `ErrRange`.
- Formatting precision is limited to 0–18 fraction digits (the reference accepts any number).

## Licence

The owner has not chosen a licence. There is no LICENSE file and the module must be treated as
all rights reserved until one is added.
