package emt

import (
	"bytes"
	"database/sql"
	"encoding"
	"encoding/json"
	"errors"
	"fmt"
	"log/slog"
	"math"
	"math/big"
	"math/rand"
	"net/mail"
	"net/url"
	"regexp"
	"strings"
	"testing"
	"time"
)

var (
	_ encoding.TextMarshaler   = Instant{}
	_ encoding.TextUnmarshaler = (*Instant)(nil)
	_ sql.Scanner              = (*Instant)(nil)
)

// ---------- an independent oracle: the reference's formulas in big.Int ----------

var bigDay = big.NewInt(NanosPerDay)

func pow10big(n int) *big.Int { return new(big.Int).Exp(big.NewInt(10), big.NewInt(int64(n)), nil) }

func pad(s string, n int) string {
	for len(s) < n {
		s = "0" + s
	}
	return s
}

func refFrac(nsOfDay int64, prec int) string {
	if prec == 0 {
		return ""
	}
	v := new(big.Int).Mul(big.NewInt(nsOfDay), pow10big(prec))
	return pad(v.Div(v, bigDay).String(), prec)
}

func refMJD(ns *big.Int, prec int) string {
	u := new(big.Int).Add(ns, new(big.Int).Mul(big.NewInt(MJDUnixEpoch), bigDay))
	u.Mul(u, pow10big(prec))
	u.Div(u, bigDay) // Euclidean division: floor for a positive divisor
	sign := ""
	if u.Sign() < 0 {
		sign = "-"
		u.Neg(u)
	}
	whole, frac := new(big.Int).QuoRem(u, pow10big(prec), new(big.Int))
	if prec == 0 {
		return "mjd" + sign + whole.String()
	}
	return "mjd" + sign + whole.String() + "." + pad(frac.String(), prec)
}

// refEarliest is the reference's _earliest: the earliest whole nanosecond inside
// [units/scale, (units+1)/scale) days, or the floor of the start if there is none.
func refEarliest(units, scale *big.Int) *big.Int {
	start := new(big.Int).Mul(units, bigDay)
	c, m := new(big.Int).DivMod(start, scale, new(big.Int)) // floor
	if m.Sign() == 0 {
		return c
	}
	ceil := new(big.Int).Add(c, big.NewInt(1))
	end := new(big.Int).Add(start, bigDay) // (units + 1) * day
	if new(big.Int).Mul(ceil, scale).Cmp(end) < 0 {
		return ceil
	}
	return c
}

func refParseMJD(s string) *big.Int { // s is known to be valid
	s = strings.TrimPrefix(strings.TrimPrefix(s, "mjd"), "-")
	whole, frac, _ := strings.Cut(s, ".")
	u, _ := new(big.Int).SetString(whole+frac, 10)
	return u
}

var (
	reStamp = regexp.MustCompile(`\A(-?)([0-9]{4,})(@|emt)([0-9]{3})(?:\.([0-9]{1,18}))?\z`)
	reMJD   = regexp.MustCompile(`\A(?:mjd|MJD ?)(-?)([0-9]+)(?:\.([0-9]{1,18}))?\z`)
	reTime  = regexp.MustCompile(`\A([0-9]{3})(?:\.([0-9]{1,15}))?(?:emt| EMT)\z`)
)

func randomInstant(r *rand.Rand) Instant {
	var day int64
	switch r.Intn(4) {
	case 0: // near now
		day = 20_000 + r.Int63n(2_000)
	case 1: // the vectors' span, about -5000 to 20000
		day = -2_600_000 + r.Int63n(9_200_000)
	case 2: // around the Unix and MJD epochs, where signs change
		day = []int64{0, -MJDUnixEpoch}[r.Intn(2)] + r.Int63n(7) - 3
	default: // anywhere in the supported range
		day = minUnixDay + r.Int63n(maxUnixDay-minUnixDay+1)
	}
	var ns int64
	switch r.Intn(5) {
	case 0:
		ns = 0
	case 1:
		ns = NanosPerDay - 1 - r.Int63n(3)
	case 2:
		ns = r.Int63n(86_400) * 1_000_000_000 // whole seconds
	default:
		ns = r.Int63n(NanosPerDay)
	}
	return Instant{day, ns}
}

func TestPropertiesAgainstBigIntOracle(t *testing.T) {
	r := rand.New(rand.NewSource(20261210))
	const n = 200_000
	for k := 0; k < n; k++ {
		i := randomInstant(r)
		prec := r.Intn(MaxPrecision + 1)
		f := i.Fields()
		ys := fmt.Sprintf("%04d", f.WeekYear)
		if f.WeekYear < 0 {
			ys = fmt.Sprintf("-%04d", -f.WeekYear)
		}
		want := fmt.Sprintf("%s@%03d", ys, f.Day)
		if prec > 0 {
			want += "." + refFrac(f.NsOfDay, prec)
		}
		got := i.Stamp(prec)
		if got != want {
			t.Fatalf("Stamp(%d) of %v = %q, want %q", prec, i.BigUnixNano(), got, want)
		}
		// parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day, exactly, in big
		// integers; equality from 14 digits up; and format(parse(s), p) == s.
		p, err := Parse(got)
		if err != nil {
			t.Fatalf("Parse(%q): %v", got, err)
		}
		diff := new(big.Int).Sub(i.BigUnixNano(), p.BigUnixNano())
		if p.Stamp(prec) != got || (prec >= 14 && p != i) {
			t.Fatalf("Parse(%q) = %v, which formats as %q", got, p.BigUnixNano(), p.Stamp(prec))
		}
		// diff < day / 10^prec  <=>  diff * 10^prec < day
		if diff.Sign() < 0 || new(big.Int).Mul(diff, pow10big(prec)).Cmp(bigDay) >= 0 {
			t.Fatalf("Parse(%q) is %s ns before the instant", got, diff)
		}
		if f.WeekYear != i.WeekYear() || p.WeekYear() != f.WeekYear || p.Day() != f.Day {
			t.Fatalf("field mismatch after parsing %q", got)
		}

		mjd := i.MJD(prec)
		if want := refMJD(i.BigUnixNano(), prec); mjd != want {
			t.Fatalf("MJD(%d) of %v = %q, want %q", prec, i.BigUnixNano(), mjd, want)
		}
		pm, err := Parse(mjd)
		if err != nil {
			t.Fatalf("Parse(%q): %v", mjd, err)
		}
		u := refParseMJD(mjd)
		if strings.HasPrefix(mjd, "mjd-") {
			u.Neg(u)
		}
		u = refEarliest(u, pow10big(prec))
		u.Sub(u, new(big.Int).Mul(big.NewInt(MJDUnixEpoch), bigDay))
		if pm.BigUnixNano().Cmp(u) != 0 {
			t.Fatalf("Parse(%q) = %s, reference formula gives %s", mjd, pm.BigUnixNano(), u)
		}
		if pm.After(i) || pm.MJD(prec) != mjd || (prec >= 14 && pm != i) {
			t.Fatalf("Parse(%q) = %v, which formats as %q", mjd, pm.BigUnixNano(), pm.MJD(prec))
		}

		if prec >= 3 {
			tod := i.TimeOfDay(prec)
			all := refFrac(f.NsOfDay, prec)
			want := all[:3] + "emt"
			if prec > 3 {
				want = all[:3] + "." + all[3:] + "emt"
			}
			ns, err := ParseTimeOfDay(tod)
			if tod != want || err != nil || ns > f.NsOfDay || (prec >= 14 && ns != f.NsOfDay) || (Instant{0, ns}).TimeOfDay(prec) != tod {
				t.Fatalf("TimeOfDay(%d) = %q (want %q), parsed %d, %v", prec, tod, want, ns, err)
			}
		}
		if prec >= 1 {
			if got, want := i.Clock(prec), "."+refFrac(f.NsOfDay, prec); got != want {
				t.Fatalf("Clock(%d) = %q, want %q", prec, got, want)
			}
		}

		// The text round trip is exact.
		b, _ := i.MarshalText()
		var back Instant
		if err := back.UnmarshalText(b); err != nil || back != i {
			t.Fatalf("text round trip of %s: %v, %v", b, back.BigUnixNano(), err)
		}
		if FromTime(i.Time()) != i {
			t.Fatalf("time.Time round trip of %v", i.BigUnixNano())
		}
	}
	t.Logf("%d random instants checked against a big.Int oracle", n)
}

func TestDurationAgainstBigIntOracle(t *testing.T) {
	r := rand.New(rand.NewSource(7))
	units := []struct {
		u     Unit
		scale int64
		s     string
	}{{Days, 1, "d"}, {Millidays, 1_000, "md"}, {Microdays, 1_000_000, "ud"}}
	edge := []int64{0, 1, -1, math.MaxInt64, math.MinInt64, NanosPerDay, -NanosPerDay, NanosPerDay - 1, 86_399_999, -86_399_999}
	for k := 0; k < 50_000; k++ {
		ns := int64(r.Uint64())
		switch {
		case k < len(edge):
			ns = edge[k]
		case k%3 == 0:
			ns = r.Int63n(10*NanosPerDay) - 5*NanosPerDay
		}
		u := units[r.Intn(3)]
		prec := r.Intn(MaxPrecision + 1)
		a := new(big.Int).Abs(big.NewInt(ns))
		a.Mul(a, big.NewInt(u.scale))
		a.Mul(a, pow10big(prec))
		a.Quo(a, bigDay)
		sign := ""
		if ns < 0 && a.Sign() != 0 {
			sign = "-"
		}
		whole, frac := new(big.Int).QuoRem(a, pow10big(prec), new(big.Int))
		want := sign + whole.String()
		if prec > 0 {
			want += "." + pad(frac.String(), prec)
		}
		want += u.s
		if got, err := FormatDuration(time.Duration(ns), u.u, prec); err != nil || got != want {
			t.Fatalf("FormatDuration(%d, %s, %d) = %q, %v; want %q", ns, u.s, prec, got, err, want)
		}
	}
	// |parse(format(d))| <= |d| and within one unit of the last digit; the same sign;
	// format(parse(s)) == s; and exact once the last digit is finer than a nanosecond.
	for k := 0; k < 50_000; k++ {
		ns := int64(r.Uint64())
		u := units[r.Intn(3)]
		prec := r.Intn(MaxPrecision + 1)
		s, _ := FormatDuration(time.Duration(ns), u.u, prec)
		back, err := ParseBigDuration(s)
		if err != nil || !back.IsInt64() {
			t.Fatalf("ParseBigDuration(%q): %v, %v", s, back, err)
		}
		diff := new(big.Int).Sub(new(big.Int).Abs(big.NewInt(ns)), new(big.Int).Abs(back))
		// diff < day / (scale * 10^prec)
		lim := new(big.Int).Mul(diff, big.NewInt(u.scale))
		lim.Mul(lim, pow10big(prec))
		if diff.Sign() < 0 || lim.Cmp(bigDay) >= 0 || (back.Sign() != 0 && (back.Sign() < 0) != (ns < 0)) {
			t.Fatalf("ParseBigDuration(%q) = %s for %d", s, back, ns)
		}
		if again, _ := FormatDuration(time.Duration(back.Int64()), u.u, prec); again != s && "-"+again != s {
			t.Fatalf("format(parse(%q)) = %q", s, again)
		}
		// One unit of the last digit is day / (scale * 10^prec) ns: below 1 ns from 14, 11 and 8 digits.
		if prec >= map[int64]int{1: 14, 1_000: 11, 1_000_000: 8}[u.scale] && diff.Sign() != 0 {
			t.Fatalf("ParseBigDuration(%q) = %s, not exactly %d", s, back, ns)
		}
	}
	if _, err := FormatDuration(1, Days, 19); !errors.Is(err, ErrPrecision) {
		t.Error("precision 19 accepted")
	}
}

func TestPrecisionLimits(t *testing.T) {
	i := FromUnixNano(1796906937600000000)
	for _, c := range []struct {
		form   Form
		lo, hi int
	}{{FormStamp, 0, 18}, {FormRestricted, 0, 18}, {FormURL, 0, 18}, {FormShort, 0, 18}, {FormTime, 3, 18}, {FormClock, 1, 18}, {FormMJD, 0, 18}} {
		for p := -1; p <= 19; p++ {
			_, err := i.Format(c.form, p)
			if (err == nil) != (p >= c.lo && p <= c.hi) {
				t.Errorf("form %d precision %d: err = %v", c.form, p, err)
			}
		}
	}
	if s, err := i.Format(FormDate, 99); err != nil || s != "2026@346" {
		t.Errorf("FormDate = %q, %v", s, err)
	}
	defer func() {
		if recover() == nil {
			t.Error("TimeOfDay(2) did not panic")
		}
	}()
	_ = i.TimeOfDay(2)
}

func TestArithmetic(t *testing.T) {
	i := FromUnixNano(1796906937600000000) // 2026@346.534
	if got := i.Add(Milliday * 466).String(); got != "2026@347.00000" {
		t.Errorf("Add = %s", got)
	}
	if got := i.Add(-535 * Milliday).Stamp(3); got != "2026@345.999" {
		t.Errorf("Add negative = %s", got)
	}
	if got := i.AddDays(25).Stamp(3); got != "2027@000.534" {
		t.Errorf("AddDays = %s", got)
	}
	if got := i.AddWeeks(-1).Stamp(3); got != "2026@339.534" || i.AddWeeks(-1).Weekday() != i.Weekday() {
		t.Errorf("AddWeeks = %s", got)
	}
	if i.AddDays(1).Sub(i) != Day || i.Sub(i.AddDays(1)) != -Day || i.AddDays(-400).DaysSince(i) != -400 {
		t.Error("Sub or DaysSince wrong")
	}
	if i.StartOfDay().Stamp(9) != "2026@346.000000000" {
		t.Error("StartOfDay wrong")
	}
	if !i.Before(i.Add(1)) || !i.After(i.Add(-1)) || !i.Equal(i) || i.Compare(i.AddDays(1)) != -1 || i.Compare(i.AddDays(-1)) != 1 || i.Compare(i) != 0 {
		t.Error("ordering wrong")
	}
	// Saturation, never wrap-around.
	if Max().Add(1) != Max() || Min().Add(-1) != Min() || Max().AddDays(math.MaxInt64) != Max() || Min().AddDays(math.MinInt64) != Min() ||
		Max().AddWeeks(math.MaxInt64) != Max() || Min().AddWeeks(math.MinInt64) != Min() {
		t.Error("Add does not saturate")
	}
	if Max().Sub(Min()) != math.MaxInt64 || Min().Sub(Max()) != math.MinInt64 {
		t.Error("Sub does not saturate")
	}
	if Max().WeekYear() != MaxWeekYear || Min().WeekYear() != MinWeekYear || Min().Day() != 0 {
		t.Errorf("range ends: %v %v", Min(), Max())
	}
	// Sub at the edges of int64, against big.Int.
	r := rand.New(rand.NewSource(3))
	lim := new(big.Int)
	for k := 0; k < 100_000; k++ {
		a := Instant{r.Int63n(250_000) - 125_000, r.Int63n(NanosPerDay)}
		b := Instant{a.day + r.Int63n(213_510) - 106_755, r.Int63n(NanosPerDay)}
		if k%4 == 0 {
			b.ns = []int64{0, NanosPerDay - 1, a.ns}[r.Intn(3)]
		}
		want := lim.Sub(a.BigUnixNano(), b.BigUnixNano())
		got := a.Sub(b)
		switch {
		case want.IsInt64() && int64(got) != want.Int64(),
			!want.IsInt64() && want.Sign() > 0 && got != math.MaxInt64,
			!want.IsInt64() && want.Sign() < 0 && got != math.MinInt64:
			t.Fatalf("Sub(%v, %v) = %d, want %s", a, b, got, want)
		}
		if want.IsInt64() && b.Add(got) != a {
			t.Fatalf("b.Add(a.Sub(b)) != a for %v, %v", a, b)
		}
	}
	// UnixNano at the edges of int64.
	for _, ns := range []int64{math.MaxInt64, math.MinInt64, math.MaxInt64 - 1, math.MinInt64 + 1, 0, -1, 1} {
		if got, ok := FromUnixNano(ns).UnixNano(); !ok || got != ns {
			t.Errorf("UnixNano round trip of %d = %d, %v", ns, got, ok)
		}
	}
	if got, ok := FromUnixNano(math.MaxInt64).Add(1).UnixNano(); ok || got != math.MaxInt64 {
		t.Errorf("UnixNano just above int64 = %d, %v", got, ok)
	}
	if got, ok := FromUnixNano(math.MinInt64).Add(-1).UnixNano(); ok || got != math.MinInt64 {
		t.Errorf("UnixNano just below int64 = %d, %v", got, ok)
	}
}

func TestPlusYears(t *testing.T) {
	leap, _ := Date(2026, 368, 12345) // 1 January 2027
	got, err := leap.PlusYears(1, Clamp)
	if err != nil || got.Stamp(0) != "2027@363" || got.NsOfDay() != 12345 {
		t.Errorf("clamp: %v, %v", got, err)
	}
	if _, err := leap.PlusYears(1, Strict); !errors.Is(err, ErrNoSuchDay) {
		t.Errorf("strict: %v", err)
	}
	if _, err := leap.PlusYears(MaxWeekYear, Clamp); !errors.Is(err, ErrRange) {
		t.Errorf("out of range: %v", err)
	}
	long := 0
	for y := 2000; y < 2400; y++ {
		if IsLongYear(y) {
			long++
		}
	}
	if long != 71 {
		t.Errorf("%d long years in 400, want 71", long)
	}
	if YearLength(MaxWeekYear+1) != 0 || IsLongYear(MinWeekYear-1) {
		t.Error("out-of-range week-year not rejected")
	}
}

func TestGregorianNewYearIsNotWeekYear(t *testing.T) {
	i := FromTime(time.Date(2027, 1, 1, 0, 0, 0, 0, time.UTC))
	if i.Stamp(0) != "2026@368" || i.WeekYear() != 2026 || !i.LeapWeek() || i.Quarter() != 4 || i.Week() != 52 {
		t.Errorf("1 January 2027 = %v", i)
	}
	// The location of a time.Time is irrelevant.
	tokyo := time.FixedZone("JST", 9*3600)
	if FromTime(i.Time().In(tokyo)) != i {
		t.Error("time zone changed the instant")
	}
}

func TestRangeErrors(t *testing.T) {
	for _, s := range []string{"1000000000@000", "-1000000000@000", "99999999999999999999999999@000", "mjd9999999999999999999", "mjd-400000000000", "mjd400000000000"} {
		if _, err := Parse(s); !errors.Is(err, ErrRange) {
			t.Errorf("Parse(%q): %v, want ErrRange", s, err)
		}
	}
	for _, s := range []string{"999999999@363.999999999999999999", "-999999999@000"} {
		i, err := Parse(s)
		if err != nil || !strings.HasPrefix(i.Stamp(18), strings.SplitN(s, ".", 2)[0]) {
			t.Errorf("Parse(%q) = %v, %v", s, i, err)
		}
	}
	if _, err := FromBigUnixNano(new(big.Int).Lsh(big.NewInt(1), 200)); !errors.Is(err, ErrRange) {
		t.Error("huge big.Int accepted")
	}
	if _, err := FromUnixDay(0, NanosPerDay); !errors.Is(err, ErrRange) {
		t.Error("ns of day out of range accepted")
	}
	far := time.Unix(math.MaxInt64/2, 0)
	if FromTime(far) != Max() || FromTime(time.Unix(math.MinInt64/2, 0)) != Min() {
		t.Error("FromTime does not saturate")
	}
}

func TestTextJSONAndSQL(t *testing.T) {
	type doc struct {
		At   Instant         `json:"at"`
		Seen map[Instant]int `json:"seen"`
		Opt  *Instant        `json:"opt,omitempty"`
	}
	i, _ := Parse("2026@346.534")
	raw, err := json.Marshal(doc{At: i, Seen: map[Instant]int{i: 1}})
	if err != nil || string(raw) != `{"at":"2026@346.534000000000000000","seen":{"2026@346.534000000000000000":1}}` {
		t.Fatalf("json.Marshal = %s, %v", raw, err)
	}
	var back doc
	if err := json.Unmarshal(raw, &back); err != nil || back.At != i || back.Seen[i] != 1 {
		t.Fatalf("json.Unmarshal = %+v, %v", back, err)
	}
	for _, bad := range []string{`{"at":"@346.534"}`, `{"at":"2025@364"}`, `{"at":61384.534}`, `{"at":" 2026@346"}`} {
		if err := json.Unmarshal([]byte(bad), &back); err == nil {
			t.Errorf("json.Unmarshal accepted %s", bad)
		}
	}
	if err := json.Unmarshal([]byte(`{"at":"2026emt346.5"}`), &back); err != nil || back.At.Stamp(1) != "2026@346.5" {
		t.Errorf("restricted form in JSON: %v, %v", back.At, err)
	}

	v, err := i.Value()
	tm, isTime := v.(time.Time)
	if err != nil || !isTime || !tm.Equal(i.Time()) || tm.Location() != time.UTC {
		t.Fatalf("Value = %v, %v", v, err)
	}
	var s Instant
	for _, src := range []any{tm, "2026@346.534", []byte("mjd61384.534"), tm.In(time.FixedZone("x", -7200))} {
		s = Instant{}
		if err := s.Scan(src); err != nil || s != i {
			t.Errorf("Scan(%v) = %v, %v", src, s, err)
		}
	}
	for _, src := range []any{nil, int64(5), 1.5, "nonsense", true} {
		if err := s.Scan(src); err == nil {
			t.Errorf("Scan(%v) accepted", src)
		}
	}
	var n sql.Null[Instant]
	if err := n.Scan(nil); err != nil || n.Valid {
		t.Errorf("sql.Null scan of NULL: %+v, %v", n, err)
	}
	if err := n.Scan(tm); err != nil || !n.Valid || n.V != i {
		t.Errorf("sql.Null scan: %+v, %v", n, err)
	}
}

func TestSlog(t *testing.T) {
	var buf bytes.Buffer
	log := slog.New(slog.NewJSONHandler(&buf, &slog.HandlerOptions{ReplaceAttr: func(_ []string, a slog.Attr) slog.Attr {
		if a.Key == slog.TimeKey {
			return slog.Attr{}
		}
		return a
	}}))
	i, _ := Parse("2026@346.534")
	log.Info("x", "at", i)
	if got := strings.TrimSpace(buf.String()); got != `{"level":"INFO","msg":"x","at":{"iso":"2026-12-10T12:48:57.6Z","emt":"2026@346.53400"}}` {
		t.Errorf("slog output: %s", got)
	}
}

// SPEC section 4: a stamp has the shape of an e-mail address and of user@host. The
// standard library's validators DO accept one, which is exactly why callers need
// IsStamp. This test pins both facts.
func TestInteroperabilityGuards(t *testing.T) {
	for _, s := range []string{"2026@346.534", "2026@046.534", "2026@100.5"} {
		if !IsStamp(s) {
			t.Errorf("IsStamp(%q) = false", s)
		}
		if _, err := mail.ParseAddress(s); err != nil {
			t.Logf("net/mail now rejects %q (%v); the guard is still required for other validators", s, err)
		}
	}
	for _, s := range []string{"user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364", "", "2026@346.534 "} {
		if IsStamp(s) {
			t.Errorf("IsStamp(%q) = true", s)
		}
	}
	// A stamp directly after "//" is userinfo and a host, not a time.
	u, err := url.Parse("http://2026@046.534/")
	if err != nil || u.User.Username() != "2026" || u.Host != "046.534" {
		t.Errorf("url.Parse: %v, %v", u, err)
	}
	// The URL helper output is safe in a path or query and survives a round trip.
	i, _ := Parse("2026@046.534")
	u, err = url.Parse("https://earthmetrictime.org/at/" + i.URL(3) + "?t=" + i.URL(3))
	if err != nil || u.User != nil || u.Host != "earthmetrictime.org" || u.Path != "/at/2026@046.534" || u.Query().Get("t") != "2026@046.534" {
		t.Errorf("URL form: %+v, %v", u, err)
	}
	if got, err := ParseURL(i.URL(3)); err != nil || got != i {
		t.Errorf("ParseURL: %v, %v", got, err)
	}
	if url.QueryEscape(i.Stamp(3)) != i.URL(3) {
		t.Errorf("URL form differs from url.QueryEscape: %s", url.QueryEscape(i.Stamp(3)))
	}
}

// ---------- fuzzing ----------

func FuzzParse(f *testing.F) {
	v := loadVectors(f)
	for _, c := range v.ParseOK {
		f.Add(c.Input)
	}
	for _, s := range v.ParseBad {
		f.Add(s)
	}
	for _, s := range []string{"mjd-0.000000000000000001", "-0044@100.25", "999999999@363.9", "2026emt000.000000000000000001"} {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		i, err := Parse(s)
		// The reference grammar, as regular expressions, decides what is well formed.
		wellFormed := reStamp.MatchString(s) || reMJD.MatchString(s)
		if !wellFormed {
			if !errors.Is(err, ErrSyntax) {
				t.Fatalf("Parse(%q) = %v, %v; the grammar rejects it", s, i, err)
			}
			return
		}
		if err != nil {
			if !errors.Is(err, ErrSyntax) && !errors.Is(err, ErrRange) {
				t.Fatalf("Parse(%q): unexpected error %v", s, err)
			}
			return
		}
		// Accepted: 18 digits carry the instant exactly.
		again, err := Parse(i.Stamp(MaxPrecision))
		if err != nil || again != i {
			t.Fatalf("Parse(%q) = %v; re-parse gives %v, %v", s, i.BigUnixNano(), again.BigUnixNano(), err)
		}
		if m := reStamp.FindStringSubmatch(s); m != nil {
			// format(parse(s), p) == s whenever the named interval holds a whole nanosecond
			// (always up to 13 digits); the date never changes.
			canon := strings.Replace(s, "emt", "@", 1)
			if got := i.Stamp(len(m[5])); got != canon && (len(m[5]) <= 13 || !strings.HasPrefix(got, canon[:strings.Index(canon, "@")+4])) {
				t.Fatalf("Parse(%q) formats back as %q", s, got)
			}
		}
	})
}

func FuzzParseTimeOfDay(f *testing.F) {
	v := loadVectors(f)
	for _, c := range v.TimeOK {
		f.Add(c.Input)
	}
	for _, s := range v.TimeBad {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		ns, err := ParseTimeOfDay(s)
		if reTime.MatchString(s) != (err == nil) {
			t.Fatalf("ParseTimeOfDay(%q) = %d, %v; grammar says %v", s, ns, err, reTime.MatchString(s))
		}
		if err == nil && (ns < 0 || ns >= NanosPerDay || !strings.HasPrefix(s, Instant{0, ns}.TimeOfDay(3)[:3])) {
			t.Fatalf("ParseTimeOfDay(%q) = %d", s, ns)
		}
	})
}

var reDuration = regexp.MustCompile(`\A(-?)([0-9]+)(?:\.([0-9]{1,18}))?(d|dd|cd|md|ud|\x{b5}d)\z`)

func FuzzParseDuration(f *testing.F) {
	v := loadVectors(f)
	for _, c := range v.DurationOK {
		f.Add(c.Input)
	}
	for _, s := range v.DurationBad {
		f.Add(s)
	}
	f.Fuzz(func(t *testing.T, s string) {
		got, err := ParseBigDuration(s)
		m := reDuration.FindStringSubmatch(s)
		wellFormed := m != nil && (len(m[2]) == 1 || m[2][0] != '0')
		if wellFormed != (err == nil) {
			t.Fatalf("ParseBigDuration(%q) = %v, %v; grammar says %v", s, got, err, wellFormed)
		}
		d, err2 := ParseDuration(s)
		if err == nil && got.IsInt64() != (err2 == nil) || (err2 == nil && int64(d) != got.Int64()) {
			t.Fatalf("ParseDuration(%q) = %d, %v; big result %v", s, d, err2, got)
		}
	})
}

// ---------- benchmarks ----------

var sink any

func BenchmarkFields(b *testing.B) {
	i := FromUnixNano(1796906937600000000)
	for n := 0; n < b.N; n++ {
		sink = i.Add(time.Duration(n)).Fields()
	}
}

func BenchmarkStamp5(b *testing.B) {
	i := FromUnixNano(1796906937600000000)
	buf := make([]byte, 0, 40)
	b.ReportAllocs()
	for n := 0; n < b.N; n++ {
		buf, _ = i.AppendFormat(buf[:0], FormStamp, 5)
	}
	sink = buf
}

func BenchmarkString(b *testing.B) {
	i := FromUnixNano(1796906937600000000)
	b.ReportAllocs()
	for n := 0; n < b.N; n++ {
		sink = i.String()
	}
}

func BenchmarkParse(b *testing.B) {
	b.ReportAllocs()
	for n := 0; n < b.N; n++ {
		i, _ := Parse("2026@346.53412")
		sink = i
	}
}
