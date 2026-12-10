# emtgorm — Earth Metric Time data types for GORM

Column types for [GORM](https://gorm.io) that store Earth Metric Time instants natively. It sits on
top of the dependency-free core package `earthmetrictime.com/go/emt`.

```sh
go get earthmetrictime.com/go/emt/emtgorm     # not yet published; use a replace directive until then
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
