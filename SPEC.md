# Earth Metric Time — Specification 1.0 (draft 7)

Earth Metric Time (EMT) writes any instant as plain decimal numbers that every person on
Earth reads the same way: a year, a day number, and the fraction of the day elapsed.

    2026@346.534        "2026 at day 346.534"

`reference/emt_ref.py` is the executable form of this document and `vectors/vectors.json`
is its test suite. Where prose and reference disagree, the reference wins and the prose is a bug.
The reasoning behind each choice is in `VISION.md` and `research/`.

## 1. Time scale

1. EMT is an exact function of POSIX time (Unix time): every day is exactly 86 400 SI seconds.
   The canonical instant is an integer count of nanoseconds since 1970-01-01T00:00:00Z (`unix_ns`).
2. There is one clock and one date for the whole Earth. The day begins at 00:00 UTC. There are
   no time zones and no daylight saving. EMT never takes a location as input.
3. Leap seconds are whatever POSIX time does with them. From 20 May 2027 UTC is continuous and
   the question does not arise; the 27 historical leap seconds are not representable in EMT.

## 2. Calendar

All divisions are **floor** divisions (toward minus infinity). Languages whose `/` and `%`
truncate toward zero must use their floor forms; this is the most likely porting bug.

1. `unix_day = floor(unix_ns / 86_400_000_000_000)`; `ns_of_day` is the remainder, `0 ≤ ns_of_day < 86.4e12`.
2. `weekday = (unix_day + 3) mod 7`, where **0 = Monday … 6 = Sunday**.
3. The **week-year** is the ISO 8601 week-numbering year: the proleptic-Gregorian year of the
   Thursday of the instant's week (`unix_day − weekday + 3`).
4. Day 0 of week-year Y is the Monday of the week containing 4 January of Gregorian year Y.
   `day = unix_day − year_start(Y)`. **Days count from 0.**
5. A week-year has 364 days (days 0–363) or 371 days (0–370); 71 years in every 400 are long.
6. Derived fields: `week = floor(day / 7)` (0–51, or 0–52 in a long year);
   `quarter = floor(day / 91)` (0–3; the value 4 means the **leap week**, days 364–370, which
   belongs to no quarter). ISO week number = `week + 1`; ISO weekday = `weekday + 1`.
7. There are no Gregorian months in EMT. Optional four-week **moons** are display labels (§3a);
   an application may also show the Gregorian date alongside, always converted through the instant.
8. `MJD day = unix_day + 40587`. Weekday is also `(MJD day + 2) mod 7`.

### The year number is not the Gregorian year

The week-year differs from the Gregorian year on a few days around most New Years
(1 January 2027 is `2026@368`). APIs must therefore **never expose a field or accessor called
plain `year`**; call it `week_year` (`weekYear`, `WeekYear`, …). Conversions to and from other
calendars always go through the instant, never by copying the year number.

### Year arithmetic

"N years later" keeps the day number. A leap-week day (364–370) that lands in a short year
clamps to day 363 by default; implementations also offer a mode that raises an error instead.
Day and week arithmetic is plain addition on the instant. There is no year-length duration unit.

## 3. Written forms

The decimal marker is always a full stop, in every locale. Digits are ASCII `0-9` only.
Fractions are **truncated, never rounded**: a reading names the interval that contains the instant.

| Form | Example | Use |
|---|---|---|
| Stamp | `2026@346.534`, `2026@346.53412` | The canonical date and time. Any number of fraction digits (1–18). |
| Date | `2026@346` | A whole day. |
| Time alone | `534emt`, `534.12emt`; prose `534 EMT` | Millidays, then decimals of a milliday. At least three digits. |
| Clock face | `.534`, `.53412` | Displays only. Never stored or exchanged. |
| Short stamp | `@346.534` | Displays and running prose only ("this year"). Never stored, exchanged or parsed. |
| Day count | `mjd61384.534`; prose `MJD 61384.534` | The Modified Julian Date, a real number, always labelled. |
| Restricted | `2026emt346.534` | The **only** fallback where `@` is not allowed (container tags, DNS labels, …). |
| URL | `2026%40346.534` | Inside a URL path or query, via the library's URL helper. |
| Duration | `0.0625d`, `2cd`, `1dd`, `62.5md`, `10ud` (`µd`) | Decimal days, decidays, centidays, millidays, microdays (§3b). |

Rules:

- A stamp has an `@` and no suffix; a time alone has the suffix `emt` and no `@`; nothing that is
  stored or parsed begins with `@`; a bare `534` is never a time.
- In a stamp, the first three digits after the point are the millidays and any further digits are
  decimals of a milliday: `2026@346.53412` is `534.12emt` on day 346.
- Year: exactly four digits, zero-padded, for 0000–9999; a leading `-` for negative years
  (`-0001@000`; `-0000` is invalid); more digits, without leading zeros, beyond 9999. Only
  0000–9999 sort correctly as text. Day: exactly three digits.
- Default precision: **3** fraction digits for everyday display, **5** where a seconds hand would
  be; library formatters default to 5 for stamps and day counts and 3 for a time alone.
- A day count is the true MJD, a signed real number truncated toward minus infinity
  (`mjd-0.750` is 06:00 on 1858-11-16).
- Parsing is strict: the whole string must match, with no surrounding whitespace, no other
  separators, no sign on non-negative years, and the day must exist in that year
  (`2025@364` is an error: 2025 is a short year).
- A written value names an interval, `[U, U+1) × 10^-p` day. **Parsing returns the earliest
  representable instant inside that interval**; only if the interval is narrower than the
  platform's resolution and contains no representable instant does it return the floor of the
  interval's start. Consequences: `format(parse(s), p) = s` for every string `format` can produce;
  `parse(format(t, p)) ≤ t`; and because a day is 8.64 × 10^13 ns, **14 or more fraction digits
  carry a nanosecond instant exactly** (`parse(format(t, 14)) = t`). Up to 11 digits the interval
  start is itself a whole nanosecond, so the rule only matters from 12 digits on.
- A stamp of fewer than 14 digits is a *reading*, not a lossless encoding. Serialisers that must
  not lose precision either write 14+ digits (18 is the maximum) or store the native instant and
  carry the stamp beside it (§4.3).
- Durations parse as `-?DIGITS[.DIGITS](d|dd|cd|md|ud|µd)`: no whitespace, no leading zeros beyond a
  single `0`, at most 18 fraction digits. The result is signed nanoseconds found by the same rule as for
  instants, applied to the magnitude: the smallest magnitude inside the written interval, else
  truncated toward zero — so `format(parse(s)) = s`, and 14 fraction digits of a day carry a
  nanosecond duration exactly.
  Formatting writes `ud`, never `µd`. A formatter writes the unit it is asked for; the default
  (days, 3 digits) is unchanged from draft 6.
- Spoken English (optional for libraries; applications that speak a time must match the `spoken`
  vectors): the first digit as a word, then the last two digits as a number, then the letters
  E, M, T — `534emt` is "five thirty-four E M T". A final `00` is "hundred" (`500` "five hundred",
  `000` "zero hundred"); `0n` is "oh n" (`505` "five oh five"); a leading `0` is "zero"
  (`041` "zero forty-one"). The suffix is always said.

## 3a. Weeks, quarters and dates in words (draft 6)

Days count from 0 because a day number is a measurement (days elapsed). Weeks, weekdays and quarters
are labels, and like every calendar's labels they count from 1. Implementations keep the 0-based
`week`, `weekday` and `quarter` fields of §2 for arithmetic, and add 1-based display fields:
`iso_week` (1–53, equal to the ISO 8601 week number), `iso_weekday` (1 = Monday … 7 = Sunday),
`quarter_number` (1–4) and `week_of_quarter` (1–13). The leap week (days 364–370) has no quarter
number and no week-of-quarter; it is "the leap week".

Displays show weekdays by name and weeks and quarters counted from 1, e.g. `Thursday · week 50 · Q4`.

**Moons (draft 7, optional).** A week-year also divides into 13 **moons** of four weeks: `moon = floor(day / 28) + 1`
(1–13) and `day_of_moon = day mod 28 + 1` (1–28). Every moon begins on a Monday, so the 13th of every moon is a
Saturday. The leap week (days 364–370) belongs to no moon, just as it belongs to no quarter. Quarters stay the primary
division; moons are an alternative label for people who want a month-sized unit ("rent is due on the 1st of each
moon"). Moons and quarters never mix in one written date: moon 4 begins on day 84, quarter 2 on day 91.

Official written-out forms (English), for 2026@346:

| Form | Example |
|---|---|
| Day number | "2026 day 346" (year first, as in the stamp) |
| Nth weekday of the quarter | "the 11th Thursday of Q4 2026" (N is 1–13) |
| Nth weekday of the year | "the 50th Thursday of 2026" (N equals the ISO week) |
| Week and weekday | "Thursday of week 50, 2026" |
| Leap week | "leap Thursday 2026" — "the Thursday of the leap week" |
| Moon and day (draft 7) | "moon 13, day 11, 2026" (2026@094 is "moon 4, day 11, 2026") |

Quarters are "Q1"–"Q4" or "the first"–"fourth quarter" in formal use. For casual use the quarters
may be called by season: Q1 Winter, Q2 Spring, Q3 Summer, Q4 Fall (or Autumn) — "the first Thursday
of Spring 2026" is 2026@094. These are names for quarters, not astronomical seasons: Q2 begins near
1 April, about ten days after the March equinox, and the offset varies by up to a week from year to
year. The names follow the northern hemisphere; in contracts, schedules and software use Q1–Q4. "Last" counts from the end: the last
Friday of a quarter is its 13th. Recurrences name a weekday and its ordinal: "every third Monday of
the quarter" falls on the same day numbers (014, 105, 196, 287) every year.

Libraries provide (reference: `labels`, `words`, `parse_words`, `nth_weekday_of_quarter`,
`nth_weekday_of_year`, `next_quarterly` in `reference/emt_ref.py`):

- **Writing** every form above with exactly the reference's wording (styles `day`, `quarter`, `season`,
  `year`, `week`, `moon`, and the `display` line). In the leap week the `moon` style writes the leap form
  ("leap Thursday 2026"), as `quarter` and `season` do. English only in this version; other languages are a later
  addition through each platform's translation system and must not change the English forms.
- **Strict reading** of exactly those forms, including the moon form (casing, spacing and the correct ordinal suffix required;
  "Autumn" accepted as well as "Fall"). Free-form natural language is out of scope.
- **Recurrences:** the nth weekday of a quarter (n = 1…13, or −1…−13 counting from the end) and of a
  week-year (n = 1…52/53, or negative), and the next nth-weekday-of-the-quarter after an instant.
- Vector sections `words`, `words_bad`, `recur_quarter`, `recur_year`, `next_quarterly`, and (draft 7)
  `moons`, `moons_bad`. The `words` rows do not carry the moon fields; `moons` does.

Pending (not yet decided): a compact written form for week and quarter (candidate `2026@W50-4`), and
casual names for the individual moons.

## 3b. Units of duration (draft 7)

| Constant | Symbol | Formal name | Everyday name | Nanoseconds | In old units |
|---|---|---|---|---|---|
| `DAY` | `d` | day | day | 86 400 000 000 000 | 24 h |
| `DECIDAY` | `dd` | deciday | deci | 8 640 000 000 000 | 2 h 24 min |
| `CENTIDAY` | `cd` | centiday | centi | 864 000 000 000 | 14 min 24 s |
| `MILLIDAY` | `md` | milliday | milli | 86 400 000 000 | 86.4 s |
| `MICRODAY` | `ud` (`µd`) | microday | micro | 86 400 000 | 0.0864 s |

Libraries expose these five constants (in their own naming style, as integer nanoseconds or the platform's
native duration type) and accept every symbol in durations. Read a clock digit by digit: `.534` is 5 deci,
3 centi, 4 milli. `cd` is also the SI symbol of the candela; in EMT it appears only after a number in a duration.

**Durations in words.** `duration_words(ns, unit, style, precision)` writes the number exactly as
`format_duration` would (truncated toward zero, `precision` decimals, default 0), a space, then the unit name:

- style `short` (the everyday form): `day`/`days`, and `deci`, `centi`, `milli`, `micro` with **no plural**
  — "1 centi", "2 centi", "back in two centi";
- style `formal`: `day`/`days`, `deciday`/`decidays`, `centiday`/`centidays`, `milliday`/`millidays`,
  `microday`/`microdays`;
- the singular is used only when the written number is exactly `1` or `-1` ("1.0 days", "0.5 days");
- unit `auto` chooses the largest unit of which the duration holds at least one whole (`d`, `dd`, `cd`, `md`,
  else `ud`): 30 minutes is "2 centi" (2.08 truncated), 3 hours "1 deci", 36 hours "1 day".

Numbers are written in digits; prose may spell small numbers out ("two centi"), but libraries do not.
`parse_duration_words` strictly reads both styles back (exact spacing and lower case; singular only with
1/−1, plural never with 1/−1; short names have one form) and returns the earliest instant of the interval,
as `parse_duration` does. Vector sections: `units`, `duration_units` (formatting in `dd` and `cd`),
`duration_words`, `duration_words_ok`, `duration_words_bad`.

## 4. Interoperability hazards (normative guards)

A stamp has the shape of an e-mail address and of `user@host`. Implementations and documents must:

1. Never auto-link a stamp or validate it as an e-mail address; in Markdown and HTML show stamps
   in code formatting (`<time>`/`<code>`); tests assert that the project's own validators do not
   classify `2026@346.534`, `2026@046.534` or `2026@100.5` as an e-mail, URL, host or mention.
2. Never place a stamp directly after `//` in a URL, nor pass one as a bare argument to a tool
   that takes `user@host` (`http://2026@046.534/` is user 2026 at IP 38.0.2.22). In URLs use the
   path or query with `%40`.
3. Keep machine logs on ISO 8601 UTC timestamps and carry the EMT stamp as an additional field:
   e-mail-redacting log scrubbers will otherwise delete it.
4. Use the restricted form, and no other invention, where `@` is forbidden.
5. Never represent an EMT instant as a binary floating-point day count in an API. Use integers
   (nanoseconds or the platform's native instant type) or decimal strings.

## 5. Library conformance

A conforming library:

1. Converts between the platform's native instant type(s) and EMT fields, and exposes
   `week_year`, `day`, `ns_of_day` (or the native resolution), `weekday`, `week`, `quarter`,
   `leap_week`, `long_year`, `mjd_day`.
2. Formats every form in §3 and parses stamp, restricted, URL, day-count and time-alone forms.
3. Passes every case in `vectors/vectors.json`: all `instants` rows field-for-field (to the
   platform's instant resolution — a platform with microsecond instants tests the vectors it can
   represent and states so), all `parse_ok`, `parse_url_ok`, `time_ok`, `years`, `plus_years`,
   `durations`, `roundtrip`, `duration_ok`, `duration_roundtrip`, and rejects every string in `parse_bad`, `time_bad`
   and `duration_bad`; and the §3a and §3b sections (`words`, `recur_*`, `next_quarterly`, `units`,
   `duration_units`, `duration_words*`, `moons*`), rejecting every `*_bad` string.
4. Obeys the naming rule (no bare `year`) and the no-float rule.
5. Provides adapters to the platform's major date/time libraries that go through the instant.

`vectors.json` stores 64-bit-overflowing integers as decimal strings. Its instants span years
−5000 to 20000; a platform whose native type cannot represent some of them skips those rows
explicitly and reports how many.

## Changes

- **Draft 7:** `dd` (deciday) and `cd` (centiday) in durations (`1dd` and `1cd` were errors in draft 6);
  unit constants and durations in words (§3b), with the everyday names deci, centi, milli, micro; optional
  four-week moons and the `moon` words style (§3a). No earlier vector changed except `duration_ok`
  (cases added) and `duration_bad` (`1dd`, `1cd` removed, new bad strings added).
- **Draft 6:** 1-based labels, dates in words, strict reading and recurrences (§3a).
