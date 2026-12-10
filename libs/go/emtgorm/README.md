# emtgorm — Earth Metric Time data types for GORM

Column types for [GORM](https://gorm.io) that store Earth Metric Time instants natively. It sits on
top of the dependency-free core package `earthmetrictime.com/go/emt`.

```sh
go get earthmetrictime.com/go/emt/emtgorm       # once published (not yet); requires Go 1.25 or later
```

```go
type Event struct {
	ID    uint
	At    emtgorm.Instant  `gorm:"index"` // timestamptz on PostgreSQL
	Exact emtgorm.UnixNano                // bigint, exact nanoseconds
	Seen  *emtgorm.Instant                // nullable
}

db.AutoMigrate(&Event{})
db.Create(&Event{At: emtgorm.Of(emt.Now()), Exact: emtgorm.NanoOf(emt.Now())})
db.Where("at > ?", emtgorm.Of(since)).Order("at").Find(&events)
fmt.Println(events[0].At.Stamp(3), events[0].At.WeekYear())   // every emt.Instant method is available
```

| Type | Column | Exactness |
|---|---|---|
| `emtgorm.Instant` | `timestamptz` (PostgreSQL), `datetime(6)` (MySQL), `datetimeoffset` (SQL Server), `datetime` (SQLite) | the database's resolution, microseconds at best; floored |
| `emtgorm.UnixNano` | `bigint` | exact nanoseconds, 1677 to 2262; an error outside |

**`WeekYear` is not the Gregorian year**: 1 January 2027 is `2026@368`. Convert through the instant,
never by copying a year number.

See [STATUS.md](STATUS.md) for what has been tested.

## Requirements

Go 1.25 or later (the core package alone needs only Go 1.22). The minimum versions in `go.mod` are
chosen to be free of known vulnerabilities (`govulncheck` clean on 2026-12-10).

## Licence

MIT OR Apache-2.0, at your option. Both texts ship in this module (`LICENSE-MIT`, `LICENSE-APACHE`).
