// Package emtpgx stores Earth Metric Time instants in PostgreSQL through pgx v5.
//
// An emt.Instant already works with pgx and with database/sql unchanged, because it
// implements driver.Valuer and sql.Scanner and travels as a native timestamp:
//
//	var at emt.Instant
//	err := conn.QueryRow(ctx, "select created_at from events where id = $1", id).Scan(&at)
//
// This package adds two nullable types for pgx's native (binary) path:
//
//   - [Timestamptz] for timestamptz and timestamp columns. PostgreSQL timestamps count
//     microseconds, so the sub-microsecond part of an instant is dropped (floored) on
//     the way in; everything else is exact, and the column sorts, compares and indexes
//     as a time.
//   - [UnixNano] for a bigint column holding nanoseconds since the Unix epoch: exact to
//     the nanosecond, for instants between 1677 and 2262.
//
// Machine data stays in the database's native types; write the stamp (emt.Instant.Stamp)
// to a text column as well if people will read the table (SPEC section 4.3).
package emtpgx

import (
	"fmt"

	"earthmetrictime.org/go/emt"
	"github.com/jackc/pgx/v5/pgtype"
)

// Timestamptz is a nullable instant for timestamptz and timestamp columns.
type Timestamptz struct {
	Instant emt.Instant
	Valid   bool // false is SQL NULL
}

// Of wraps an instant as a non-NULL Timestamptz.
func Of(i emt.Instant) Timestamptz { return Timestamptz{Instant: i, Valid: true} }

var (
	_ pgtype.TimestamptzScanner = (*Timestamptz)(nil)
	_ pgtype.TimestamptzValuer  = Timestamptz{}
	_ pgtype.TimestampScanner   = (*Timestamptz)(nil)
	_ pgtype.TimestampValuer    = Timestamptz{}
	_ pgtype.Int64Scanner       = (*UnixNano)(nil)
	_ pgtype.Int64Valuer        = UnixNano{}
)

// ScanTimestamptz implements pgtype.TimestamptzScanner. PostgreSQL's 'infinity' and
// '-infinity' have no Earth Metric Time equivalent and are an error.
func (t *Timestamptz) ScanTimestamptz(v pgtype.Timestamptz) error {
	if !v.Valid {
		*t = Timestamptz{}
		return nil
	}
	if v.InfinityModifier != pgtype.Finite {
		return fmt.Errorf("emtpgx: cannot represent %v as an Earth Metric Time instant", v.InfinityModifier)
	}
	*t = Of(emt.FromTime(v.Time))
	return nil
}

// TimestamptzValue implements pgtype.TimestamptzValuer.
func (t Timestamptz) TimestamptzValue() (pgtype.Timestamptz, error) {
	if !t.Valid {
		return pgtype.Timestamptz{}, nil
	}
	return pgtype.Timestamptz{Time: t.Instant.Time(), Valid: true}, nil
}

// ScanTimestamp implements pgtype.TimestampScanner for timestamp (without time zone)
// columns, which are read as UTC.
func (t *Timestamptz) ScanTimestamp(v pgtype.Timestamp) error {
	return t.ScanTimestamptz(pgtype.Timestamptz{Time: v.Time, InfinityModifier: v.InfinityModifier, Valid: v.Valid})
}

// TimestampValue implements pgtype.TimestampValuer; the value is written in UTC.
func (t Timestamptz) TimestampValue() (pgtype.Timestamp, error) {
	if !t.Valid {
		return pgtype.Timestamp{}, nil
	}
	return pgtype.Timestamp{Time: t.Instant.Time(), Valid: true}, nil
}

// UnixNano is a nullable instant for a bigint column of nanoseconds since the Unix
// epoch. It is exact, and limited to what an int64 can hold (1677 to 2262).
type UnixNano struct {
	Instant emt.Instant
	Valid   bool // false is SQL NULL
}

// NanoOf wraps an instant as a non-NULL UnixNano.
func NanoOf(i emt.Instant) UnixNano { return UnixNano{Instant: i, Valid: true} }

// ScanInt64 implements pgtype.Int64Scanner.
func (u *UnixNano) ScanInt64(v pgtype.Int8) error {
	if !v.Valid {
		*u = UnixNano{}
		return nil
	}
	*u = NanoOf(emt.FromUnixNano(v.Int64))
	return nil
}

// Int64Value implements pgtype.Int64Valuer. It fails for an instant outside the int64
// nanosecond range rather than storing a saturated value.
func (u UnixNano) Int64Value() (pgtype.Int8, error) {
	if !u.Valid {
		return pgtype.Int8{}, nil
	}
	ns, ok := u.Instant.UnixNano()
	if !ok {
		return pgtype.Int8{}, fmt.Errorf("emtpgx: %s does not fit a bigint of nanoseconds (1677 to 2262 only)", u.Instant.DateString())
	}
	return pgtype.Int8{Int64: ns, Valid: true}, nil
}
