package emt

import (
	"errors"
	"strings"
	"testing"
)

func TestOrdinal(t *testing.T) {
	for n, want := range map[int]string{0: "0th", 1: "1st", 2: "2nd", 3: "3rd", 4: "4th", 11: "11th", 12: "12th",
		13: "13th", 20: "20th", 21: "21st", 22: "22nd", 23: "23rd", 53: "53rd", 101: "101st", 111: "111th", 112: "112th"} {
		if got := Ordinal(n); got != want {
			t.Errorf("Ordinal(%d) = %q; want %q", n, got, want)
		}
	}
}

func TestWordsSpecExamples(t *testing.T) {
	for _, c := range []struct {
		y, d  int
		style Style
		want  string
	}{
		{2026, 346, StyleDay, "2026 day 346"},
		{2026, 346, StyleQuarter, "the 11th Thursday of Q4 2026"},
		{2026, 346, StyleSeason, "the 11th Thursday of Fall 2026"},
		{2026, 346, StyleYear, "the 50th Thursday of 2026"},
		{2026, 346, StyleWeek, "Thursday of week 50, 2026"},
		{2026, 346, StyleDisplay, "Thursday · week 50 · Q4"},
		{2026, 367, StyleQuarter, "leap Thursday 2026"},
		{2026, 367, StyleDisplay, "Thursday · leap week"},
		{2026, 94, StyleSeason, "the 1st Thursday of Spring 2026"},
		{-1, 0, StyleDay, "-0001 day 000"},
	} {
		if got, err := Words(c.y, c.d, c.style); err != nil || got != c.want {
			t.Errorf("Words(%d, %d, %d) = %q, %v; want %q", c.y, c.d, c.style, got, err, c.want)
		}
	}
	if _, err := Words(2025, 364, StyleDay); !errors.Is(err, ErrRange) {
		t.Errorf("Words on a day that does not exist: %v", err)
	}
	if _, err := Words(2026, 0, Style(99)); !errors.Is(err, ErrStyle) {
		t.Errorf("Words with an unknown style: %v", err)
	}
	if _, err := Words(2026, 0, Style(99)); errors.Is(err, ErrSyntax) {
		t.Error("an unknown style must not be reported as a malformed input string")
	}
}

func TestParseWordsErrorKinds(t *testing.T) {
	for s, want := range map[string]error{
		"the 11st Thursday of Q4 2026":   ErrSyntax, // wrong suffix
		"the 14th Thursday of Q4 2026":   ErrRange,  // a quarter has 13 weeks
		"leap Thursday 2025":             ErrRange,  // 2025 is short
		"the 53rd Monday of 2025":        ErrRange,
		"2026 day 371":                   ErrRange,
		"the 11th Thursday of Q4 02026":  ErrSyntax,
		"-0000 day 000":                  ErrSyntax,
		"1000000000 day 000":             ErrRange,
		"Thursday of week 0, 2026":       ErrSyntax,
		"the 11th Thursday of Q4 2026\n": ErrSyntax,
	} {
		_, _, err := ParseWords(s)
		if !errors.Is(err, want) {
			t.Errorf("ParseWords(%q): %v; want %v", s, err, want)
		}
	}
	if y, d, err := ParseWords("-0001 day 363"); err != nil || y != -1 || d != 363 {
		t.Errorf("negative week-year: %d %d %v", y, d, err)
	}
}

func TestRecurrenceRanges(t *testing.T) {
	// "every third Monday of the quarter" is the same four day numbers every year (SPEC 3a).
	for q, want := range []int{14, 105, 196, 287} {
		if d, err := NthWeekdayOfQuarter(2031, q+1, 3, 1); err != nil || d != want {
			t.Errorf("third Monday of Q%d = %d, %v; want %d", q+1, d, err, want)
		}
	}
	if d, _ := NthWeekdayOfQuarter(2026, 1, -1, 5); d != 88 {
		t.Errorf("last Friday of Q1 = %d; want 88 (its 13th)", d)
	}
	for _, a := range [][4]int{{2026, 0, 1, 1}, {2026, 5, 1, 1}, {2026, 1, 0, 1}, {2026, 1, 14, 1}, {2026, 1, -14, 1},
		{2026, 1, 1, 0}, {2026, 1, 1, 8}, {MaxWeekYear + 1, 1, 1, 1}} {
		if _, err := NthWeekdayOfQuarter(a[0], a[1], a[2], a[3]); !errors.Is(err, ErrRange) {
			t.Errorf("NthWeekdayOfQuarter%v: %v", a, err)
		}
	}
	if d, err := NthWeekdayOfYear(2026, 53, 4); err != nil || d != 367 {
		t.Errorf("53rd Thursday of long 2026 = %d, %v", d, err)
	}
	if d, err := NthWeekdayOfYear(2026, -53, 1); err != nil || d != 0 {
		t.Errorf("-53rd Monday of 2026 = %d, %v", d, err)
	}
	for _, a := range [][3]int{{2025, 53, 1}, {2025, -53, 1}, {2025, 0, 1}, {2025, 1, 8}} {
		if _, err := NthWeekdayOfYear(a[0], a[1], a[2]); !errors.Is(err, ErrRange) {
			t.Errorf("NthWeekdayOfYear%v: %v", a, err)
		}
	}
	if _, err := NextQuarterly(Max(), 1, 1); !errors.Is(err, ErrRange) {
		t.Errorf("NextQuarterly past Max: %v", err)
	}
	if _, err := NextQuarterly(Instant{}, 0, 1); !errors.Is(err, ErrRange) {
		t.Errorf("NextQuarterly with n = 0: %v", err)
	}
	// Strictly after: from the start of a matching day, the next one is a quarter later.
	start, _ := Date(2026, 14, 0)
	if got, _ := NextQuarterly(start, 3, 1); got.Stamp(0) != "2026@105" {
		t.Errorf("NextQuarterly from the start of an occurrence = %s; want 2026@105", got.Stamp(0))
	}
}

// Anything ParseWords accepts must be exactly what Words writes for that day in some
// style (with "Autumn" read as "Fall").
func FuzzParseWords(f *testing.F) {
	for _, s := range []string{"2026 day 346", "the 11th Thursday of Q4 2026", "the 11th Thursday of Autumn 2026",
		"the 50th Thursday of 2026", "Thursday of week 50, 2026", "leap Thursday 2026", "-0001 day 000",
		"the 11st Thursday of Q4 2026", "2026 day 371", "moon 13, day 11, 2026", "moon 14, day 1, 2026"} {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		y, d, err := ParseWords(s)
		if err != nil {
			return
		}
		canon := strings.Replace(s, " of Autumn ", " of Fall ", 1)
		for _, st := range []Style{StyleDay, StyleQuarter, StyleSeason, StyleYear, StyleWeek, StyleMoon} {
			if w, _ := Words(y, d, st); w == canon {
				return
			}
		}
		t.Errorf("ParseWords(%q) = %d, %d, but no style writes it back", s, y, d)
	})
}
