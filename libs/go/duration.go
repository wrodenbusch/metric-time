package emt

import (
	"math/big"
	"strings"
	"time"
)

// ParseBigDuration reads a duration written in decimal days ("0.0625d"), millidays
// ("62.5md") or microdays ("10ud"; the spelling "10µd" is accepted too) and returns
// signed nanoseconds, truncated toward zero, without any limit on size.
//
// Parsing is strict: an optional '-', digits with no leading zeros beyond a single 0,
// an optional '.' with 1 to 18 digits, then the unit; no white space.
func ParseBigDuration(s string) (*big.Int, error) {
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
	// |ns| = floor(int(whole + frac) * perUnit / 10^len(frac)), as in the reference.
	v, _ := new(big.Int).SetString(s[:n]+frac, 10)
	v.Mul(v, big.NewInt(perUnit))
	v.Quo(v, new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(len(frac))), nil))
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
		return 0, ErrRange
	}
	return time.Duration(v.Int64()), nil
}
