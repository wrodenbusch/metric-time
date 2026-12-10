# earthmetrictime — Earth Metric Time for Dart and Flutter

Earth Metric Time writes any instant as plain decimal numbers that read the same everywhere on
Earth: `2026@346.534` is week-year 2026, day 346, 53.4 % of the UTC day elapsed. This package is pure
Dart with no dependencies, so it runs unchanged on the VM, in Flutter and on the web; it converts
`DateTime` to and from EMT and formats and strictly parses every written form of the
[specification](../../SPEC.md).

## Install

```yaml
dependencies:
  earthmetrictime: ^0.1.0     # not yet published; until then use  path: .../libs/dart
```

## Example

```dart
import 'package:earthmetrictime/earthmetrictime.dart';

final t = EmtInstant.parse('2026@346.534');           // strict; throws EmtFormatException
print('$t  ${t.stamp(3)}  ${t.time()}');              // 2026@346.53400  2026@346.534  534emt
print('${t.weekYear} ${t.day} ${t.weekday}');         // 2026 346 3   (0 = Monday)
print(t.toDateTime());                                // 2026-12-10 12:48:57.600Z
print(EmtInstant.fromDateTime(DateTime.now()));       // or EmtInstant.now()
```

The same code is in [`example/example.dart`](example/example.dart), which is run as part of the checks.

## `weekYear` is not the Gregorian year

The year of an EMT date is the ISO 8601 week-numbering year. It differs from the Gregorian year on a
few days around most New Years: **1 January 2027 is `2026@368`**. There is deliberately nothing called
`year` in this package — use `weekYear`, and convert to and from other calendars through the instant
(`fromDateTime` / `toDateTime`), never by copying the year number. Days, weeks, weekdays (`0` =
Monday, unlike `DateTime.weekday`) and quarters all count from 0.

## Adapters

| Dart type | From EMT | To EMT | Notes |
|---|---|---|---|
| `DateTime` | `t.toDateTime()` (UTC) | `EmtInstant.fromDateTime(dt)`, `EmtInstant.now()` | To EMT is exact. From EMT truncates to DateTime's resolution: microseconds on the VM, milliseconds on the web. Local or UTC makes no difference. |
| `Duration` | — | `t.add(duration)`, `durationToNanoseconds(d)` | Exact (microseconds). |
| `BigInt` Unix nanoseconds | `t.unixNanoseconds` | `EmtInstant.fromUnixNanoseconds(ns)` | The exact form on every platform. |
| `BigInt` nanosecond durations | `a.difference(b)` | `t.addNanoseconds(ns)` | `formatDuration` writes `62.5md`, `parseDuration` reads it. |
| JSON (`dart:convert`) | `jsonEncode(t)` via `toJson()` | `EmtInstant.parse(string)` | The 18-digit stamp, which round-trips exactly. |
| `String` | `toString()`, `stamp(p)`, `date()`, `restricted(p)`, `url(p)`, `short(p)`, `time(p)`, `clock(p)`, `mjd(p)`, `spoken()` | `parse`, `tryParse`, `parseUrl`, `parseTime` | Fractions are truncated, never rounded; 0–18 digits. |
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
user and a host. Check `isStamp(s)` before classifying text as an address, host or mention, never
auto-link a stamp, and in URLs use `t.url(3)` (`2026%40346.534`) in the path or query — never directly
after `//`. Where `@` is forbidden use `t.restricted(3)` (`2026emt346.534`) and nothing else.

See [STATUS.md](STATUS.md) for exactly what has been tested.
