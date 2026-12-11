package emt

import (
	"errors"
	"math"
	"strings"
	"testing"
	"time"
)

func TestDurationWordsSpecExamples(t *testing.T) {
	for _, c := range []struct {
		d     time.Duration
		unit  Unit
		style DurationStyle
		prec  int
		want  string
	}{
		{30 * time.Minute, AutoUnit, DurationShort, 0, "2 centi"},
		{3 * time.Hour, AutoUnit, DurationShort, 0, "1 deci"},
		{36 * time.Hour, AutoUnit, DurationShort, 0, "1 day"},
		{36 * time.Hour, AutoUnit, DurationFormal, 1, "1.5 days"},
		{Day, Days, DurationFormal, 1, "1.0 days"},
		{Day / 2, Days, DurationShort, 1, "0.5 days"},
		{2 * Centiday, Centidays, DurationFormal, 0, "2 centidays"},
		{-Deciday, AutoUnit, DurationFormal, 0, "-1 deciday"},
		{time.Duration(math.MinInt64), AutoUnit, DurationShort, 0, "-106751 days"},
		{1, AutoUnit, DurationShort, 0, "0 micro"},
	} {
		if got, err := DurationWords(c.d, c.unit, c.style, c.prec); err != nil || got != c.want {
			t.Errorf("DurationWords(%d, %d, %d, %d) = %q, %v; want %q", c.d, c.unit, c.style, c.prec, got, err, c.want)
		}
	}
	if _, err := DurationWords(1, Unit(42), DurationShort, 0); !errors.Is(err, ErrStyle) {
		t.Errorf("unknown unit: %v", err)
	}
	if _, err := DurationWords(1, Days, DurationStyle(9), 0); !errors.Is(err, ErrStyle) {
		t.Errorf("unknown style: %v", err)
	}
	if _, err := DurationWords(1, Days, DurationShort, 19); !errors.Is(err, ErrPrecision) {
		t.Errorf("precision 19: %v", err)
	}
	if s, _ := FormatDuration(2*Centiday, Centidays, 0); s != "2cd" {
		t.Errorf("FormatDuration in cd = %q", s)
	}
}

// A number followed by letters must not smuggle a different unit symbol into the
// duration grammar: "2m days" would otherwise read as "2md".
func TestParseDurationWordsUnitSmuggling(t *testing.T) {
	for _, s := range []string{"2m days", "2c deci", "2d day", "1 d", "2 µ", "2 dd"} {
		if _, err := ParseDurationWords(s); !errors.Is(err, ErrSyntax) {
			t.Errorf("ParseDurationWords(%q): %v; want ErrSyntax", s, err)
		}
	}
	if _, err := ParseDurationWords("9999999999 days"); !errors.Is(err, ErrRange) {
		t.Errorf("too large for time.Duration: %v", err)
	}
}

// Anything ParseDurationWords accepts names a unit and style; writing the parsed value
// back in that unit, style and precision and reading it again gives the same value. (The
// written text can differ from the input when the input names an interval narrower than
// a nanosecond, such as "0.000000000001000 days", which no nanosecond value formats to.)
func FuzzParseDurationWords(f *testing.F) {
	for _, s := range []string{"2 centi", "1 deciday", "0.5 days", "-1 day", "86.4 milli", "1 days", "2m days", "0 microdays"} {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		d, err := ParseDurationWords(s)
		if err != nil {
			return
		}
		sp := strings.IndexByte(s, ' ')
		num, word := s[:sp], s[sp+1:]
		prec := 0
		if k := strings.IndexByte(num, '.'); k >= 0 {
			prec = len(num) - k - 1
		}
		for st := range durationNames {
			for k, names := range durationNames[st] {
				if word != names[0] && word != names[1] {
					continue
				}
				w, err := DurationWords(d, wordUnits[k], DurationStyle(st), prec)
				if err != nil {
					t.Fatalf("DurationWords: %v", err)
				}
				if again, err := ParseDurationWords(w); err != nil || again != d {
					t.Errorf("%q -> %d -> %q -> %d, %v", s, d, w, again, err)
				}
				return
			}
		}
		t.Errorf("ParseDurationWords(%q) accepted an unknown unit name", s)
	})
}
