package emt

import (
	"strconv"
	"time"
)

// Form names one of the written forms of SPEC section 3.
type Form int

const (
	FormStamp      Form = iota // 2026@346.53412   the canonical date and time
	FormDate                   // 2026@346         a whole day (precision is ignored)
	FormRestricted             // 2026emt346.53412 only where '@' is not allowed
	FormURL                    // 2026%40346.53412 inside a URL path or query
	FormShort                  // @346.534         display only; never stored or parsed
	FormTime                   // 534emt, 534.12emt  the time of day alone
	FormClock                  // .534             clock faces only
	FormMJD                    // mjd61384.53412   the Modified Julian Date
)

// appendFrac appends exactly prec digits of ns/NanosPerDay, truncated (never rounded).
// Long division one digit at a time keeps everything inside int64.
func appendFrac(b []byte, ns int64, prec int) []byte {
	for k := 0; k < prec; k++ {
		ns *= 10
		b = append(b, byte('0'+ns/NanosPerDay))
		ns %= NanosPerDay
	}
	return b
}

// appendPadded appends v >= 0 in decimal, zero-padded to at least width digits.
func appendPadded(b []byte, v int64, width int) []byte {
	var tmp [20]byte
	s := strconv.AppendInt(tmp[:0], v, 10)
	for k := len(s); k < width; k++ {
		b = append(b, '0')
	}
	return append(b, s...)
}

func (i Instant) appendStamp(b []byte, sep string, prec int, withYear bool) []byte {
	f := i.Fields()
	if withYear {
		y := int64(f.WeekYear)
		if y < 0 {
			b = append(b, '-')
			y = -y
		}
		b = appendPadded(b, y, 4)
	}
	b = append(b, sep...)
	b = appendPadded(b, int64(f.Day), 3)
	if prec > 0 {
		b = append(b, '.')
		b = appendFrac(b, i.ns, prec)
	}
	return b
}

func (i Instant) appendMJD(b []byte, prec int) []byte {
	// The MJD is a real number truncated toward minus infinity: with M the whole MJD day
	// and F the truncated fraction digits, the value is M + 0.F. For negative M that is
	// written -(|M| - 0.F), which needs a borrow whenever F is not zero.
	m := i.day + MJDUnixEpoch
	frac := appendFrac(make([]byte, 0, MaxPrecision), i.ns, prec)
	b = append(b, "mjd"...)
	if m < 0 {
		b = append(b, '-')
		m = -m
		nonzero := false
		for _, c := range frac {
			if c != '0' {
				nonzero = true
				break
			}
		}
		if nonzero {
			m--
			// frac = 10^prec - frac, digit by digit (ten's complement).
			k := len(frac) - 1
			for frac[k] == '0' {
				k--
			}
			frac[k] = '0' + (10 - (frac[k] - '0'))
			for k--; k >= 0; k-- {
				frac[k] = '0' + (9 - (frac[k] - '0'))
			}
		}
	}
	b = strconv.AppendInt(b, m, 10)
	if prec > 0 {
		b = append(b, '.')
		b = append(b, frac...)
	}
	return b
}

// AppendFormat appends the instant in the given form with prec fraction digits.
// Fractions are truncated, never rounded. prec must be 0-18 for stamps, restricted,
// URL, short and MJD forms; 3-18 for FormTime; 1-18 for FormClock. FormDate ignores it.
func (i Instant) AppendFormat(b []byte, form Form, prec int) ([]byte, error) {
	lo := 0
	switch form {
	case FormTime:
		lo = 3
	case FormClock:
		lo = 1
	case FormDate:
		prec = 0
	}
	if prec < lo || prec > MaxPrecision {
		return b, ErrPrecision
	}
	switch form {
	case FormStamp, FormDate:
		return i.appendStamp(b, "@", prec, true), nil
	case FormRestricted:
		return i.appendStamp(b, "emt", prec, true), nil
	case FormURL:
		return i.appendStamp(b, "%40", prec, true), nil
	case FormShort:
		return i.appendStamp(b, "@", prec, false), nil
	case FormTime:
		b = appendFrac(b, i.ns, 3)
		if prec > 3 {
			b = append(b, '.')
			// Continue the same long division past the first three digits.
			all := appendFrac(make([]byte, 0, MaxPrecision), i.ns, prec)
			b = append(b, all[3:]...)
		}
		return append(b, "emt"...), nil
	case FormClock:
		b = append(b, '.')
		return appendFrac(b, i.ns, prec), nil
	case FormMJD:
		return i.appendMJD(b, prec), nil
	}
	return b, ErrStyle
}

// Format returns the instant in the given form. See AppendFormat for the precision rules.
func (i Instant) Format(form Form, prec int) (string, error) {
	b, err := i.AppendFormat(make([]byte, 0, 40), form, prec)
	if err != nil {
		return "", err
	}
	return string(b), nil
}

func (i Instant) mustFormat(form Form, prec int) string {
	s, err := i.Format(form, prec)
	if err != nil {
		panic("emt: precision " + strconv.Itoa(prec) + " is not valid for this form")
	}
	return s
}

// The methods below panic if prec is out of range for the form (see AppendFormat); use
// Format to get an error instead.

// Stamp returns the canonical stamp, "2026@346.53412" for prec 5. prec 0 gives the date.
func (i Instant) Stamp(prec int) string { return i.mustFormat(FormStamp, prec) }

// DateString returns the whole-day form, "2026@346".
func (i Instant) DateString() string { return i.mustFormat(FormDate, 0) }

// Restricted returns "2026emt346.53412", the only fallback where '@' is not allowed.
func (i Instant) Restricted(prec int) string { return i.mustFormat(FormRestricted, prec) }

// URL returns "2026%40346.53412" for use inside a URL path or query. Never place a
// stamp directly after "//" in a URL: "http://2026@046.534/" is user 2026 at host 38.0.2.22.
func (i Instant) URL(prec int) string { return i.mustFormat(FormURL, prec) }

// Short returns "@346.534": DISPLAY ONLY (the year is implied). Never store, exchange
// or parse it; Parse rejects it.
func (i Instant) Short(prec int) string { return i.mustFormat(FormShort, prec) }

// TimeOfDay returns the time alone: "534emt" for prec 3, "534.12emt" for prec 5.
func (i Instant) TimeOfDay(prec int) string { return i.mustFormat(FormTime, prec) }

// Clock returns ".534": for clock faces only.
func (i Instant) Clock(prec int) string { return i.mustFormat(FormClock, prec) }

// MJD returns the labelled Modified Julian Date, "mjd61384.53412", truncated toward
// minus infinity.
func (i Instant) MJD(prec int) string { return i.mustFormat(FormMJD, prec) }

// String returns the stamp with the default 5 fraction digits, "2026@346.53412".
func (i Instant) String() string { return i.mustFormat(FormStamp, 5) }

// ---------- durations ----------

// Unit is a unit of duration for formatting (SPEC section 3b).
type Unit int

const (
	Days      Unit = iota // "d"
	Millidays             // "md"
	Microdays             // "ud" (the micro sign is never emitted)
	Decidays              // "dd"
	Centidays             // "cd"
	// AutoUnit, for DurationWords only, picks the largest unit of which the duration
	// holds at least one whole: d, dd, cd, md, else ud.
	AutoUnit Unit = -1
)

// unitInfo returns the nanoseconds per unit and the symbol.
func unitInfo(u Unit) (per int64, symbol string, ok bool) {
	switch u {
	case Days:
		return NanosPerDay, "d", true
	case Decidays:
		return NanosPerDay / 10, "dd", true
	case Centidays:
		return NanosPerDay / 100, "cd", true
	case Millidays:
		return NanosPerDay / 1_000, "md", true
	case Microdays:
		return NanosPerDay / 1_000_000, "ud", true
	}
	return 0, "", false
}

// FormatDuration writes d as decimal days ("0.062d"), decidays ("dd"), centidays ("2cd"),
// millidays ("62.5md") or microdays ("62500ud") with prec fraction digits (0-18),
// truncated toward zero.
func FormatDuration(d time.Duration, unit Unit, prec int) (string, error) {
	if prec < 0 || prec > MaxPrecision {
		return "", ErrPrecision
	}
	per, suffix, ok := unitInfo(unit)
	if !ok {
		return "", ErrStyle
	}
	a := uint64(d)
	if d < 0 {
		a = -a // two's complement magnitude; correct for MinInt64 too
	}
	whole, rem := a/uint64(per), int64(a%uint64(per))
	digits := make([]byte, 0, MaxPrecision)
	nonzero := whole != 0
	for k := 0; k < prec; k++ {
		rem *= 10
		c := byte('0' + rem/per)
		rem %= per
		nonzero = nonzero || c != '0'
		digits = append(digits, c)
	}
	b := make([]byte, 0, 48)
	if d < 0 && nonzero {
		b = append(b, '-')
	}
	b = strconv.AppendUint(b, whole, 10)
	if prec > 0 {
		b = append(b, '.')
		b = append(b, digits...)
	}
	return string(append(b, suffix...)), nil
}
