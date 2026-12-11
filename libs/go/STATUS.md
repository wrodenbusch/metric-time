# Status — Go library (`libs/go`)

The Go module `earthmetrictime.org/go/emt` implements spec draft 7 and passes every section of the
shared vectors (6,576 instants plus all parse, format, duration, spoken, words, recurrence, duration-unit,
durations-in-words and moon cases) on Go 1.22 and 1.25, on 64-bit and 32-bit (386) Linux; it is not yet
published, and its import path is not yet served (see [RELEASING.md](RELEASING.md)).

Last run 2026-12-11 on Linux x86-64 in the official Docker images `golang:1.25` (go1.25.14) and
`golang:1.23` with `GOTOOLCHAIN=go1.22.12`, with `EMT_REQUIRE_VECTORS=1` so that a missing vectors
file fails rather than skips. Earlier drafts were run on go1.23.12. Nothing has been run on Windows
or macOS here; the CI workflow has jobs for both, whose results are not recorded in this file.

## Verified

| What | How | Result |
|---|---|---|
| Formatting, static checks | `gofmt -l .`, `go vet ./...` | clean |
| Shared vectors, read from `../../vectors/vectors.json` (spec `1.0-draft7`, checked against `emt.SpecVersion`) | `go test ./...` | **6576 of 6576 instants pass field-for-field, 0 skipped** (5297 fit `int64` nanoseconds; the other 1279 go through the `big.Int` constructor). All 29 `parse_ok`, 41 `parse_bad`, 3 `parse_url_ok`, 9 `time_ok`, 17 `time_bad`, 863 `years`, 9 `plus_years`, 9 `durations`, 407 `roundtrip`, 27 `duration_ok` (26 also through `ParseDuration`; the other exceeds `time.Duration` and is checked to return `ErrRange` there), 26 `duration_bad`, 200 `duration_roundtrip` and 1000 `spoken` rows pass. |
| Draft 6: weeks, quarters and dates in words (SPEC §3a) | same run | All **377 `words`** rows: the 1-based labels (`DayLabels` and `Instant.Labels`), all six styles from `Words` and `Instant.Words`, and **1885 written forms read back** by `ParseWords` to the same week-year and day (plus every Q4 row with "Autumn"). All **17 `words_bad`** rejected with a `*ParseError`. All **60 `recur_quarter`**, **25 `recur_year`** and **60 `next_quarterly`** rows pass. |
| Draft 7: units of duration and durations in words (SPEC §3b) | same run | All **5 `units`** (the `Day`, `Deciday`, `Centiday`, `Milliday`, `Microday` constants and `1d`…`1ud` parsing); all **52 `duration_units`** rows (312 values formatted in `dd`/`cd` at 0, 3, 13 and 0, 2, 12 digits and parsed back); all **50 `duration_words`** rows (700 forms, short and formal, auto and fixed units, written exactly and read back); all **19 `duration_words_ok`** and **24 `duration_words_bad`**. |
| Draft 7: moons (SPEC §3a) | same run | All **377 `moons`** rows (`Labels.Moon`/`DayOfMoon`, 0 in the leap week; `StyleMoon` text; read back by `ParseWords`) and all **14 `moons_bad`** rejected. |
| Go versions and 32-bit | `go test ./...` under go1.22.12 and go1.25.14; `GOARCH=386 go test .` | all pass |
| Independent calendar check | same run | week-year, ISO week and weekday of all 6576 instants agree with Go's own `time.Time.ISOWeek`. |
| Properties | same run | 200,000 random instants × random precision 0–18: stamp, MJD, time and clock output equal the reference formulas evaluated in `math/big`; parse(format) lands in the right interval; 50,000 random durations; 100,000 `Sub` results checked against `big.Int` including saturation. |
| Regression tests for the 2026-12-10 review | same run | parse errors are a `*ParseError` naming the input and still match `ErrSyntax`/`ErrRange` (also through `json.Unmarshal`); `Scan` reads SQL and RFC 3339 timestamp text; unknown `Form`/`Unit`/`Style` return `ErrStyle`; `IsZero`; recurrence argument ranges. |
| Adapters | same run | `time.Time`, text, JSON (value and map key), `database/sql` `Value`/`Scan`/`sql.Null`, `slog`. Against a real database: see [`emtpgx/STATUS.md`](emtpgx/STATUS.md) (plain `emt.Instant` through `database/sql` and the pgx driver, PostgreSQL 17) and [`emtgorm/STATUS.md`](emtgorm/STATUS.md). |
| SPEC §4 guards | same run | `IsStamp` on the three spec examples; `net/url` shows `http://2026@046.534/` is userinfo+host; the URL form survives `net/url`. |
| Examples and tests | same run | 16 `Example…` functions with checked output (including "Thursday · week 50 · Q4", "2 centi" and "moon 13, day 11, 2026"); 39 `Test…` functions across the package and `cmd/emt`. |
| Fuzzing | draft 7: `FuzzParseDurationWords` 60 s, `FuzzParseWords` 30 s (now including the moon form), `FuzzParseDuration` 30 s (oracle grammar includes `dd`/`cd`); earlier: `FuzzParseWords` 60 s, `FuzzParse` 40 s + 20 s, `FuzzParseTimeOfDay` 20 s | no failures. `ParseWords` oracle: anything accepted is what `Words` writes back in some style. `ParseDurationWords` oracle: the parsed value written back in the same unit, style and precision reads back to the same value. |
| Command-line tool | `go test ./cmd/emt` (batch protocol, including `words`, `parse_words`, `durationwords`, `parsedurationwords`, `dd`/`cd`, the moon style); `emt fields`, `emt words`, `emt readwords` run by hand | pass |
| Module zips | `golang.org/x/mod/zip.CreateFromDir` for all three modules (2026-12-11) | valid; `LICENSE-MIT` and `LICENSE-APACHE` inside each |
| Vanity import path and tags | local end-to-end test, Go 1.25 and 1.26 (see RELEASING.md) | `go get` of all three modules and `go install …/cmd/emt@v0.1.0` succeed with the documented meta tags and tag names |
| Dependencies | `govulncheck` v1.1.4 | the core has no dependencies outside the standard library; no vulnerabilities |
| Cross-language (earlier draft) | `python3 libs/cpp/tests/crosscheck.py` (seeds 1 and 2, 300,000 cases each) | 493,199 + 493,487 answers identical to `reference/emt_ref.py`. Not re-run for draft 6. |

Benchmarks (`go test -bench .`, shared 128-core machine, indicative only, earlier draft):
`AppendFormat` stamp 130 ns with 0 allocations, `String()` 450 ns, `Parse` 245 ns, `Fields` 215 ns.

## Not verified

- Windows, macOS and architectures other than amd64 and 386 have not been run here.
- `emt now` reads the system clock; it was only compared by eye with the UTC time.
- `earthmetrictime.org/go/emt` is not served yet and no release tag exists, so `go get` against the
  real site has never been tried; only the local end-to-end test above.
- `Scan` of MySQL/SQLite timestamp text is unit-tested, not run against those databases.

## Deliberate limits (differences from the unbounded reference)

- Week-years are limited to −999,999,999…999,999,999; beyond that parsing returns `ErrRange`.
- Formatting precision is limited to 0–18 fraction digits (the reference accepts any number).

## Licence

MIT OR Apache-2.0, at your option. `LICENSE-MIT` and `LICENSE-APACHE` are in this directory and in
each adapter module.
