package emt

import (
	"encoding/json"
	"errors"
	"strings"
	"testing"
	"time"
)

// Review S6: parse errors carry the input, and still match ErrSyntax / ErrRange.
func TestParseErrorCarriesInput(t *testing.T) {
	checks := []struct {
		input string
		err   error
		want  error
	}{
		{"2026@346.53x", second(Parse("2026@346.53x")), ErrSyntax},
		{"2025@364", second(Parse("2025@364")), ErrRange},
		{"2026%40999", second(ParseURL("2026%40999")), ErrRange},
		{"534", second(ParseTimeOfDay("534")), ErrSyntax},
		{"1.5x", second(ParseDuration("1.5x")), ErrSyntax},
		{"1.5x", second(ParseBigDuration("1.5x")), ErrSyntax},
		{"999999999999d", second(ParseDuration("999999999999d")), ErrRange},
	}
	for _, c := range checks {
		var pe *ParseError
		if !errors.As(c.err, &pe) || pe.Input != c.input || !errors.Is(c.err, c.want) {
			t.Errorf("error for %q = %v; want a *ParseError wrapping %v", c.input, c.err, c.want)
			continue
		}
		if !strings.Contains(c.err.Error(), `"`+c.input+`"`) {
			t.Errorf("message %q does not quote the input", c.err.Error())
		}
	}
	var i Instant
	err := json.Unmarshal([]byte(`"not-a-stamp"`), &i)
	if !errors.Is(err, ErrSyntax) || !strings.Contains(err.Error(), "not-a-stamp") {
		t.Errorf("json.Unmarshal error does not name the value: %v", err)
	}
}

func second[T any](_ T, err error) error { return err }

// Review S4: Scan reads the timestamp text that MySQL (without parseTime), SQLite and
// PostgreSQL's text protocol return, not only EMT text.
func TestScanTimestampText(t *testing.T) {
	want := FromTime(time.Date(2026, 12, 10, 20, 41, 48, 123456000, time.UTC))
	for _, s := range []string{
		"2026-12-10 20:41:48.123456",
		"2026-12-10T20:41:48.123456Z",
		"2026-12-10T21:41:48.123456+01:00",
		"2026-12-10 20:41:48.123456+00",
		"2026-12-10 22:41:48.123456+02:00",
		"2026-12-10T20:41:48.123456",
	} {
		var i Instant
		if err := i.Scan(s); err != nil || i != want {
			t.Errorf("Scan(%q) = %v, %v; want %v", s, i, err, want)
		}
		if err := i.Scan([]byte(s)); err != nil || i != want {
			t.Errorf("Scan([]byte %q) = %v, %v", s, i, err)
		}
	}
	var i Instant
	if err := i.Scan("2026-12-10 20:41:48"); err != nil || i != FromTime(time.Date(2026, 12, 10, 20, 41, 48, 0, time.UTC)) {
		t.Errorf("Scan without fraction = %v, %v", i, err)
	}
	if err := i.Scan("2026@346.534"); err != nil || i.Stamp(3) != "2026@346.534" {
		t.Errorf("Scan of a stamp = %v, %v", i, err)
	}
	if err := i.Scan("tomorrow"); !errors.Is(err, ErrSyntax) {
		t.Errorf("Scan of garbage: %v", err)
	}
}

// Review N4 and N5.
func TestIsZeroAndErrStyle(t *testing.T) {
	if !(Instant{}).IsZero() || FromUnixNano(1).IsZero() {
		t.Error("IsZero")
	}
	if _, err := (Instant{}).Format(Form(99), 3); !errors.Is(err, ErrStyle) {
		t.Errorf("unknown Form: %v", err)
	}
	if _, err := FormatDuration(1, Unit(99), 3); !errors.Is(err, ErrStyle) {
		t.Errorf("unknown Unit: %v", err)
	}
}
