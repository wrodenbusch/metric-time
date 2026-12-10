# emtpgx — Earth Metric Time in PostgreSQL through pgx v5

Nullable Earth Metric Time types for [pgx](https://github.com/jackc/pgx) v5's native path, so that
instants are stored as real PostgreSQL timestamps. It sits on top of the dependency-free core
package `earthmetrictime.com/go/emt`.

```sh
go get earthmetrictime.com/go/emt/emtpgx       # once published (not yet); requires Go 1.25 or later
```

```go
at, _ := emt.Parse("2026@346.534")
_, err := conn.Exec(ctx, `insert into events (at, at_ns) values ($1, $2)`, emtpgx.Of(at), emtpgx.NanoOf(at))

var got emtpgx.Timestamptz
err = conn.QueryRow(ctx, `select at from events limit 1`).Scan(&got)   // got.Valid, got.Instant
fmt.Println(got.Instant.Stamp(3), got.Instant.WeekYear())              // 2026@346.534 2026
```

| Type | PostgreSQL column | Exactness |
|---|---|---|
| `emtpgx.Timestamptz` | `timestamptz`, `timestamp` (read and written as UTC) | microseconds: the sub-microsecond part is floored. Range 4713 BC to 294276 AD. `infinity` is an error. |
| `emtpgx.UnixNano` | `bigint` | exact nanoseconds; instants from 1677 to 2262 (an error outside, never a saturated value) |
| plain `emt.Instant` | `timestamptz` | works unchanged with pgx and with `database/sql`, non-NULL only |

**`WeekYear` is not the Gregorian year.** The year of an EMT date is the ISO week-numbering year:
1 January 2027 is `2026@368`. In SQL the matching functions are `extract(isoyear …)`, `IYYY`, `IW`
and `ID`, never `extract(year …)`.

Keep the native column as the machine value and, if people read the table, add a text column with
`Instant.Stamp(…)` beside it; a stamp looks like an e-mail address and log scrubbers may redact it.

See [STATUS.md](STATUS.md) for what has been tested.

## Requirements

Go 1.25 or later (the core package alone needs only Go 1.22). The minimum versions in `go.mod` are
chosen to be free of known vulnerabilities (`govulncheck` clean on 2026-12-10).

## Licence

MIT OR Apache-2.0, at your option. Both texts ship in this module (`LICENSE-MIT`, `LICENSE-APACHE`).
