# Earth Metric Time

> **Note.** This is the original statement of intent. Several details below were changed after an adversarial review
> (notation is now `2026@346.534`, the one-number form is the Modified Julian Date, the spoken form carries the suffix
> "EMT"). `SPEC.md` is authoritative wherever the two differ.

## The problem

What time is it? It is one of the most often asked questions anywhere, and it seems simple to answer. You look at your watch or phone and read "12:50".

"Twelve fifty" is not a number. It is two numbers, and they do not share a base. Taken as a whole, the system we use to tell time runs on five number bases at once, plus two counts that have no fixed base at all:

- **Base 24** for the hours of the day, in much of the world.
- **Base 12** for the hours everywhere else, where the count runs 12, 1, 2 … 11, so "12" is doing the job of zero. The months of the year are base 12 as well.
- **Base 2** for AM and PM, which the 12-hour clock needs to say which half of the day it means.
- **Base 60** for minutes and for seconds.
- **Base 10** for fractions of a second, and for counting the years.
- **No consistent base** for the days in a month, which may be 28, 29, 30 or 31.
- **No consistent base** for the days in a year, which may be 365 or 366.

The week adds a cycle of seven that fits neither the month nor the year. Every one of these is written in decimal digits and spoken as if it were an ordinary number. To say when something happened takes six numbers and a time zone.

## The unit

Earth Metric Time is built on one unit, the day, and the standard metric prefixes.

The day (symbol d) is listed in the SI Brochure as a non-SI unit accepted for use with the SI, defined as exactly 86,400 seconds, or 794,243,384,928,000 periods of the caesium-133 radiation that defines the second. The SI does not itself apply prefixes to the day; Earth Metric Time does. The second remains the unit of physics.

| Unit | Fraction of a day | In conventional units |
|---|---|---|
| day (d) | 1 | 24 hours |
| deciday | 1/10 | 2 hours 24 minutes |
| centiday | 1/100 | 14 minutes 24 seconds |
| milliday (md) | 1/1,000 | 1 minute 26.4 seconds |
| microday (µd) | 1/1,000,000 | 86.4 milliseconds |

Deciday and centiday are written out in full: "cd" is already the candela, and "dd" is awkward.

## The time of day

The time is the fraction of the day that has elapsed, written as a decimal: `.2343` means 23.43% of the day is gone. Four digits resolve to 8.64 seconds; add digits for more precision.

There is one clock for the whole Earth. The day begins at midnight UTC and every person reads the same number at the same instant. There are no time zones and no daylight saving. Local life keeps its own hours on the shared clock: a Chicago office that opens at 9 am opens at `.6250` in winter.

Earth Metric Time is an exact conversion of UTC, never a separate count:

    fraction = seconds since midnight UTC / 86,400

Leap seconds are inherited from UTC when they occur. On such a day the final second repeats, as it does in Unix time.

## The calendar

A date and time is two numbers, a year and a day: `2019:177.2343`.

- **The year** is 364 or 371 days long, exactly 52 or 53 weeks. It is the ISO 8601 week-numbering year: it always begins on a Monday, between 29 December and 4 January of the Gregorian calendar, and carries the same year number. 71 years in every 400 have the 53rd week.
- **The day** counts from 0. `177.2343` means 177.2343 days have elapsed since the year began. Days run 0–363, or 0–370 in a long year.
- **The week** survives unchanged. Because every year starts on a Monday, the day number fixes the weekday: `day mod 7` gives 0 for Monday through 6 for Sunday, and `floor(day / 7)` gives the week, 0–51.
- **The quarter** is 13 weeks, 91 days: `floor(day / 91)` gives 0–3. Every quarter of every year is the same length and starts on a Monday.
- **The leap week** is days 364–370 of a long year. It belongs to no quarter, so quarters stay equal in every year.
- **There are no months.** The month is a relic of the lunar cycle, which fits neither the week nor the year. The week is kept, although it does not divide the solar year either, because its rhythm is too deeply embedded in human life to give up; the leap week is the price.

The day is decimal. The year is not, and cannot be: the Earth does not orbit the sun in a round number of days.

## Examples

| Earth Metric Time | Conventional |
|---|---|
| `2019:177.2343` | Wednesday 26 June 2019, 05:37:24 UTC |
| `2026:346.5000` | Thursday 10 December 2026, 12:00:00 UTC |
| `2026:364.0000` | Monday 28 December 2026, 00:00 UTC — first day of the leap week |
| `2027:000.0000` | Monday 4 January 2027, 00:00 UTC |

## Conversion

From a UTC instant:

1. year = ISO week-numbering year
2. day = (ISO week − 1) × 7 + (ISO weekday − 1), where Monday is 1
3. fraction = seconds since midnight UTC / 86,400

Durations are plain decimal days: 90 minutes is 0.0625 d, or 62.5 md.
