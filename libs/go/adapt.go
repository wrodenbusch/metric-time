package emt

import (
	"database/sql/driver"
	"fmt"
	"log/slog"
	"time"
)

// Compile-time checks of the interfaces Instant implements.
var (
	_ fmt.Stringer   = Instant{}
	_ driver.Valuer  = Instant{}
	_ slog.LogValuer = Instant{}
)

// MarshalText implements encoding.TextMarshaler, and through it encoding/json (an
// Instant becomes a JSON string, and works as a map key) and encoding/xml. The text is
// the stamp with all 18 fraction digits.
//
// With 14 or more fraction digits a stamp carries a nanosecond instant exactly, so
// UnmarshalText(MarshalText(i)) == i. (Shorter stamps are readings, not encodings.)
func (i Instant) MarshalText() ([]byte, error) {
	return i.AppendFormat(make([]byte, 0, 40), FormStamp, MaxPrecision)
}

// UnmarshalText implements encoding.TextUnmarshaler using Parse (stamp, restricted or
// MJD form; strict).
func (i *Instant) UnmarshalText(text []byte) error {
	v, err := Parse(string(text))
	if err != nil {
		return err
	}
	*i = v
	return nil
}

// Value implements database/sql/driver.Valuer. The instant is stored as a UTC
// time.Time, the database's native timestamp, so that it round-trips exactly (to the
// column's resolution) and sorts, compares and indexes as a time; stamp strings only
// sort correctly for week-years 0000-9999. Use Stamp to store a readable column as well.
func (i Instant) Value() (driver.Value, error) { return i.Time(), nil }

// Scan implements database/sql.Scanner. It accepts a time.Time; or a string or []byte
// holding anything Parse accepts, or the timestamp text that drivers return for text
// and untyped columns: RFC 3339 ("2026-12-10T20:41:48.123456Z"), or SQL style
// ("2026-12-10 20:41:48.123456", optionally followed by a numeric offset such as "+00"
// or "+05:30"). SQL-style text without an offset is read as UTC, which is how EMT
// values are stored. Fractional seconds are optional and may have up to nine digits.
func (i *Instant) Scan(src any) error {
	switch v := src.(type) {
	case time.Time:
		*i = FromTime(v)
		return nil
	case string:
		return i.scanText(v)
	case []byte:
		return i.scanText(string(v))
	case nil:
		return fmt.Errorf("emt: cannot scan NULL into an Instant; use sql.Null[emt.Instant]")
	}
	return fmt.Errorf("emt: cannot scan %T into an Instant", src)
}

// sqlTimestampLayouts are the text forms of timestamps that database drivers return
// (MySQL without parseTime, SQLite TEXT/DATETIME, PostgreSQL text output).
var sqlTimestampLayouts = [...]string{
	time.RFC3339Nano,
	"2006-01-02 15:04:05.999999999Z07:00",
	"2006-01-02 15:04:05.999999999Z07",
	"2006-01-02 15:04:05.999999999",
	"2006-01-02T15:04:05.999999999",
}

func (i *Instant) scanText(s string) error {
	v, err := Parse(s)
	if err == nil {
		*i = v
		return nil
	}
	for _, layout := range sqlTimestampLayouts {
		if t, terr := time.ParseInLocation(layout, s, time.UTC); terr == nil {
			*i = FromTime(t)
			return nil
		}
	}
	return err
}

// LogValue implements slog.LogValuer. Machine logs stay on ISO 8601 UTC and carry the
// EMT stamp as an additional field (SPEC section 4.3), because log scrubbers that
// redact e-mail addresses would otherwise delete a bare stamp.
func (i Instant) LogValue() slog.Value {
	return slog.GroupValue(
		slog.String("iso", i.Time().Format(time.RFC3339Nano)),
		slog.String("emt", i.String()),
	)
}
