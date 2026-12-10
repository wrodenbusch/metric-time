package emt

import (
	"math/big"
	"strings"
	"time"
)

// ParseBigDuration reads a duration written in decimal days ("0.0625d"), millidays
// ("62.5md") or microdays ("10ud"; the spelling "10µd" is accepted too) and returns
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
