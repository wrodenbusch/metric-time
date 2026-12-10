# Randomised cross-check of every implementation against the reference

Date: 2026-12-10. Harness: `libs/cpp/tests/crosscheck.py` (requests in `libs/cpp/tests/drivers/PROTOCOL.md`),
expected answers from `reference/emt_ref.py`. Each run is 100,000 random draws, which expand to about
185,000 requests, weighted toward negative years, the int64-nanosecond edges (1677/2262), leap-week
days 364–370, year boundaries, 12–18 digit fractions and pre-1970 instants, plus mutated strings for
parser rejection. Run with `--no-chain` unless noted. Mismatch dumps were written to `/tmp/cc-*.jsonl`
(not kept).

The harness treats any answer beyond week-year ±999,999,999 (or a duration beyond int64) as an
expected `ERR`, because the compiled libraries stop there. Libraries with unbounded integers answer
those requests instead. Every such answer was checked against the unbounded reference and was equal,
so these are counted as "range" differences, not bugs.

## Summary

Seeds are listed in the order they were run. Seed 1 ran on every implementation before any seed 2.

| Implementation | Driver | Operations | Seeds | Compared (seed 1) | Disagreements (seed 1) |
|---|---|---|---|---|---|
| libs/python | python-batch.sh | all 11 | 1, 2 | 184,857 | 775, all range |
| libs/js (bigint core) | js-batch.sh | all 11 | 1, 2 | 184,857 | 630, all range |
| libs/js (ms path) | js-ms-batch.sh | format, fields (whole ms within Date range) | 1, 2 | 14,926 | 0 |
| website `assets/emt.js` | website-batch.sh | all 11 | 1, 2 | 184,857 | 775, all range |
| libs/java | java-batch.sh | all 11 | 1, 2 | 184,857 | 0 |
| libs/kotlin (JVM) | kotlin-batch.sh | all 11 | 1, 2 | 184,857 | 2,061: **2 bugs** |
| libs/dotnet | dotnet-batch.sh | all 11 | 1–4 | 184,857 | 0 |
| os/windows PowerShell module | powershell-batch.sh | all but fromfields (no cmdlet) | 1, 2 | 174,798 | about 318, all range |
| libs/ruby | ruby-batch.sh | all 11 | 1–3, 4 with chain | 184,857 | about 310, all range |
| libs/php | php-batch.sh | all 11 | 1–3, 4 with chain | 184,857 | 0 |
| libs/perl | perl-batch.sh | all 11 | 1–3, 4 with chain | 184,857 | 0 |
| libs/sql PostgreSQL (postgres:17) | postgres-batch.sh | all 11 | 1, 2 | 184,857 | 24, all range |
| libs/sql MySQL (mysql:8.0; also mariadb:11.4) | mysql-batch.sh | all 11 | 1, 2 | 184,857 | 24, all range |
| libs/c wide API | c-batch.sh | all 11 | 1–3 | 184,857 | 430: **1 bug** |
| libs/c int64 API | `EMT_C_API=int64 c-batch.sh` | all 11 (53,400 instants outside int64 UNSUPPORTED) | 1–3 | 130,657 | 430: same bug |
| libs/swift (swift:6.1) | swift-batch.sh | all 11 | 1–3 | 183,226 | 1,052: **1 bug** |
| os/cli `emt` | cli-batch.sh | format, fields, parse, parseurl, time, duration, parseduration, spoken | 1, 2 | 131,001 | 6,588: **2 bugs + the C bug** |

Chain run (seed 4, n=50,000): Ruby formats → PHP parses → Perl parses → Ruby parses, 5,000 of 5,000
agree in every direction.

## Real bugs

| Implementation | Operation | Smallest input | Its output | Reference | Diagnosis |
|---|---|---|---|---|---|
| libs/c (`emt_parse_duration`, `emt_parse_duration_n`) | parseduration | `-106751991167.30064592ud` | ERR (ERANGE) | `-9223372036854775808` | Builds the magnitude 2^63 in int64 before negating, so INT64_MIN is unreachable. The header defines ERANGE as "does not fit int64"; it fits. Inherited by the CLI (`emt add ... -- -106751.991167300645926d`). |
| libs/kotlin (`EmtDuration.format`) | duration | `duration md 16 1` (also `ud 13 1`) | ERR | `0.0000000000115740md` | Precision capped at 18 minus the unit's zeros (md ≤ 15, ud ≤ 12). The reference allows 0–18 for every unit, and the library's own parser accepts these strings. Not documented. |
| libs/kotlin (`EmtSpan.toNanosOrNull`) | parseduration | `-106751.99116730064592592d` | ERR | `-9223372036854775808` | Requires the magnitude to fit a positive int64; the library formats this value but cannot read it back. |
| libs/swift (`EMTDuration.nanoseconds`) | parseduration | `-106751.991d` | ERR (nil) | `-9223372022400000000` | Multiplies floored whole days (−106752) by ns-per-day, which overflows though the sum fits. `EMTDuration(nanoseconds: Int64.min).nanoseconds` is also nil. The parser is right: `nanosecondsString` agrees on all 183,226 cases. |
| os/cli (`print_unix`, main.c / misc.c:212) | `-f unix` output, `explain` | `emt --date=unix:-0.25 -f unix -p 3` | `-1.750` | `-0.250` | Prints the floored seconds, then a positive fraction. Found by hand; the protocol has no request for Unix-seconds output. |
| os/cli (`diff`, misc.c) | duration between two instants | `emt diff -u d -p 3 unix:0 unix:9223372036.854775807` | "more than 292 years apart: 106751 days" | `106751.991d` | Guard `|days| > 106750` is one day too tight. About 4,000 mismatches per seed. |

## Documented limits and other differences (not counted as bugs)

- **Unbounded week-years** (Python, JS bigint, website, Ruby, PowerShell): answer exactly the reference
  value beyond ±999,999,999 where the harness expects ERR. Ruby's README states no range.
  PowerShell's README says "unlimited range".
- **SQL (PostgreSQL and MySQL)**: the README says week-years stop at ±999,999,999, but only the stamp
  parser enforces it. The day-count parser accepts up to 12 integer digits (`parse mjd572663274663` →
  `49478103424166400000000000`, the correct unbounded value). PostgreSQL formatters accept week-years up
  to 2,147,483,647. MySQL's `fields` errors past the limit while its formatters carry on. Every answer
  was either ERR or exactly the reference. This is an inconsistent range, not wrong output.
- **MariaDB 11.4** evaluated every branch of a `CASE` with stored-function calls, so an error in an
  unused branch failed the whole row. This affected the driver (now uses IF/ELSEIF), not the library. It
  is worth a note in libs/sql's README for users.
- **Swift**: duration formatting is limited to 15 fraction digits for md and 12 for ud. This is
  documented as a precondition, so the driver answers UNSUPPORTED (1,631 cases), but it is narrower
  than the reference. An out-of-range precision traps instead of throwing, so the driver answers ERR
  outside 0–18. The spoken form is driven through `EMTSpoken.time(nanosecondOfDay:)` with millidays
  converted to nanoseconds.
- **CLI**: `--date` accepts the `%40` URL spelling where strict parse rejects it (about 2,100 per seed).
  This is deliberate leniency in a command-line input. There are no plusyears, yearinfo or fromfields
  commands, and `unix-ns` output is int64-only: parses beyond int64, and instants beyond about
  ±12.7 million years (the `unix:` input limit), answer UNSUPPORTED. It is the only driver that starts
  a process per request.
- **JS ms path**: `ms.parse` returns milliseconds by design and was not compared.

## Bare `year` in public APIs (SPEC §2)

None found in python, js, website, java (no `getYear()`, deliberately), kotlin, dotnet, PowerShell,
ruby, php (`Calendar::civilYear()` is clearly Gregorian), perl, sql, c (`tm_year`/`greg_year` are
labelled Gregorian), swift or the CLI (`%Y` is documented as the week-year).

## Formatters that round instead of truncating

None. Every formatter agreed with the reference's truncation on every case. Rounding appears only in
input conversions, not formatters:
- Python's logging adapter converts float log times to microseconds with `round()` (`logging.py:26`).
- PHP's `Duration::fromDateInterval` / `toDateInterval` use `round()` to recover microseconds from
  `DateInterval->f`.

## Not driven

- PowerShell `fromfields`: no cmdlet takes week-year, day and ns-of-day together.
- Platform adapters (Jackson, Joda, kotlinx-datetime, DateTime/NodaTime, timestamptz/DATETIME(6),
  `Set-EmtDate`, the tray app): the protocol has no operation for them.

## Second round (seeds 3–4, the fixed edge-case corpus, adapter round trips)

What was added to the harness:
- **A fixed corpus of 13,463 hand-picked cases, run on every seed:** every form at precisions 0–18 at
  the int64 and calendar edges (years −10000, −1, 0, 1677, 2262, 9999, ±999,999,999, leap-week days),
  inputs strict parsing must reject (full-width digits, `-0000`, the Greek mu `μd`, 19 fraction
  digits, ...), the duration limits and every spoken boundary.
- **The `native` request:** an EMT instant → the library's main native type → back → stamp at 18
  digits. It is compared at that type's resolution and range (see PROTOCOL.md).

Results before the fixes:
- **Seed 3 ran on all 22 drivers with the chain:** every chain step agreed, 10,000 of 10,000.
- **Seed 4 ran on all 22 drivers with the corpus and `native`:** the only failures were the bugs
  already reported, plus two new ones from the corpus: the PHP week-year 999,999,999 bug and the
  Elixir batch crash.
- **R, Lua 5.4 and LuaJIT, seeds 3–4 with the corpus:** 177,746 or more answers each, all matching.
- **Adapters, seeds 1–2, 10,000 `native` requests each:** every native answer matched for Python
  `datetime`, JS `Date`, the website `toDate`, Java and Kotlin `Instant`, .NET `DateTimeOffset`, Ruby
  `Time`, PHP `DateTimeImmutable`, Perl `Time::Piece`, C `timespec`, MySQL `DATETIME(6)`, and Swift
  `Date` (checked by `check_swift_native.py` against an exact model of the double). PostgreSQL 14
  was the exception, with the `timestamptz` overflow below.
- **Adapters probed by hand:** further bugs in Kotlin `toEpochMillis`, Perl `epoch_ms` and PHP
  `unixMillis`.

## All bugs found, and whether the fix is confirmed

Confirmation pass after merging main (eb6c41b): seeds 1 and 2, n=100,000, with the corpus and
`native`, on C, the CLI, Kotlin, Swift, PostgreSQL 17, Perl, PHP and Elixir. PostgreSQL 14 ran at
n=20,000, the C int64 API at seed 1, and the Swift native check at seeds 1–2.

| # | Implementation | Bug | Fixed? | Evidence |
|---|---|---|---|---|
| 1 | libs/c | parse_duration cannot return INT64_MIN | **confirmed** | parseduration 10,560/10,560 and 10,345/10,345 (wide API); int64 API 137,553/137,553 |
| 2 | os/cli | Unix seconds wrong before 1970 (`-1.750` for −0.25 s) | **confirmed** | `emt --date=unix:-0.25 -f unix -p 3` → `-0.250`; `-0.000000001` at p 9 correct |
| 3 | os/cli | `diff` limit one day too tight | **confirmed** | `diff` up to 2^63−1 ns → `106751.991d`; past int64 still refused |
| 4 | os/cli | inherits bug 1 | **confirmed** | CLI duration and parseduration all match; `add -- -106751.991167300645926d` → INT64_MIN |
| 5 | libs/kotlin | duration format refuses md > 15 / ud > 12 digits | **confirmed** | duration 10,534/10,534 and 10,319/10,319 |
| 6 | libs/kotlin | parseduration cannot return −2^63 | **confirmed** | parseduration all match both seeds |
| 7 | libs/kotlin | `toEpochMillis` wraps beyond 64-bit ms | **confirmed** | `ofUnixDay(106751991168).toEpochMillis()` throws `EmtRangeException` |
| 8 | libs/swift | `EMTDuration.nanoseconds` nil near Int64.min | **confirmed** | parseduration 10,560/10,560 and 10,345/10,345 |
| 9 | libs/swift | (documented limit, lifted) md/ud format capped at 15/12 digits | **confirmed** | no UNSUPPORTED left; duration all match |
| 10 | libs/sql PostgreSQL | `unix_ns(timestamptz)` overflow after 294247-01-10 (silent on PG 14) | **confirmed** | native 10,000/10,000 on PG 17; 2,000/2,000 on PG 14 for both seeds |
| 11 | libs/perl | `epoch_ms` lossy float beyond int64 | **confirmed** | `epoch_ms` → `31557014121686399999` exact |
| 12 | libs/php | week-year 999,999,999 unusable | **confirmed** | 208,320/208,320 and 208,591/208,591, nothing else differs |
| 13 | libs/php | (minor) `unixMillis` TypeError beyond 64 bits | **confirmed** | now throws `EmtException` |
| 14 | libs/elixir | `emt batch` dies on non-Latin-1 input | **confirmed** | 177,877 and 178,008 answers match, the corpus included |

Nothing else changed. The remaining disagreements in the confirmation pass are all differences
already listed:
- **Swift:** plusyears and parse one week-year past ±999,999,999 (Swift supports ±1,000,000,000),
  24 per seed.
- **PostgreSQL:** day counts beyond the stated range (12–14 per seed), on both PG 17 and PG 14.
- **CLI:** the lenient `%40` spelling in `--date`.
- **CLI, new but minor:** an empty input string is taken as "now" (`--date=` with nothing after
  it). This is command-line leniency, not a library bug.

The cross-language chain step was not completed in the confirmation run. The harness's chain does
not handle a tool that answers UNSUPPORTED to `format` (the CLI beyond its range). This is a harness
limitation; each tool's own comparison ran in full.

The R and Lua drivers need local images (`emt-r-dev:local`, `emt-lua-dev:local`). They had been
removed and were rebuilt from `r-base:latest` and `debian:stable-slim` with the packages listed in
the drivers README.
