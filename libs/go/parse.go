package emt

import "strings"

func isDigit(c byte) bool { return c >= '0' && c <= '9' }

// digitRun returns the length of the run of ASCII digits at the start of s.
func digitRun(s string) int {
	n := 0
	for n < len(s) && isDigit(s[n]) {
		n++
	}
	return n
}

var pow10 = [...]uint64{1, 10, 100, 1_000, 10_000, 100_000, 1_000_000, 10_000_000}

// fracToNs converts 1-18 fraction digits of a day to nanoseconds, floored. exact reports
// whether nothing was lost. NanosPerDay is 864 x 10^11, which is used to stay within
// 64 bits: value = D x 864 x 10^11 / 10^len.
func fracToNs(digits string) (ns int64, exact bool) {
	var d uint64
	for k := 0; k < len(digits); k++ {
		d = d*10 + uint64(digits[k]-'0')
	}
	if len(digits) <= 11 {
		for k := len(digits); k < 11; k++ {
			d *= 10
		}
		return int64(d * 864), true
	}
	p := pow10[len(digits)-11]
	hi, lo := d/p, d%p
	t := lo * 864
	return int64(hi*864 + t/p), t%p == 0
}

// smallInt parses up to 15 ASCII digits.
func smallInt(digits string) int64 {
	var v int64
	for k := 0; k < len(digits); k++ {
		v = v*10 + int64(digits[k]-'0')
	}
	return v
}

func allZero(s string) bool {
	for k := 0; k < len(s); k++ {
		if s[k] != '0' {
			return false
		}
	}
	return true
}

// optionalFraction parses the rest of a string that must be empty or "." followed by
// 1 to max digits. It returns the digits.
func optionalFraction(s string, max int) (digits string, ok bool) {
	if s == "" {
		return "", true
	}
	if s[0] != '.' {
		return "", false
	}
	s = s[1:]
	if n := digitRun(s); n == 0 || n != len(s) || n > max {
		return "", false
	}
	return s, true
}

// Parse reads a stamp ("2026@346.534"), a date ("2026@346"), the restricted form
// ("2026emt346.534") or a labelled day count ("mjd61384.534", "MJD 61384.534") and
// returns the START of the interval it names, floored to the nanosecond.
//
// Parsing is strict: the whole string must match, with no surrounding white space, no
// sign on non-negative years, ASCII digits only, and the day must exist in that
// week-year. The short form ("@346.534"), the clock form (".534"), a time alone
// ("534emt") and the URL form ("2026%40346.534", see ParseURL) are rejected.
//
// The error wraps ErrSyntax for malformed input and ErrRange for a well-formed string
// that names a non-existent day or a week-year outside [MinWeekYear, MaxWeekYear].
func Parse(s string) (Instant, error) {
	if strings.HasPrefix(s, "mjd") || strings.HasPrefix(s, "MJD") {
		return parseMJD(s)
	}
	return parseStamp(s)
}

func parseStamp(s string) (Instant, error) {
	neg := strings.HasPrefix(s, "-")
	if neg {
		s = s[1:]
	}
	n := digitRun(s)
	if n < 4 {
		return Instant{}, ErrSyntax
	}
	year := s[:n]
	s = s[n:]
	switch {
	case strings.HasPrefix(s, "@"):
		s = s[1:]
	case strings.HasPrefix(s, "emt"):
		s = s[3:]
	default:
		return Instant{}, ErrSyntax
	}
	if digitRun(s) < 3 {
		return Instant{}, ErrSyntax
	}
	day := s[:3]
	frac, ok := optionalFraction(s[3:], MaxPrecision)
	if !ok {
		return Instant{}, ErrSyntax
	}
	if (n > 4 && year[0] == '0') || (neg && allZero(year)) {
		return Instant{}, ErrSyntax // non-canonical year
	}
	if n > 9 {
		return Instant{}, ErrRange
	}
	y := smallInt(year)
	if neg {
		y = -y
	}
	ns, _ := fracToNs(frac)
	return Date(int(y), int(smallInt(day)), ns)
}

func parseMJD(s string) (Instant, error) {
	if strings.HasPrefix(s, "MJD ") {
		s = s[4:]
	} else {
		s = s[3:]
	}
	neg := strings.HasPrefix(s, "-")
	if neg {
		s = s[1:]
	}
	n := digitRun(s)
	if n == 0 {
		return Instant{}, ErrSyntax
	}
	whole := s[:n]
	frac, ok := optionalFraction(s[n:], MaxPrecision)
	if !ok || (n > 1 && whole[0] == '0') {
		return Instant{}, ErrSyntax
	}
	if neg && allZero(whole) && allZero(frac) {
		return Instant{}, ErrSyntax // negative zero
	}
	if n > 15 {
		return Instant{}, ErrRange
	}
	m := smallInt(whole)
	ns, exact := fracToNs(frac)
	if !neg {
		return FromUnixDay(m-MJDUnixEpoch, ns)
	}
	// -(m + f) floored to the nanosecond is -m days minus ceil(f) nanoseconds.
	if !exact {
		ns++
	}
	day := -m - MJDUnixEpoch
	if ns > 0 {
		day--
		ns = NanosPerDay - ns
	}
	return FromUnixDay(day, ns)
}

// ParseURL is Parse that also accepts the URL spelling "2026%40346.534".
func ParseURL(s string) (Instant, error) {
	return Parse(strings.Replace(s, "%40", "@", 1))
}

// ParseTimeOfDay reads a time alone ("534emt", "534.12emt", or the prose form "534 EMT")
// and returns nanoseconds since the start of the day, floored. A time alone is not an
// instant: it has no date.
func ParseTimeOfDay(s string) (nsOfDay int64, err error) {
	switch {
	case strings.HasSuffix(s, " EMT"):
		s = s[:len(s)-4]
	case strings.HasSuffix(s, "emt"):
		s = s[:len(s)-3]
	default:
		return 0, ErrSyntax
	}
	if digitRun(s) < 3 {
		return 0, ErrSyntax
	}
	frac, ok := optionalFraction(s[3:], MaxPrecision-3)
	if !ok {
		return 0, ErrSyntax
	}
	ns, _ := fracToNs(s[:3] + frac)
	return ns, nil
}

// IsStamp reports whether s is a valid stamp or date in the '@' form ("2026@346.534").
//
// A stamp has the shape of an e-mail address and of user@host, and validators such as
// net/mail.ParseAddress accept it. Check IsStamp first wherever text is classified as an
// e-mail address, a host or a mention, and never auto-link a stamp (SPEC section 4).
func IsStamp(s string) bool {
	if !strings.Contains(s, "@") {
		return false
	}
	_, err := parseStamp(s)
	return err == nil
}
