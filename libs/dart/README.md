# earthmetrictime — Earth Metric Time for Dart and Flutter

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package is pure
Dart with no dependencies, so it runs unchanged on the VM, in Flutter and on the web; it converts
`DateTime` to and from EMT and formats and strictly parses every written form of the
[specification](https://github.com/wrodenbusch/metric-time/blob/main/SPEC.md)
(also at <https://earthmetrictime.org>).

## Install

Not yet published on pub.dev. Once it is, this will work:

```sh
dart pub add earthmetrictime        # or: flutter pub add earthmetrictime
```

which adds `earthmetrictime: ^0.1.0` under `dependencies` in `pubspec.yaml`.

## Example

```dart
import 'package:earthmetrictime/earthmetrictime.dart';

final t = EmtInstant.parse('2026@346.534');           // strict; throws EmtFormatException
print('$t  ${t.stamp(3)}  ${t.time()}');              // 2026@346.53400  2026@346.534  534emt
print(t.words(EmtWordsStyle.display));                // Thursday · week 50 · Q4
print(t.words());                                     // the 11th Thursday of Q4 2026
print(t.toDateTime());                                // 2026-12-10 12:48:57.600Z
print(EmtInstant.fromDateTime(DateTime.now()));       // or EmtInstant.now()
```

The same code is in [`example/example.dart`](example/example.dart), which is run as part of the checks.

## `weekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this package — use `weekYear`, and convert to and from other calendars through the instant
(`fromDateTime` / `toDateTime`), never by copying the year number.

## Day numbers count from 0; week and quarter labels from 1

A day number is a measurement (days elapsed), so `day` counts from 0. For arithmetic, `week`,
`weekday` (`0` = Monday) and `quarter` also count from 0. For display use the labels, which count
from 1 like every calendar's: `isoWeek` (1–53, the ISO 8601 week), `isoWeekday` (1 = Monday, as in
`DateTime.weekday`), `quarterNumber` (1–4) and `weekOfQuarter` (1–13). The leap week (days 364–370)
belongs to no quarter, so those two are `null` there. `2026@346` displays as
`Thursday · week 50 · Q4`.

## Dates in words and recurrences

| Style (`EmtWordsStyle`) | `2026@346` | In the leap week (`2026@368`) |
|---|---|---|
| `day` | `2026 day 346` | `2026 day 368` |
| `quarter` (default) | `the 11th Thursday of Q4 2026` | `leap Friday 2026` |
| `season` | `the 11th Thursday of Fall 2026` | `leap Friday 2026` |
| `year` | `the 50th Thursday of 2026` | `the 53rd Friday of 2026` |
| `week` | `Thursday of week 50, 2026` | `Friday of week 53, 2026` |
| `display` | `Thursday · week 50 · Q4` | `Friday · leap week` |

`EmtInstant.parseWords` / `emtParseWords` read every style but `display` back, strictly (exact
casing and spacing, the right ordinal suffix; "Autumn" is accepted for "Fall"). Recurrences:
`emtNthWeekdayOfQuarter(2026, 4, -1, 5)` is the day number of the last Friday of Q4,
`emtNthWeekdayOfYear(2026, 50, 4)` the 50th Thursday, and `t.nextQuarterly(3, 1)` the start of the
next "third Monday of the quarter" after `t`. English only in this version.

A week-year also divides into 13 optional four-week **moons** (display labels, like quarters):
`t.moon` (1–13) and `t.dayOfMoon` (1–28), `null` in the leap week, and the `moon` style writes
`2026@346` as `moon 13, day 11, 2026` (the leap form in the leap week) and reads it back.

## Units of duration

| Constant | Symbol | Formal name | Everyday name | Length |
|---|---|---|---|---|
| `emtDay` | `d` | day | day | 24 h |
| `emtDeciday` | `dd` | deciday | deci | 2 h 24 min |
| `emtCentiday` | `cd` | centiday | centi | 14 min 24 s |
| `emtMilliday` | `md` | milliday | milli | 86.4 s |
| `emtMicroday` | `ud` | microday | micro | 0.0864 s |

The constants are `int` nanoseconds (exact on the web too); `EmtDurationUnit` carries the same units
with `.nanoseconds` and `.duration` (a Dart `Duration`, exact). A clock reading is read digit by
digit: `.534` is 5 deci, 3 centi, 4 milli.

```dart
final half = BigInt.from(30 * 60) * BigInt.from(1000000000);   // 30 minutes in ns
emtFormatDuration(half, unit: EmtDurationUnit.centidays, precision: 2);  // 2.08cd
emtParseDuration('2cd');                                       // 1728000000000 ns
emtDurationWords(half);                                        // 2 centi
emtDurationWords(half, style: EmtDurationStyle.formal);        // 2 centidays
emtParseDurationWords('1 deciday');                            // 8640000000000 ns
```

`emtDurationWords` writes the number exactly as `emtFormatDuration` does (truncated, `precision`
decimals, default 0), singular only for exactly `1` or `-1`; with no `unit` it picks the largest unit
that holds one whole. `emtParseDurationWords` reads both styles back strictly.

## Adapters

| Dart type | From EMT | To EMT | Notes |
|---|---|---|---|
| `DateTime` | `t.toDateTime()` (UTC) | `EmtInstant.fromDateTime(dt)`, `EmtInstant.now()` | To EMT is exact. From EMT truncates to DateTime's resolution: microseconds on the VM, milliseconds on the web. Local or UTC makes no difference. |
| `Duration` | — | `t.add(duration)`, `emtDurationToNanoseconds(d)` | One way only: Duration to nanoseconds, exact. |
| `BigInt` Unix nanoseconds | `t.unixNanoseconds` | `EmtInstant.fromUnixNanoseconds(ns)` | The exact form on every platform. |
| `BigInt` nanosecond durations | `a.difference(b)` | `t.addNanoseconds(ns)` | `emtFormatDuration` writes `62.5md` or `2cd`, `emtParseDuration` reads `d`, `dd`, `cd`, `md`, `ud`; `emtDurationWords` / `emtParseDurationWords` for "2 centi". |
| JSON (`dart:convert`) | `jsonEncode(t)` via `toJson()` | `EmtInstant.fromJson(string)` | The 18-digit stamp, which round-trips exactly. |
| `String` | `toString()`, `stamp(p)`, `date()`, `restricted(p)`, `url(p)`, `short(p)`, `time(p)`, `clock(p)`, `mjd(p)`, `spoken()`, `words(style)` | `parse`, `tryParse`, `parseUrl`, `parseWords`, `emtParseTime` | Fractions are truncated, never rounded; 0–18 digits. |
| `Comparable`, `==`, `hashCode` | yes | — | Sorts; works in sets and as a map key. |

## Integers on the web

Compiled to JavaScript, a Dart `int` is a double, exact only up to 2^53 — and nanoseconds since 1970
pass 2^53 after 104 days. This package therefore never puts them in an `int`: an `EmtInstant` holds a
Unix day number and the nanoseconds of that day (both far below 2^53) and uses `BigInt` for anything
larger, which is why `unixNanoseconds` and durations are `BigInt`. The whole test suite, including
all the shared vectors, is run both on the VM and compiled with dart2js under Node. `dart2wasm` has
not been tried.

Resolution is one nanosecond everywhere; the supported range is week-years −999,999,999 to
999,999,999 (`DateTime` itself reaches about ±273,000 years; `toDateTime()` throws beyond that).
With 14 or more fraction digits a stamp carries the instant exactly: `EmtInstant.parse(t.stamp(18)) == t`.

## A stamp is not an e-mail address

`2026@346.534` has the shape of `user@host`, and `Uri.parse('http://2026@046.534/')` reads it as a
user and a host. Check `emtIsStamp(s)` before classifying text as an address, host or mention, never
auto-link a stamp, and in URLs use `t.url(3)` (`2026%40346.534`) in the path or query — never directly
after `//`. Where `@` is forbidden use `t.restricted(3)` (`2026emt346.534`) and nothing else.

Every top-level name starts with `emt` or `Emt`, so importing the package does not clash with
names in your application.

`dart pub global activate earthmetrictime` installs a small `emt` command (`emt now`,
`emt words 2026@346`, `emt unwords "Thursday of week 50, 2026"`, `emt parse …`); `emt` alone prints
its usage.

## Licence

MIT OR Apache-2.0, at your option; see [LICENSE](LICENSE).

See [STATUS.md](STATUS.md) for exactly what has been tested.
