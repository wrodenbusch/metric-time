package emt

import (
	"regexp"
	"strconv"
	"strings"
)

// ---------- 1-based display labels (SPEC section 3a) ----------

// WeekdayNames are the English weekday names, Monday first: WeekdayNames[i.Weekday()].
var WeekdayNames = [7]string{"Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"}

// SeasonNames are the casual English names of the quarters, Q1 first. They name
// quarters, not astronomical seasons, and follow the northern hemisphere. Q4 may also be
// read as "Autumn"; it is always written "Fall".
var SeasonNames = [4]string{"Winter", "Spring", "Summer", "Fall"}

// Labels holds the 1-based display labels of a day (SPEC section 3a). Days count from 0
// because a day number is a measurement; weeks, weekdays and quarters are labels and
// count from 1 here. The 0-based Week, Weekday and Quarter of [Fields] remain the
// values to do arithmetic with.
type Labels struct {
	ISOWeek       int    // 1-53, equal to the ISO 8601 week number
	ISOWeekday    int    // 1 = Monday ... 7 = Sunday
	QuarterNumber int    // 1-4; 0 in the leap week, which belongs to no quarter
	WeekOfQuarter int    // 1-13; 0 in the leap week
	WeekdayName   string // "Monday" ... "Sunday"
	LeapWeek      bool   // days 364-370
	Moon          int    // 1-13, the optional four-week moon; 0 in the leap week
	DayOfMoon     int    // 1-28; 0 in the leap week. Every moon begins on a Monday.
}

func labelsOf(day int) Labels {
	l := Labels{
		ISOWeek: day/7 + 1, ISOWeekday: day%7 + 1,
		WeekdayName: WeekdayNames[day%7], LeapWeek: day >= 364,
	}
	if !l.LeapWeek {
		l.QuarterNumber = day/91 + 1
		l.WeekOfQuarter = day%91/7 + 1
		l.Moon = day/28 + 1
		l.DayOfMoon = day%28 + 1
	}
	return l
}

func dayInYear(weekYear, day int) bool {
	return weekYearInRange(int64(weekYear)) && day >= 0 && int64(day) < yearLength(int64(weekYear))
}

// DayLabels returns the display labels of a day of a week-year. It returns ErrRange if
// the day does not exist in that week-year.
func DayLabels(weekYear, day int) (Labels, error) {
	if !dayInYear(weekYear, day) {
		return Labels{}, ErrRange
	}
	return labelsOf(day), nil
}

// Labels returns the instant's 1-based display labels.
func (i Instant) Labels() Labels { return labelsOf(i.Day()) }

// ISOWeek returns the ISO 8601 week number, 1-53 (Week()+1).
func (i Instant) ISOWeek() int { return i.Week() + 1 }

// ISOWeekday returns the day of the week with 1 = Monday ... 7 = Sunday.
func (i Instant) ISOWeekday() int { return i.Weekday() + 1 }

// QuarterNumber returns the quarter, 1-4, and false in the leap week.
func (i Instant) QuarterNumber() (int, bool) {
	l := i.Labels()
	return l.QuarterNumber, !l.LeapWeek
}

// Ordinal returns n with its English ordinal suffix: 1st, 2nd, 3rd, 4th, 11th, 21st.
func Ordinal(n int) string {
	suf := "th"
	if m := floorMod(int64(n), 100); m < 10 || m > 20 {
		switch floorMod(int64(n), 10) {
		case 1:
			suf = "st"
		case 2:
			suf = "nd"
		case 3:
			suf = "rd"
		}
	}
	return strconv.Itoa(n) + suf
}

// ---------- dates in words ----------

// Style selects a written-out form of a date (SPEC section 3a). The examples are for
// 2026@346.
type Style int

const (
	// StyleQuarter: "the 11th Thursday of Q4 2026"; "leap Thursday 2026" in the leap week.
	StyleQuarter Style = iota
	// StyleDay: "2026 day 346".
	StyleDay
	// StyleSeason: "the 11th Thursday of Fall 2026" (casual use only); "leap Thursday 2026"
	// in the leap week.
	StyleSeason
	// StyleYear: "the 50th Thursday of 2026" (N is the ISO week).
	StyleYear
	// StyleWeek: "Thursday of week 50, 2026".
	StyleWeek
	// StyleDisplay: the display line, "Thursday · week 50 · Q4" or "Thursday · leap week".
	StyleDisplay
	// StyleMoon: "moon 13, day 11, 2026" (optional four-week moons); "leap Thursday 2026"
	// in the leap week.
	StyleMoon
)

func formatYear(y int) string {
	return string(appendYear(nil, int64(y)))
}

func appendYear(b []byte, y int64) []byte {
	if y < 0 {
		b = append(b, '-')
		y = -y
	}
	s := strconv.FormatInt(y, 10)
	for k := len(s); k < 4; k++ {
		b = append(b, '0')
	}
	return append(b, s...)
}

// Words writes a day of a week-year in English with the reference's exact wording. It
// returns ErrRange if the day does not exist in that week-year and ErrStyle for an
// unknown style.
func Words(weekYear, day int, style Style) (string, error) {
	if !dayInYear(weekYear, day) {
		return "", ErrRange
	}
	l, y := labelsOf(day), formatYear(weekYear)
	wd := l.WeekdayName
	switch style {
	case StyleDay:
		return y + " day " + pad3(day), nil
	case StyleDisplay:
		if l.LeapWeek {
			return wd + " · leap week", nil
		}
		return wd + " · week " + strconv.Itoa(l.ISOWeek) + " · Q" + strconv.Itoa(l.QuarterNumber), nil
	case StyleMoon:
		if l.LeapWeek {
			return "leap " + wd + " " + y, nil
		}
		return "moon " + strconv.Itoa(l.Moon) + ", day " + strconv.Itoa(l.DayOfMoon) + ", " + y, nil
	case StyleQuarter, StyleSeason:
		if l.LeapWeek {
			return "leap " + wd + " " + y, nil
		}
		q := "Q" + strconv.Itoa(l.QuarterNumber)
		if style == StyleSeason {
			q = SeasonNames[l.QuarterNumber-1]
		}
		return "the " + Ordinal(l.WeekOfQuarter) + " " + wd + " of " + q + " " + y, nil
	case StyleYear:
		return "the " + Ordinal(l.ISOWeek) + " " + wd + " of " + y, nil
	case StyleWeek:
		return wd + " of week " + strconv.Itoa(l.ISOWeek) + ", " + y, nil
	}
	return "", ErrStyle
}

func pad3(n int) string {
	s := strconv.Itoa(n)
	return strings.Repeat("0", 3-len(s)) + s
}

// Words writes the instant's date in English (see the package function Words). It
// panics on an unknown style.
func (i Instant) Words(style Style) string {
	f := i.Fields()
	s, err := Words(f.WeekYear, f.Day, style)
	if err != nil {
		panic("emt: unknown Style " + strconv.Itoa(int(style)))
	}
	return s
}

const (
	wYear = `(-?[0-9]{4,})`
	wWD   = `(Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)`
	wOrd  = `([1-9][0-9]?)(st|nd|rd|th)`
)

var (
	reWordsDay     = regexp.MustCompile(`\A` + wYear + ` day ([0-9]{3})\z`)
	reWordsQuarter = regexp.MustCompile(`\Athe ` + wOrd + ` ` + wWD + ` of Q([1-4]) ` + wYear + `\z`)
	reWordsSeason  = regexp.MustCompile(`\Athe ` + wOrd + ` ` + wWD + ` of (Winter|Spring|Summer|Fall|Autumn) ` + wYear + `\z`)
	reWordsYear    = regexp.MustCompile(`\Athe ` + wOrd + ` ` + wWD + ` of ` + wYear + `\z`)
	reWordsWeek    = regexp.MustCompile(`\A` + wWD + ` of week ([1-9][0-9]?), ` + wYear + `\z`)
	reWordsLeap    = regexp.MustCompile(`\Aleap ` + wWD + ` ` + wYear + `\z`)
	reWordsMoon    = regexp.MustCompile(`\Amoon ([1-9][0-9]?), day ([1-9][0-9]?), ` + wYear + `\z`)
)

func weekdayIndex(name string) int {
	for k, n := range WeekdayNames {
		if n == name {
			return k
		}
	}
	return -1 // unreachable: the patterns only admit the seven names
}

// wordsYear reads a canonical week-year: at least four digits, no leading zero beyond
// four, no "-0000".
func wordsYear(s string) (int, error) {
	digits := strings.TrimPrefix(s, "-")
	if (len(digits) > 4 && digits[0] == '0') || (len(digits) < len(s) && allZero(digits)) {
		return 0, ErrSyntax
	}
	if len(digits) > 9 {
		return 0, ErrRange
	}
	y := int(smallInt(digits))
	if len(digits) < len(s) {
		y = -y
	}
	return y, nil
}

// ParseWords strictly reads a date written by Words in any style except StyleDisplay
// ("2026 day 346", "the 11th Thursday of Q4 2026", "the 11th Thursday of Fall 2026" or
// "of Autumn 2026", "the 50th Thursday of 2026", "Thursday of week 50, 2026",
// "leap Thursday 2026", "moon 13, day 11, 2026") and returns the week-year and the 0-based day. Casing and
// spacing must be exact and the ordinal suffix must be the right one for the number.
//
// The error wraps ErrSyntax for text that is not one of these forms and ErrRange for a
// well-formed date that does not exist (a 14th week of a quarter, a leap day in a short
// year, a week-year outside [MinWeekYear, MaxWeekYear]).
func ParseWords(s string) (weekYear, day int, err error) {
	weekYear, day, err = parseWords(s)
	if err != nil {
		return 0, 0, &ParseError{Input: s, Err: err}
	}
	return weekYear, day, nil
}

func parseWords(s string) (y, d int, err error) {
	var g []string
	switch {
	case reWordsDay.MatchString(s):
		g = reWordsDay.FindStringSubmatch(s)
		y, err = wordsYear(g[1])
		d = int(smallInt(g[2]))
	case reWordsLeap.MatchString(s):
		g = reWordsLeap.FindStringSubmatch(s)
		y, err = wordsYear(g[2])
		d = 364 + weekdayIndex(g[1])
	case reWordsMoon.MatchString(s):
		g = reWordsMoon.FindStringSubmatch(s)
		mo, dm := int(smallInt(g[1])), int(smallInt(g[2]))
		y, err = wordsYear(g[3])
		if err == nil && (mo > 13 || dm > 28) {
			err = ErrRange // 13 moons of 28 days
		}
		d = (mo-1)*28 + dm - 1
	case reWordsWeek.MatchString(s):
		g = reWordsWeek.FindStringSubmatch(s)
		y, err = wordsYear(g[3])
		d = (int(smallInt(g[2]))-1)*7 + weekdayIndex(g[1])
	default:
		var q int
		var quarterly bool
		if g = reWordsQuarter.FindStringSubmatch(s); g != nil {
			q, quarterly = int(g[4][0]-'1'), true
		} else if g = reWordsSeason.FindStringSubmatch(s); g != nil {
			quarterly = true
			switch g[4] {
			case "Winter":
				q = 0
			case "Spring":
				q = 1
			case "Summer":
				q = 2
			default: // Fall or Autumn
				q = 3
			}
		} else if g = reWordsYear.FindStringSubmatch(s); g == nil {
			return 0, 0, ErrSyntax
		}
		n := int(smallInt(g[1]))
		if Ordinal(n) != g[1]+g[2] {
			return 0, 0, ErrSyntax // wrong ordinal suffix
		}
		w := weekdayIndex(g[3])
		if !quarterly {
			y, err = wordsYear(g[4])
			d = (n-1)*7 + w
			break
		}
		y, err = wordsYear(g[5])
		if err == nil && n > 13 {
			err = ErrRange // a quarter has 13 weeks
		}
		d = q*91 + (n-1)*7 + w
	}
	if err != nil {
		return 0, 0, err
	}
	if !dayInYear(y, d) {
		return 0, 0, ErrRange
	}
	return y, d, nil
}

// ---------- recurrences ----------

// NthWeekdayOfQuarter returns the 0-based day number of the nth given weekday of a
// quarter: n is 1-13, or -1 to -13 counting from the end (-1 is the last, which is the
// 13th); quarterNumber is 1-4 and isoWeekday 1 = Monday ... 7 = Sunday. Every quarter
// is exactly 13 weeks, so the answer does not depend on the week-year: "every third
// Monday of the quarter" is days 014, 105, 196 and 287. It returns ErrRange for any
// argument out of range.
func NthWeekdayOfQuarter(weekYear, quarterNumber, n, isoWeekday int) (day int, err error) {
	if !weekYearInRange(int64(weekYear)) || quarterNumber < 1 || quarterNumber > 4 ||
		isoWeekday < 1 || isoWeekday > 7 || n == 0 || n < -13 || n > 13 {
		return 0, ErrRange
	}
	week := n - 1
	if n < 0 {
		week = 13 + n
	}
	return (quarterNumber-1)*91 + week*7 + isoWeekday - 1, nil
}

// NthWeekdayOfYear returns the 0-based day number of the nth given weekday of a
// week-year: n is 1-52 (1-53 in a long year), or negative counting from the end, and is
// the ISO week number when positive. It returns ErrRange for any argument out of range.
func NthWeekdayOfYear(weekYear, n, isoWeekday int) (day int, err error) {
	if !weekYearInRange(int64(weekYear)) {
		return 0, ErrRange
	}
	weeks := int(yearLength(int64(weekYear)) / 7)
	if isoWeekday < 1 || isoWeekday > 7 || n == 0 || n < -weeks || n > weeks {
		return 0, ErrRange
	}
	week := n - 1
	if n < 0 {
		week = weeks + n
	}
	return week*7 + isoWeekday - 1, nil
}

// NextQuarterly returns the start (00:00 UTC) of the next nth-weekday-of-the-quarter
// strictly after an instant, for a recurrence such as "every third Monday of the
// quarter" (n = 3, isoWeekday = 1). n is 1-13 or -1 to -13. It returns ErrRange for
// arguments out of range or a result beyond Max.
func NextQuarterly(after Instant, n, isoWeekday int) (Instant, error) {
	y := after.WeekYear()
	for _, yy := range [2]int{y, y + 1} {
		for q := 1; q <= 4; q++ {
			d, err := NthWeekdayOfQuarter(yy, q, n, isoWeekday)
			if err != nil {
				return Instant{}, ErrRange
			}
			t := Instant{yearStart(int64(yy)) + int64(d), 0}
			if t.After(after) {
				return t, nil
			}
		}
	}
	return Instant{}, ErrRange // unreachable for valid arguments: a year has four quarters
}
