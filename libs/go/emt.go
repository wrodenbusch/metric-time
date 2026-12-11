// Package emt implements Earth Metric Time (https://earthmetrictime.org): one decimal
// clock and one calendar for the whole Earth.
//
//	2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
//	534emt          the time of day alone
//
// An [Instant] is an exact function of POSIX time. It is stored as a Unix day number and
// the nanoseconds elapsed in that day, so it covers week-years -999,999,999 to
// 999,999,999 at nanosecond resolution, far beyond the range of int64 nanoseconds
// (years 1677 to 2262). Everything is integer arithmetic; there is no floating point
// anywhere in the package.
//
// The year of an EMT date is the ISO 8601 week-numbering year, not the Gregorian year:
// 1 January 2027 is 2026@368. That is why the accessor is [Instant.WeekYear] and there
// is no method called Year. Days, weeks, weekdays and quarters count from 0 in [Fields],
// for arithmetic; the 1-based display labels (ISO week 1-53, weekday 1 = Monday, Q1-Q4,
// week of quarter 1-13) are in [Labels], and [Words] writes dates out in English.
package emt

import (
	"errors"
	"math/big"
	"strconv"
	"strings"
	"time"
)

// Limits and constants.
const (
	// SpecVersion is the version of the specification and vectors this package implements.
	SpecVersion = "1.0-draft7"
	// NanosPerDay is the length of every EMT day: exactly 86 400 SI seconds.
	NanosPerDay int64 = 86_400_000_000_000
	// MJDUnixEpoch is the Modified Julian Date of 1970-01-01.
	MJDUnixEpoch int64 = 40_587
	// MaxPrecision is the largest number of fraction digits that can be formatted or parsed.
	MaxPrecision = 18
	// MinWeekYear and MaxWeekYear bound the week-years an Instant can represent.
	MinWeekYear = -999_999_999
	MaxWeekYear = 999_999_999
)

// The five EMT units of duration (SPEC section 3b) as time.Duration values, for
// arithmetic such as i.Add(2 * emt.Centiday). Read a clock digit by digit: .534 is
// 5 deci, 3 centi, 4 milli.
const (
	Day      = 86_400 * time.Second      // d: 24 h
	Deciday  = 8_640 * time.Second       // dd: 2 h 24 min
	Centiday = 864 * time.Second         // cd: 14 min 24 s
	Milliday = 86_400 * time.Millisecond // md: 86.4 s
	Microday = 86_400 * time.Microsecond // ud: 86.4 ms
)

// Errors returned by this package. Test with [errors.Is].
var (
	// ErrSyntax: the string is not a strictly valid Earth Metric Time string.
	ErrSyntax = errors.New("emt: not an Earth Metric Time string")
	// ErrRange: the value is well formed but outside the supported range, or names a
	// day that does not exist in that week-year (for example 2025@364).
	ErrRange = errors.New("emt: value out of range")
	// ErrPrecision: the requested number of fraction digits is not allowed for the form.
	ErrPrecision = errors.New("emt: precision out of range")
	// ErrNoSuchDay: PlusYears in Strict mode landed a leap-week day in a short year.
	ErrNoSuchDay = errors.New("emt: no such day in target week-year")
	// ErrStyle: an unknown Style, Form or Unit was passed (a programming error, not bad input).
	ErrStyle = errors.New("emt: unknown style, form or unit")
)

// ParseError is the error returned by the parsing functions. It records the input that
// failed and wraps ErrSyntax or ErrRange, so errors.Is(err, ErrSyntax) works as before.
type ParseError struct {
	Input string // the text that was being parsed
	Err   error  // ErrSyntax or ErrRange
}

func (e *ParseError) Error() string {
	return "emt: parsing " + strconv.Quote(e.Input) + ": " + strings.TrimPrefix(e.Err.Error(), "emt: ")
}

// Unwrap returns the underlying ErrSyntax or ErrRange.
func (e *ParseError) Unwrap() error { return e.Err }

func parseErr(s string, err error) error {
	if err == nil {
		return nil
	}
	return &ParseError{Input: s, Err: err}
}

// ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------

// floorDiv is division rounding toward minus infinity. Go's / truncates toward zero.
func floorDiv(a, b int64) int64 {
	q := a / b
	if a%b != 0 && (a < 0) != (b < 0) {
		q--
	}
	return q
}

// floorMod is the remainder matching floorDiv; for b > 0 it is always in [0, b).
func floorMod(a, b int64) int64 {
	r := a % b
	if r != 0 && (r < 0) != (b < 0) {
		r += b
	}
	return r
}

// daysFromCivil returns days since 1970-01-01 of a proleptic Gregorian date.
func daysFromCivil(y, m, d int64) int64 {
	if m <= 2 {
		y--
	}
	era := floorDiv(y, 400)
	yoe := y - era*400
	mm := m - 3
	if m <= 2 {
		mm = m + 9
	}
	doy := (153*mm+2)/5 + d - 1
	doe := yoe*365 + yoe/4 - yoe/100 + doy
	return era*146097 + doe - 719468
}

// civilYear returns the proleptic Gregorian year containing a Unix day.
func civilYear(unixDay int64) int64 {
	z := unixDay + 719468
	era := floorDiv(z, 146097)
	doe := z - era*146097
	yoe := (doe - doe/1460 + doe/36524 - doe/146096) / 365
	doy := doe - (365*yoe + yoe/4 - yoe/100)
	mp := (5*doy + 2) / 153
	y := yoe + era*400
	if mp >= 10 { // January or February
		y++
	}
	return y
}

func weekdayOfUnixDay(unixDay int64) int64 { return floorMod(unixDay+3, 7) }

func yearStart(weekYear int64) int64 {
	jan4 := daysFromCivil(weekYear, 1, 4)
	return jan4 - weekdayOfUnixDay(jan4)
}

func yearLength(weekYear int64) int64 { return yearStart(weekYear+1) - yearStart(weekYear) }

var (
	minUnixDay = yearStart(MinWeekYear)       // first representable day
	maxUnixDay = yearStart(MaxWeekYear+1) - 1 // last representable day
)

func weekYearInRange(y int64) bool { return y >= MinWeekYear && y <= MaxWeekYear }

// YearStart returns the Unix day (days since 1970-01-01) of day 0 of a week-year: the
// Monday of the week containing 4 January of that Gregorian year.
func YearStart(weekYear int) (unixDay int64, err error) {
	if !weekYearInRange(int64(weekYear)) {
		return 0, ErrRange
	}
	return yearStart(int64(weekYear)), nil
}

// YearLength returns the number of days in a week-year: 364, or 371 in a long year.
// It returns 0 if weekYear is outside [MinWeekYear, MaxWeekYear].
func YearLength(weekYear int) int {
	if !weekYearInRange(int64(weekYear)) {
		return 0
	}
	return int(yearLength(int64(weekYear)))
}

// IsLongYear reports whether a week-year has a leap week (371 days). 71 years in every
// 400 are long.
func IsLongYear(weekYear int) bool { return YearLength(weekYear) == 371 }

// Overflow selects what PlusYears does when a leap-week day (364-370) lands in a short year.
type Overflow int

const (
	// Clamp moves the result to day 363, the last day of the short year. The default.
	Clamp Overflow = iota
	// Strict returns ErrNoSuchDay instead.
	Strict
)

// PlusYears returns the same day number n week-years on. See [Overflow] for what happens
// to a leap-week day that lands in a short year; clamped reports whether that happened.
func PlusYears(weekYear, day, n int, mode Overflow) (resultWeekYear, resultDay int, clamped bool, err error) {
	if !weekYearInRange(int64(weekYear)) || day < 0 || int64(day) >= yearLength(int64(weekYear)) {
		return 0, 0, false, ErrRange
	}
	y := int64(weekYear) + int64(n)
	if !weekYearInRange(y) {
		return 0, 0, false, ErrRange
	}
	if int64(day) >= yearLength(y) {
		if mode != Clamp {
			return 0, 0, false, ErrNoSuchDay
		}
		return int(y), 363, true, nil
	}
	return int(y), day, false, nil
}

// ---------- the instant ----------

// Instant is a point on the POSIX time scale with nanosecond resolution. The zero value
// is the Unix epoch, 1970@003.00000. Instants are comparable with == and usable as map
// keys; use Before, After and Compare for ordering.
type Instant struct {
	day int64 // Unix day: floor(unix_ns / NanosPerDay)
	ns  int64 // nanoseconds of the day, 0 <= ns < NanosPerDay
}

// Min returns the earliest representable instant, the first nanosecond of week-year
// MinWeekYear.
func Min() Instant { return Instant{minUnixDay, 0} }

// Max returns the latest representable instant, the last nanosecond of week-year
// MaxWeekYear.
func Max() Instant { return Instant{maxUnixDay, NanosPerDay - 1} }

// IsZero reports whether i is the zero Instant. The zero value is a valid instant, the
// Unix epoch (1970@003.00000), so IsZero is true for the epoch itself; it exists so that
// encoding/json's omitzero option can recognise the zero value.
func (i Instant) IsZero() bool { return i == Instant{} }

// clamp saturates a (day, ns) pair with a valid ns into the representable range.
func clamp(day, ns int64) Instant {
	if day < minUnixDay {
		return Min()
	}
	if day > maxUnixDay {
		return Max()
	}
	return Instant{day, ns}
}

// FromUnixNano converts nanoseconds since the Unix epoch. Every int64 is in range.
func FromUnixNano(ns int64) Instant {
	return Instant{floorDiv(ns, NanosPerDay), floorMod(ns, NanosPerDay)}
}

// FromUnixDay builds an instant from a Unix day number (days since 1970-01-01, may be
// negative) and the nanoseconds elapsed in that day.
func FromUnixDay(unixDay, nsOfDay int64) (Instant, error) {
	if nsOfDay < 0 || nsOfDay >= NanosPerDay || unixDay < minUnixDay || unixDay > maxUnixDay {
		return Instant{}, ErrRange
	}
	return Instant{unixDay, nsOfDay}, nil
}

// FromBigUnixNano converts nanoseconds since the Unix epoch held in a big.Int, for
// instants outside the int64 range.
func FromBigUnixNano(ns *big.Int) (Instant, error) {
	var q, r big.Int
	q.DivMod(ns, big.NewInt(NanosPerDay), &r) // Euclidean; equals floor for a positive divisor
	if !q.IsInt64() {
		return Instant{}, ErrRange
	}
	return FromUnixDay(q.Int64(), r.Int64())
}

// Date builds an instant from its EMT fields. day counts from 0 and must exist in the
// week-year (0-363, or 0-370 in a long year).
func Date(weekYear, day int, nsOfDay int64) (Instant, error) {
	if !weekYearInRange(int64(weekYear)) || day < 0 || int64(day) >= yearLength(int64(weekYear)) ||
		nsOfDay < 0 || nsOfDay >= NanosPerDay {
		return Instant{}, ErrRange
	}
	return Instant{yearStart(int64(weekYear)) + int64(day), nsOfDay}, nil
}

// FromTime converts a time.Time. The location of t is irrelevant: EMT has no time zones.
// Times outside the representable range (beyond about a billion years) saturate to Min or Max.
func FromTime(t time.Time) Instant {
	sec := t.Unix()
	return clamp(floorDiv(sec, 86_400), floorMod(sec, 86_400)*1_000_000_000+int64(t.Nanosecond()))
}

// Now returns the current instant from the system clock.
func Now() Instant { return FromTime(time.Now()) }

// Time converts to a time.Time in UTC. The conversion is exact.
func (i Instant) Time() time.Time {
	return time.Unix(i.day*86_400+i.ns/1_000_000_000, i.ns%1_000_000_000).UTC()
}

// UnixNano returns nanoseconds since the Unix epoch. ok is false, and ns is saturated,
// if the instant does not fit in an int64 (before 1677 or after 2262).
func (i Instant) UnixNano() (ns int64, ok bool) {
	const (
		perDay  = 86_400_000_000_000 // untyped, so the bounds below are computed exactly
		maxDay  = 106_751            // floor(MaxInt64 / NanosPerDay)
		lastNs  = 1<<63 - 1 - maxDay*perDay
		firstNs = -1<<63 + (maxDay+1)*perDay
	)
	switch {
	case i.day > maxDay || (i.day == maxDay && i.ns > lastNs):
		return 1<<63 - 1, false
	case i.day < -maxDay-1 || (i.day == -maxDay-1 && i.ns < firstNs):
		return -1 << 63, false
	}
	// For day == -maxDay-1 the product alone underflows; add in an order that does not.
	if i.day < 0 {
		return (i.day+1)*NanosPerDay + (i.ns - NanosPerDay), true
	}
	return i.day*NanosPerDay + i.ns, true
}

// BigUnixNano returns nanoseconds since the Unix epoch as a big.Int. It never overflows.
func (i Instant) BigUnixNano() *big.Int {
	v := big.NewInt(i.day)
	v.Mul(v, big.NewInt(NanosPerDay))
	return v.Add(v, big.NewInt(i.ns))
}

// UnixDay returns the day number counted from 1970-01-01 (negative before it).
func (i Instant) UnixDay() int64 { return i.day }

// NsOfDay returns the nanoseconds elapsed since the day began at 00:00 UTC,
// 0 <= NsOfDay < NanosPerDay.
func (i Instant) NsOfDay() int64 { return i.ns }

// MJDDay returns the whole Modified Julian Date.
func (i Instant) MJDDay() int64 { return i.day + MJDUnixEpoch }

// Weekday returns the day of the week with 0 = Monday ... 6 = Sunday. Note that this is
// not the numbering of time.Weekday; use GoWeekday for that.
func (i Instant) Weekday() int { return int(weekdayOfUnixDay(i.day)) }

// GoWeekday returns the day of the week as a time.Weekday (Sunday = 0).
func (i Instant) GoWeekday() time.Weekday { return time.Weekday((i.Weekday() + 1) % 7) }

// WeekYear returns the ISO 8601 week-numbering year. It is NOT the Gregorian year: the
// two differ on a few days around most New Years.
func (i Instant) WeekYear() int {
	return int(civilYear(i.day - weekdayOfUnixDay(i.day) + 3)) // the year of this week's Thursday
}

// Day returns the day of the week-year, counting from 0 (0-363, or 0-370 in a long year).
func (i Instant) Day() int { return int(i.day - yearStart(int64(i.WeekYear()))) }

// Week returns the week of the week-year, counting from 0. The ISO week number is Week()+1.
func (i Instant) Week() int { return i.Day() / 7 }

// Quarter returns the 91-day quarter, 0-3. The value 4 means the leap week (days
// 364-370), which belongs to no quarter.
func (i Instant) Quarter() int { return i.Day() / 91 }

// LeapWeek reports whether the instant falls in the leap week (days 364-370).
func (i Instant) LeapWeek() bool { return i.Day() >= 364 }

// LongYear reports whether the instant's week-year has 371 days.
func (i Instant) LongYear() bool { return yearLength(int64(i.WeekYear())) == 371 }

// Fields holds every EMT field of an instant.
type Fields struct {
	WeekYear int   // ISO week-numbering year (not the Gregorian year)
	Day      int   // 0-based day of the week-year
	NsOfDay  int64 // nanoseconds since 00:00 UTC
	Weekday  int   // 0 = Monday ... 6 = Sunday
	Week     int   // 0-based
	Quarter  int   // 0-3, or 4 for the leap week
	LeapWeek bool
	LongYear bool
	MJDDay   int64
}

// Fields computes every field at once.
func (i Instant) Fields() Fields {
	wd := weekdayOfUnixDay(i.day)
	wy := civilYear(i.day - wd + 3)
	day := int(i.day - yearStart(wy))
	return Fields{
		WeekYear: int(wy), Day: day, NsOfDay: i.ns, Weekday: int(wd),
		Week: day / 7, Quarter: day / 91, LeapWeek: day >= 364,
		LongYear: yearLength(wy) == 371, MJDDay: i.day + MJDUnixEpoch,
	}
}

// ---------- arithmetic ----------

// Add returns i+d. The result saturates at Min or Max.
func (i Instant) Add(d time.Duration) Instant {
	q, r := floorDiv(int64(d), NanosPerDay), floorMod(int64(d), NanosPerDay)
	day, ns := i.day+q, i.ns+r // |q| <= 106752, so the day sum cannot overflow
	if ns >= NanosPerDay {
		ns -= NanosPerDay
		day++
	}
	return clamp(day, ns)
}

// AddDays returns the instant n days later (earlier if n is negative), at the same time
// of day. The result saturates at Min or Max.
func (i Instant) AddDays(n int64) Instant {
	const span = int64(1) << 50 // far more days than the representable range
	if n > span {
		return Max()
	}
	if n < -span {
		return Min()
	}
	return clamp(i.day+n, i.ns)
}

// AddWeeks returns the instant n weeks later, at the same weekday and time of day.
func (i Instant) AddWeeks(n int64) Instant {
	const span = int64(1) << 50
	if n > span {
		return Max()
	}
	if n < -span {
		return Min()
	}
	return i.AddDays(n * 7)
}

// PlusYears returns the instant with the same day number and time of day n week-years
// on. A leap-week day (364-370) that lands in a short year becomes day 363 in Clamp
// mode and returns ErrNoSuchDay in Strict mode.
func (i Instant) PlusYears(n int, mode Overflow) (Instant, error) {
	f := i.Fields()
	y, d, _, err := PlusYears(f.WeekYear, f.Day, n, mode)
	if err != nil {
		return Instant{}, err
	}
	return Instant{yearStart(int64(y)) + int64(d), i.ns}, nil
}

// Sub returns the duration i-u. Like time.Time.Sub, it saturates at the largest or
// smallest time.Duration (about 292 years) if the true difference does not fit; use
// DaysSince for larger spans.
func (i Instant) Sub(u Instant) time.Duration {
	const maxD, minD = time.Duration(1<<63 - 1), time.Duration(-1 << 63)
	dd, dn := i.day-u.day, i.ns-u.ns
	// Give both parts the same sign so that no intermediate value overflows needlessly.
	if dd > 0 && dn < 0 {
		dd, dn = dd-1, dn+NanosPerDay
	} else if dd < 0 && dn > 0 {
		dd, dn = dd+1, dn-NanosPerDay
	}
	const maxDay = 106_751 // floor(MaxInt64 / NanosPerDay)
	if dd > maxDay {
		return maxD
	}
	if dd < -maxDay {
		// -(maxDay+1) days exactly is still below MinInt64, so this is always saturation.
		return minD
	}
	p := dd * NanosPerDay
	s := p + dn
	if dn > 0 && s < p {
		return maxD
	}
	if dn < 0 && s > p {
		return minD
	}
	return time.Duration(s)
}

// DaysSince returns the whole number of day boundaries between u and i (i's Unix day
// minus u's). It never overflows.
func (i Instant) DaysSince(u Instant) int64 { return i.day - u.day }

// StartOfDay returns the instant at which i's day began (00:00 UTC, fraction .000).
func (i Instant) StartOfDay() Instant { return Instant{i.day, 0} }

// Compare returns -1, 0 or +1 as i is before, equal to or after u.
func (i Instant) Compare(u Instant) int {
	switch {
	case i.day < u.day || (i.day == u.day && i.ns < u.ns):
		return -1
	case i == u:
		return 0
	}
	return 1
}

// Before reports whether i is earlier than u.
func (i Instant) Before(u Instant) bool { return i.Compare(u) < 0 }

// After reports whether i is later than u.
func (i Instant) After(u Instant) bool { return i.Compare(u) > 0 }

// Equal reports whether i and u are the same instant. It is the same as i == u.
func (i Instant) Equal(u Instant) bool { return i == u }
