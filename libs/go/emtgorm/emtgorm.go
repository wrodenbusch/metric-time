// Package emtgorm provides GORM data types for Earth Metric Time instants.
//
//	type Event struct {
//		ID    uint
//		At    emtgorm.Instant   // a native timestamp column (timestamptz on PostgreSQL)
//		Exact emtgorm.UnixNano  // a bigint of nanoseconds since the Unix epoch
//		Seen  *emtgorm.Instant  // nullable
//	}
//
// [Instant] is stored as the database's native timestamp, so it sorts, compares and
// indexes as a time; databases keep microseconds at best, so the sub-microsecond part
// is dropped. [UnixNano] is exact to the nanosecond for instants between 1677 and 2262.
// Both embed emt.Instant, so every method of the core type is available on them.
package emtgorm

import (
	"database/sql/driver"
	"fmt"

	"earthmetrictime.com/go/emt"
	"gorm.io/gorm"
	"gorm.io/gorm/schema"
)

// Instant is an emt.Instant stored in a native timestamp column.
type Instant struct{ emt.Instant }

// Of wraps a core instant.
func Of(i emt.Instant) Instant { return Instant{i} }

// GormDataType implements schema.GormDataTypeInterface.
func (Instant) GormDataType() string { return "time" }

// GormDBDataType implements migrator.GormDataTypeInterface: the column type per dialect.
func (Instant) GormDBDataType(db *gorm.DB, _ *schema.Field) string {
	switch db.Dialector.Name() {
	case "postgres":
		return "timestamptz"
	case "mysql":
		return "datetime(6)"
	case "sqlserver":
		return "datetimeoffset"
	default: // sqlite and others
		return "datetime"
	}
}

// UnixNano is an emt.Instant stored as a bigint of nanoseconds since the Unix epoch.
type UnixNano struct{ emt.Instant }

// NanoOf wraps a core instant.
func NanoOf(i emt.Instant) UnixNano { return UnixNano{i} }

// GormDataType implements schema.GormDataTypeInterface.
func (UnixNano) GormDataType() string { return "bigint" }

// Value implements driver.Valuer. It fails for an instant outside the int64 nanosecond
// range (1677 to 2262) rather than storing a saturated value.
func (u UnixNano) Value() (driver.Value, error) {
	ns, ok := u.Instant.UnixNano()
	if !ok {
		return nil, fmt.Errorf("emtgorm: %s does not fit a bigint of nanoseconds (1677 to 2262 only)", u.DateString())
	}
	return ns, nil
}

// Scan implements sql.Scanner.
func (u *UnixNano) Scan(src any) error {
	switch v := src.(type) {
	case int64:
		u.Instant = emt.FromUnixNano(v)
		return nil
	case nil:
		return fmt.Errorf("emtgorm: cannot scan NULL into a UnixNano; use *emtgorm.UnixNano")
	}
	return fmt.Errorf("emtgorm: cannot scan %T into a UnixNano", src)
}
