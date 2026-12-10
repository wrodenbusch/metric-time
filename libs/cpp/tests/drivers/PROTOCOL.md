# The batch protocol

Every implementation of Earth Metric Time is compared with `reference/emt_ref.py` by
`../crosscheck.py`, which sends the same randomised requests to each implementation's *driver* and
compares every answer. A driver is an executable named `<name>-batch.sh` in this directory that
takes no arguments, reads requests from standard input and writes answers to standard output.

## Rules

- One request per line, fields separated by a single TAB. One answer line per request line, in the
  same order, always — also for errors. Exactly as many output lines as input lines.
- Input is UTF-8. A field never contains TAB or newline but may contain spaces, be empty, or contain
  non-ASCII characters; it must reach the library byte-for-byte (no trimming, no shell quoting).
- All requests arrive on stdin before any answer needs to be written; a run is up to about 500,000
  lines. Answer them in one process (do not start a process per line).
- Answer `ERR` when the library itself reports an error (invalid input, out of range, bad
  precision, a day that does not exist, ...), and for a malformed request.
- Answer `UNSUPPORTED` when the library has no way to do what is asked: it lacks the operation, the
  form, or the precision parameter, or its instant type cannot even accept the number given (for
  example a library whose only entry point is int64 nanoseconds, given a larger number). Never
  emulate a missing operation in the driver: the point is to test the library, not the driver.
- Integers are plain decimal (`-` for negative, no `+`, no leading zeros). Unix nanoseconds can be
  far outside int64 (years -999,999,999 to 999,999,999): use the library's widest entry point.
- Call the library's public API. Do not pre-validate or post-process in the driver beyond turning
  its result into the answer text below.

## Requests and answers

| Request | Answer |
|---|---|
| `format` TAB form TAB precision TAB unix_ns | the text. form is `stamp`, `date`, `restricted`, `url`, `short`, `time`, `clock` or `mjd`; precision is the number of fraction digits (ignored for `date`) |
| `parse` TAB string | unix_ns of the parsed stamp / restricted form / `mjd` day count |
| `parseurl` TAB string | the same, also accepting the `%40` URL spelling |
| `time` TAB string | nanoseconds of the day of a time alone (`534emt`, `534 EMT`) |
| `fields` TAB unix_ns | `week_year day ns_of_day weekday week quarter leap_week long_year mjd_day`, space-separated, the two booleans as `1`/`0` |
| `duration` TAB unit TAB precision TAB ns | the text; unit is `d`, `md` or `ud` |
| `parseduration` TAB string | signed nanoseconds; `ERR` if the result does not fit int64 |
| `spoken` TAB millidays | the spoken English form (`five thirty-four E M T`) |
| `plusyears` TAB unix_ns TAB years TAB mode | unix_ns of the same day number `years` week-years on, keeping the time of day; mode `clamp` or `error` (a leap-week day landing in a short year clamps to day 363, or is an error) |
| `yearinfo` TAB week_year | `start_unix_day length` (the Unix day of day 0 of the week-year, and 364 or 371) |
| `fromfields` TAB week_year TAB day TAB ns_of_day | unix_ns; `ERR` if the day does not exist in that week-year or ns_of_day is not in [0, 86400000000000) |
| `native` TAB unix_ns | the stamp at 18 digits after a round trip through the library's main platform adapter: EMT instant from unix_ns → the platform's native instant type (Python `datetime`, JS `Date`, `java.time.Instant`, `DateTimeOffset`, Ruby `Time`, ...) → back to an EMT instant via the adapter → `format_stamp(·, 18)`. `ERR` if the native type cannot hold the instant. The harness compares with the reference at the resolution and range given by `--native NAME:RES_NS:MIN_NS:MAX_NS`, flooring to the resolution; a tool given no `--native` is not compared on this request |

Examples (request → answer):

```
format	stamp	3	1796906937600000000        → 2026@346.534
format	mjd	5	-219331669874692564364     → mjd-2497973.99393
parse	2026@346.534                        → 1796906937600000000
parse	2025@364                            → ERR
time	534 EMT                             → 46137600000000
fields	1796906937600000000                 → 2026 346 46137600000000 3 49 3 0 1 61384
duration	md	1	5400000000000              → 62.5md
parseduration	62.5md                      → 5400000000000
spoken	534                                 → five thirty-four E M T
plusyears	1798761600000000000	1	clamp   → 1830384000000000000
plusyears	1798761600000000000	1	error   → ERR
yearinfo	2026                               → 20451 371
fromfields	2026	346	46137600000000       → 1796906937600000000
```

## Running

```sh
python3 libs/cpp/tests/crosscheck.py --n 100000 --seed 1 --no-chain --dump /tmp/mismatches.jsonl \
    NAME=libs/cpp/tests/drivers/NAME-batch.sh
```
