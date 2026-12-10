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
