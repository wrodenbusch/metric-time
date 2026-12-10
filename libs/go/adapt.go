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
// A stamp is a reading, not a lossless encoding: fractions of a day are truncated when
// written and floored when read, so UnmarshalText(MarshalText(i)) is i or i minus one
// nanosecond. Where exact round trips matter, store the instant itself (Time, UnixNano,
// or Value for databases) and carry the stamp alongside it.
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
// column's resolution) and sorts and compares correctly; a stamp string would do
// neither (see MarshalText). Use Stamp to store a human-readable column as well.
func (i Instant) Value() (driver.Value, error) { return i.Time(), nil }

// Scan implements database/sql.Scanner. It accepts a time.Time, or a string or []byte
// holding anything Parse accepts.
func (i *Instant) Scan(src any) error {
	switch v := src.(type) {
	case time.Time:
		*i = FromTime(v)
		return nil
	case string:
		return i.UnmarshalText([]byte(v))
	case []byte:
		return i.UnmarshalText(v)
	case nil:
		return fmt.Errorf("emt: cannot scan NULL into an Instant; use sql.Null[emt.Instant]")
	}
	return fmt.Errorf("emt: cannot scan %T into an Instant", src)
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
