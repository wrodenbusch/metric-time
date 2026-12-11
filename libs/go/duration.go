package emt

import (
	"math/big"
	"strings"
	"time"
)

// ParseBigDuration reads a duration written in decimal days ("0.0625d"), decidays
// ("1dd"), centidays ("2cd"), millidays ("62.5md") or microdays ("10ud"; the spelling
// "10µd" is accepted too) and returns
// signed nanoseconds without any limit on size. The magnitude is the smallest one that
// lies inside the interval the digits name (else it is truncated toward zero), so a
// formatted duration parses back to a value that formats identically, and 14 fraction
// digits of a day carry a nanosecond duration exactly.
//
// Parsing is strict: an optional '-', digits with no leading zeros beyond a single 0,
// an optional '.' with 1 to 18 digits, then the unit; no white space.
func ParseBigDuration(s string) (*big.Int, error) {
	v, err := parseBigDuration(s)
	if err != nil {
		return nil, parseErr(s, err)
	}
	return v, nil
}

func parseBigDuration(s string) (*big.Int, error) {
	var perUnit int64
	switch {
	case strings.HasSuffix(s, "md"):
		s, perUnit = s[:len(s)-2], NanosPerDay/1_000
	case strings.HasSuffix(s, "ud"):
		s, perUnit = s[:len(s)-2], NanosPerDay/1_000_000
	case strings.HasSuffix(s, "µd"):
		s, perUnit = s[:len(s)-3], NanosPerDay/1_000_000
	case strings.HasSuffix(s, "dd"):
		s, perUnit = s[:len(s)-2], NanosPerDay/10
	case strings.HasSuffix(s, "cd"):
		s, perUnit = s[:len(s)-2], NanosPerDay/100
	case strings.HasSuffix(s, "d"):
		s, perUnit = s[:len(s)-1], NanosPerDay
	default:
		return nil, ErrSyntax
	}
	neg := strings.HasPrefix(s, "-")
	if neg {
		s = s[1:]
	}
	n := digitRun(s)
	if n == 0 || (n > 1 && s[0] == '0') {
		return nil, ErrSyntax
	}
	frac, ok := optionalFraction(s[n:], MaxPrecision)
	if !ok {
		return nil, ErrSyntax
	}
	// The digits name the interval [U, U+1) x perUnit / 10^len nanoseconds. As for
	// instants, the result is the smallest whole nanosecond inside it, or the floor of
	// its start if it holds none; the sign is applied afterwards.
	units, _ := new(big.Int).SetString(s[:n]+frac, 10)
	scale := new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(len(frac))), nil)
	start := new(big.Int).Mul(units, big.NewInt(perUnit))
	v, rem := new(big.Int).QuoRem(start, scale, new(big.Int))
	if rem.Sign() != 0 {
		ceil := new(big.Int).Add(v, big.NewInt(1))
		end := new(big.Int).Add(start, big.NewInt(perUnit)) // (U + 1) x perUnit
		if new(big.Int).Mul(ceil, scale).Cmp(end) < 0 {
			v = ceil
		}
	}
	if neg {
		v.Neg(v)
	}
	return v, nil
}

// ParseDuration is ParseBigDuration for results that fit a time.Duration (about 292
// years, or 106751 days); larger values return ErrRange.
func ParseDuration(s string) (time.Duration, error) {
	v, err := ParseBigDuration(s)
	if err != nil {
		return 0, err
	}
	if !v.IsInt64() {
		return 0, parseErr(s, ErrRange)
	}
	return time.Duration(v.Int64()), nil
}

// DurationStyle selects how DurationWords names the unit (SPEC section 3b).
type DurationStyle int

const (
	// DurationShort is the everyday form: day/days, and deci, centi, milli, micro with no
	// plural ("2 centi").
	DurationShort DurationStyle = iota
	// DurationFormal: day/days, deciday/decidays, centiday/centidays, milliday/millidays,
	// microday/microdays ("2 centidays").
	DurationFormal
)

var durationNames = [2][5][2]string{ // [style][unit][singular, plural], units d dd cd md ud
	{{"day", "days"}, {"deci", "deci"}, {"centi", "centi"}, {"milli", "milli"}, {"micro", "micro"}},
	{{"day", "days"}, {"deciday", "decidays"}, {"centiday", "centidays"}, {"milliday", "millidays"}, {"microday", "microdays"}},
}

var wordUnits = [5]Unit{Days, Decidays, Centidays, Millidays, Microdays}

func wordUnitIndex(u Unit) int {
	for k, w := range wordUnits {
		if w == u {
			return k
		}
	}
	return -1
}

// DurationWords writes a duration in words: the number exactly as FormatDuration writes
// it (prec decimals, truncated toward zero), a space, and the unit's name, singular only
// when the number is exactly 1 or -1: "2 centi", "1 deciday", "0.5 days", "1.0 days".
// unit may be AutoUnit, which picks the largest unit holding at least one whole
// (30 minutes is "2 centi"). It returns ErrStyle for an unknown unit or style and
// ErrPrecision for prec outside 0-18.
func DurationWords(d time.Duration, unit Unit, style DurationStyle, prec int) (string, error) {
	if unit == AutoUnit {
		a := d
		if a < 0 {
			a = -a // MinInt64 stays negative and falls through to Days below
		}
		unit = Microdays
		for _, u := range wordUnits {
			per, _, _ := unitInfo(u)
			if a < 0 || int64(a) >= per {
				unit = u
				break
			}
		}
	}
	k := wordUnitIndex(unit)
	if k < 0 || (style != DurationShort && style != DurationFormal) {
		return "", ErrStyle
	}
	s, err := FormatDuration(d, unit, prec)
	if err != nil {
		return "", err
	}
	_, sym, _ := unitInfo(unit)
	num := s[:len(s)-len(sym)]
	name := durationNames[style][k][1]
	if num == "1" || num == "-1" {
		name = durationNames[style][k][0]
	}
	return num + " " + name, nil
}

// ParseBigDurationWords strictly reads a duration written by DurationWords in either
// style ("2 centi", "1 deciday", "0.5 days", "-1 day") and returns signed nanoseconds by
// the same earliest-instant rule as ParseBigDuration. Spacing and lower case are exact; a
// singular formal name needs the number exactly 1 or -1 and a plural one must not have
// it; the short names have one form.
func ParseBigDurationWords(s string) (*big.Int, error) {
	v, err := parseBigDurationWords(s)
	if err != nil {
		return nil, parseErr(s, err)
	}
	return v, nil
}

func parseBigDurationWords(s string) (*big.Int, error) {
	sp := strings.IndexByte(s, ' ')
	if sp < 0 {
		return nil, ErrSyntax
	}
	num, word := s[:sp], s[sp+1:]
	one := num == "1" || num == "-1"
	for style := range durationNames {
		for k, names := range durationNames[style] {
			singular, plural := names[0], names[1]
			if word != singular && word != plural {
				continue
			}
			if singular != plural && ((word == singular) != one) {
				return nil, ErrSyntax // singular only with 1, plural never with 1
			}
			_, sym, _ := unitInfo(wordUnits[k])
			// num must itself be a strict duration number; the unit symbol is appended
			// so that ParseBigDuration's grammar decides (no '+', no leading zeros, ...).
			if strings.ContainsAny(num, "dcmuµ") {
				return nil, ErrSyntax
			}
			return parseBigDuration(num + sym)
		}
	}
	return nil, ErrSyntax
}

// ParseDurationWords is ParseBigDurationWords for results that fit a time.Duration;
// larger values return ErrRange.
func ParseDurationWords(s string) (time.Duration, error) {
	v, err := ParseBigDurationWords(s)
	if err != nil {
		return 0, err
	}
	if !v.IsInt64() {
		return 0, parseErr(s, ErrRange)
	}
	return time.Duration(v.Int64()), nil
}
