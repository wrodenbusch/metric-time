## 0.1.0

Initial release, implementing SPEC 1.0 draft 7 (https://earthmetrictime.org).

- Draft 7: decidays (`dd`) and centidays (`cd`) in durations; the unit constants
  `emtDay`, `emtDeciday`, `emtCentiday`, `emtMilliday`, `emtMicroday`; durations in words
  (`emtDurationWords`, "2 centi" / "2 centidays", and strict `emtParseDurationWords`);
  moons (`moon`, `dayOfMoon`, the `moon` words style, "moon 13, day 11, 2026").

- `EmtInstant`: stamps, restricted, URL, short, time, clock and MJD forms; strict parsing;
  conversion to and from `DateTime` and `BigInt` Unix nanoseconds; arithmetic.
- 1-based display labels (`isoWeek`, `isoWeekday`, `quarterNumber`, `weekOfQuarter`,
  `weekdayName`), dates in words (`words`, `emtParseWords`) and quarterly recurrences
  (`emtNthWeekdayOfQuarter`, `emtNthWeekdayOfYear`, `emtNextQuarterly`).
- Durations in days, millidays and microdays; the spoken form of a time.
- Passes the full shared test vectors on the VM and compiled to JavaScript.
