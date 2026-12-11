package emt_test

import (
	"encoding/json"
	"fmt"
	"time"

	"earthmetrictime.org/go/emt"
)

func Example() {
	t := time.Date(2026, 12, 10, 12, 48, 57, 600_000_000, time.UTC)
	i := emt.FromTime(t)
	fmt.Println(i)                         // the stamp, 5 fraction digits
	fmt.Println(i.Stamp(3))                // everyday precision
	fmt.Println(i.DateString())            // the whole day
	fmt.Println(i.TimeOfDay(3))            // the time alone
	fmt.Println(i.WeekYear(), i.Day())     // week-year and day number
	fmt.Println(i.Words(emt.StyleDisplay)) // weekday, ISO week and quarter, counted from 1
	fmt.Println(i.Words(emt.StyleQuarter)) // the date in words
	// Output:
	// 2026@346.53400
	// 2026@346.534
	// 2026@346
	// 534emt
	// 2026 346
	// Thursday · week 50 · Q4
	// the 11th Thursday of Q4 2026
}

// Weeks, weekdays and quarters have 0-based fields for arithmetic and 1-based labels for
// display (SPEC section 3a).
func ExampleInstant_Labels() {
	i, _ := emt.Parse("2026@346")
	l := i.Labels()
	fmt.Println("week", l.ISOWeek, "weekday", l.ISOWeekday, l.WeekdayName, "Q", l.QuarterNumber, "week of quarter", l.WeekOfQuarter)
	fmt.Println("0-based:", i.Week(), i.Weekday(), i.Quarter())

	leap, _ := emt.Parse("2026@367")
	fmt.Println(leap.Words(emt.StyleDisplay), leap.Labels().QuarterNumber)
	// Output:
	// week 50 weekday 4 Thursday Q 4 week of quarter 11
	// 0-based: 49 3 3
	// Thursday · leap week 0
}

func ExampleWords() {
	for _, style := range []emt.Style{emt.StyleDay, emt.StyleQuarter, emt.StyleSeason, emt.StyleYear, emt.StyleWeek} {
		s, _ := emt.Words(2026, 346, style)
		fmt.Println(s)
	}
	leap, _ := emt.Words(2026, 367, emt.StyleQuarter)
	fmt.Println(leap)
	// Output:
	// 2026 day 346
	// the 11th Thursday of Q4 2026
	// the 11th Thursday of Fall 2026
	// the 50th Thursday of 2026
	// Thursday of week 50, 2026
	// leap Thursday 2026
}

func ExampleParseWords() {
	weekYear, day, err := emt.ParseWords("the 1st Thursday of Spring 2026")
	fmt.Println(weekYear, day, err)

	_, _, err = emt.ParseWords("the 11st Thursday of Q4 2026") // wrong suffix
	fmt.Println(err)
	// Output:
	// 2026 94 <nil>
	// emt: parsing "the 11st Thursday of Q4 2026": not an Earth Metric Time string
}

// "Every third Monday of the quarter" falls on days 014, 105, 196 and 287 every year.
func ExampleNextQuarterly() {
	now, _ := emt.Parse("2026@346.534")
	next, _ := emt.NextQuarterly(now, 3, 1)
	fmt.Println(next.Stamp(0), next.Words(emt.StyleQuarter))
	// Output: 2027@014 the 3rd Monday of Q1 2027
}

func ExampleParse() {
	i, err := emt.Parse("2026@346.534")
	fmt.Println(i.Time().Format(time.RFC3339Nano), err)

	_, err = emt.Parse("2025@364") // 2025 is a short year: days 0-363
	fmt.Println(err)
	// Output:
	// 2026-12-10T12:48:57.6Z <nil>
	// emt: parsing "2025@364": value out of range
}

// The year of an EMT date is the ISO week-numbering year, not the Gregorian year.
func ExampleInstant_WeekYear() {
	newYear := time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC)
	i := emt.FromTime(newYear)
	fmt.Println(i.Stamp(0), i.WeekYear(), newYear.Year())
	// Output: 2026@368 2026 2027
}

func ExampleInstant_Add() {
	i, _ := emt.Parse("2026@346.534")
	fmt.Println(i.Add(250 * emt.Milliday).Stamp(3)) // a quarter of a day later
	fmt.Println(i.AddDays(30).Stamp(3))
	fmt.Println(i.AddDays(30).Sub(i) == 30*emt.Day)
	// Output:
	// 2026@346.784
	// 2027@005.534
	// true
}

func ExampleInstant_PlusYears() {
	i, _ := emt.Parse("2026@368") // a leap-week day; 2027 is a short year
	clamped, _ := i.PlusYears(1, emt.Clamp)
	_, err := i.PlusYears(1, emt.Strict)
	fmt.Println(clamped.Stamp(0), err)
	// Output: 2027@363 emt: no such day in target week-year
}

func ExampleFormatDuration() {
	d := 90 * time.Minute
	days, _ := emt.FormatDuration(d, emt.Days, 4)
	md, _ := emt.FormatDuration(d, emt.Millidays, 1)
	ud, _ := emt.FormatDuration(d, emt.Microdays, 0)
	fmt.Println(days, md, ud)
	// Output: 0.0625d 62.5md 62500ud
}

func ExampleParseDuration() {
	d, err := emt.ParseDuration("62.5md")
	fmt.Println(d, err)
	// Output: 1h30m0s <nil>
}

func ExampleInstant_MJD() {
	i, _ := emt.Parse("2026@346.534")
	fmt.Println(i.MJD(3), i.URL(3), i.Restricted(3), i.Short(3), i.Clock(3))
	// Output: mjd61384.534 2026%40346.534 2026emt346.534 @346.534 .534
}

func ExampleInstant_MarshalText() {
	i, _ := emt.Parse("2026@346.534")
	b, _ := json.Marshal(map[string]any{"at": i})
	fmt.Println(string(b))
	// Output: {"at":"2026@346.534000000000000000"}
}

func ExampleParseTimeOfDay() {
	ns, _ := emt.ParseTimeOfDay("534emt")
	fmt.Println(time.Duration(ns))
	// Output: 12h48m57.6s
}

func ExampleDurationWords() {
	short, _ := emt.DurationWords(30*time.Minute, emt.AutoUnit, emt.DurationShort, 0)
	formal, _ := emt.DurationWords(30*time.Minute, emt.Centidays, emt.DurationFormal, 2)
	cd, _ := emt.FormatDuration(2*emt.Centiday, emt.Centidays, 0)
	d, _ := emt.ParseDuration("2cd")
	back, _ := emt.ParseDurationWords("1 deciday")
	fmt.Println(short, "|", formal, "|", cd, d, "|", back)
	// Output: 2 centi | 2.08 centidays | 2cd 28m48s | 2h24m0s
}

func ExampleInstant_Labels_moon() {
	i, _ := emt.Parse("2026@346")
	l := i.Labels()
	fmt.Println(l.Moon, l.DayOfMoon, i.Words(emt.StyleMoon))
	// Output: 13 11 moon 13, day 11, 2026
}
