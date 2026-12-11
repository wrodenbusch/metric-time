package emt

import (
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"math/big"
	"os"
	"strings"
	"testing"
	"time"
)

// The shared test suite, read from the repository (never copied).
const vectorsPath = "../../vectors/vectors.json"

type instantRow struct {
	UnixNs      string `json:"unix_ns"`
	WeekYear    int    `json:"week_year"`
	Day         int    `json:"day"`
	NsOfDay     string `json:"ns_of_day"`
	Weekday     int    `json:"weekday"`
	Week        int    `json:"week"`
	Quarter     int    `json:"quarter"`
	LeapWeek    bool   `json:"leap_week"`
	LongYear    bool   `json:"long_year"`
	MJDDay      int64  `json:"mjd_day"`
	Date        string `json:"date"`
	Stamp3      string `json:"stamp3"`
	Stamp5      string `json:"stamp5"`
	Stamp9      string `json:"stamp9"`
	Restricted3 string `json:"restricted3"`
	URL3        string `json:"url3"`
	Short3      string `json:"short3"`
	Time3       string `json:"time3"`
	Time5       string `json:"time5"`
	Clock3      string `json:"clock3"`
	Clock5      string `json:"clock5"`
	MJD0        string `json:"mjd0"`
	MJD3        string `json:"mjd3"`
	MJD5        string `json:"mjd5"`
}

type vectorFile struct {
	Instants []instantRow `json:"instants"`
	ParseOK  []struct {
		Input  string `json:"input"`
		UnixNs string `json:"unix_ns"`
	} `json:"parse_ok"`
	ParseBad   []string `json:"parse_bad"`
	ParseURLOK []struct {
		Input  string `json:"input"`
		UnixNs string `json:"unix_ns"`
	} `json:"parse_url_ok"`
	TimeOK []struct {
		Input   string `json:"input"`
		NsOfDay string `json:"ns_of_day"`
	} `json:"time_ok"`
	TimeBad []string `json:"time_bad"`
	Years   []struct {
		WeekYear     int   `json:"week_year"`
		StartUnixDay int64 `json:"start_unix_day"`
		Length       int   `json:"length"`
	} `json:"years"`
	PlusYears []struct {
		WeekYear       int  `json:"week_year"`
		Day            int  `json:"day"`
		Years          int  `json:"years"`
		ResultWeekYear int  `json:"result_week_year"`
		ResultDay      int  `json:"result_day"`
		Clamped        bool `json:"clamped"`
	} `json:"plus_years"`
	Durations  []map[string]string `json:"durations"`
	Roundtrip  []map[string]string `json:"roundtrip"`
	DurationOK []struct {
		Input string `json:"input"`
		Ns    string `json:"ns"`
	} `json:"duration_ok"`
	DurationBad       []string            `json:"duration_bad"`
	DurationRoundtrip []map[string]string `json:"duration_roundtrip"`
	Spoken            []struct {
		Millidays int    `json:"millidays"`
		Text      string `json:"text"`
	} `json:"spoken"`
	Words []struct {
		WeekYear      int    `json:"week_year"`
		Day           string `json:"day"` // the "day" style text, e.g. "2026 day 346"
		ISOWeek       int    `json:"iso_week"`
		ISOWeekday    int    `json:"iso_weekday"`
		QuarterNumber *int   `json:"quarter_number"` // null in the leap week
		WeekOfQuarter *int   `json:"week_of_quarter"`
		WeekdayName   string `json:"weekday_name"`
		LeapWeek      bool   `json:"leap_week"`
		Quarter       string `json:"quarter"`
		Season        string `json:"season"`
		Year          string `json:"year"`
		Week          string `json:"week"`
		Display       string `json:"display"`
	} `json:"words"`
	WordsBad     []string `json:"words_bad"`
	RecurQuarter []struct {
		WeekYear      int `json:"week_year"`
		QuarterNumber int `json:"quarter_number"`
		N             int `json:"n"`
		ISOWeekday    int `json:"iso_weekday"`
		Day           int `json:"day"`
	} `json:"recur_quarter"`
	RecurYear []struct {
		WeekYear   int `json:"week_year"`
		N          int `json:"n"`
		ISOWeekday int `json:"iso_weekday"`
		Day        int `json:"day"`
	} `json:"recur_year"`
	Units []struct {
		Name   string `json:"name"`
		Symbol string `json:"symbol"`
		Ns     string `json:"ns"`
	} `json:"units"`
	DurationUnits   []map[string]string `json:"duration_units"`
	DurationWords   []map[string]string `json:"duration_words"`
	DurationWordsOK []struct {
		Input string `json:"input"`
		Ns    string `json:"ns"`
	} `json:"duration_words_ok"`
	DurationWordsBad []string `json:"duration_words_bad"`
	Moons            []struct {
		WeekYear  int    `json:"week_year"`
		Day       int    `json:"day"`
		Moon      *int   `json:"moon"`
		DayOfMoon *int   `json:"day_of_moon"`
		Words     string `json:"words"`
	} `json:"moons"`
	MoonsBad      []string `json:"moons_bad"`
	SpecVersion   string   `json:"spec_version"`
	NextQuarterly []struct {
		AfterUnixNs string `json:"after_unix_ns"`
		N           int    `json:"n"`
		ISOWeekday  int    `json:"iso_weekday"`
		NextUnixNs  string `json:"next_unix_ns"`
	} `json:"next_quarterly"`
}

func loadVectors(t testing.TB) *vectorFile {
	t.Helper()
	raw, err := os.ReadFile(vectorsPath)
	if errors.Is(err, os.ErrNotExist) && os.Getenv("EMT_REQUIRE_VECTORS") == "" {
		// Run from the module cache (go test earthmetrictime.org/go/emt), where the shared
		// vectors are not part of the module. In the repository the file is always present.
		t.Skipf("%s not found (set EMT_REQUIRE_VECTORS=1 to make this a failure)", vectorsPath)
	}
	if err != nil {
		t.Fatal(err)
	}
	var v vectorFile
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatal(err)
	}
	return &v
}

func bigInt(t testing.TB, s string) *big.Int {
	t.Helper()
	n, ok := new(big.Int).SetString(s, 10)
	if !ok {
		t.Fatalf("bad integer %q", s)
	}
	return n
}

func mustBig(t testing.TB, s string) Instant {
	t.Helper()
	i, err := FromBigUnixNano(bigInt(t, s))
	if err != nil {
		t.Fatalf("FromBigUnixNano(%s): %v", s, err)
	}
	return i
}

func TestVectorsInstants(t *testing.T) {
	v := loadVectors(t)
	if len(v.Instants) != 6576 {
		t.Fatalf("expected 6576 instants, file has %d", len(v.Instants))
	}
	inInt64, viaTime := 0, 0
	for _, r := range v.Instants {
		n := bigInt(t, r.UnixNs)
		i := mustBig(t, r.UnixNs)
		if got := i.BigUnixNano(); got.Cmp(n) != 0 {
			t.Fatalf("%s: BigUnixNano = %s", r.UnixNs, got)
		}
		want := Fields{r.WeekYear, r.Day, bigInt(t, r.NsOfDay).Int64(), r.Weekday, r.Week, r.Quarter, r.LeapWeek, r.LongYear, r.MJDDay}
		if got := i.Fields(); got != want {
			t.Fatalf("%s: Fields = %+v, want %+v", r.UnixNs, got, want)
		}
		single := Fields{i.WeekYear(), i.Day(), i.NsOfDay(), i.Weekday(), i.Week(), i.Quarter(), i.LeapWeek(), i.LongYear(), i.MJDDay()}
		if single != want {
			t.Fatalf("%s: accessors = %+v, want %+v", r.UnixNs, single, want)
		}
		for _, c := range []struct{ name, got, want string }{
			{"date", i.DateString(), r.Date},
			{"stamp3", i.Stamp(3), r.Stamp3},
			{"stamp5", i.Stamp(5), r.Stamp5},
			{"String", i.String(), r.Stamp5},
			{"stamp9", i.Stamp(9), r.Stamp9},
			{"stamp0", i.Stamp(0), r.Date},
			{"restricted3", i.Restricted(3), r.Restricted3},
			{"url3", i.URL(3), r.URL3},
			{"short3", i.Short(3), r.Short3},
			{"time3", i.TimeOfDay(3), r.Time3},
			{"time5", i.TimeOfDay(5), r.Time5},
			{"clock3", i.Clock(3), r.Clock3},
			{"clock5", i.Clock(5), r.Clock5},
			{"mjd0", i.MJD(0), r.MJD0},
			{"mjd3", i.MJD(3), r.MJD3},
			{"mjd5", i.MJD(5), r.MJD5},
		} {
			if c.got != c.want {
				t.Fatalf("%s: %s = %q, want %q", r.UnixNs, c.name, c.got, c.want)
			}
		}

		// Every formatted form that is parseable names an interval containing the instant.
		for _, c := range []struct {
			s     string
			width time.Duration
			url   bool
		}{
			{r.Date, Day, false}, {r.Stamp3, Milliday, false}, {r.Stamp5, Microday * 10, false},
			{r.Stamp9, 86_400, false}, {r.Restricted3, Milliday, false}, {r.URL3, Milliday, true},
			{r.MJD0, Day, false}, {r.MJD3, Milliday, false}, {r.MJD5, Microday * 10, false},
		} {
			p, err := Parse(c.s)
			if c.url {
				if err == nil {
					t.Fatalf("Parse accepted the URL form %q", c.s)
				}
				p, err = ParseURL(c.s)
			}
			if err != nil {
				t.Fatalf("Parse(%q): %v", c.s, err)
			}
			if d := i.Sub(p); d < 0 || d >= c.width {
				t.Fatalf("Parse(%q) is %v before %s; want within [0, %v)", c.s, d, r.UnixNs, c.width)
			}
		}
		if ns, err := ParseTimeOfDay(r.Time5); err != nil || i.NsOfDay()-ns < 0 || i.NsOfDay()-ns >= int64(Microday*10) {
			t.Fatalf("ParseTimeOfDay(%q) = %d, %v", r.Time5, ns, err)
		}

		// Adapters, through the instant.
		got, ok := i.UnixNano()
		if n.IsInt64() != ok || (ok && got != n.Int64()) {
			t.Fatalf("%s: UnixNano = %d, %v", r.UnixNs, got, ok)
		}
		if ok {
			inInt64++
			if FromUnixNano(got) != i {
				t.Fatalf("%s: FromUnixNano round trip", r.UnixNs)
			}
		}
		tm := i.Time()
		if FromTime(tm) != i {
			t.Fatalf("%s: time.Time round trip via %v", r.UnixNs, tm)
		}
		// Go's own ISO week computation is an independent check of the week-year.
		if y, w := tm.ISOWeek(); y != r.WeekYear || w != r.Week+1 || tm.Weekday() != i.GoWeekday() {
			t.Fatalf("%s: time.ISOWeek = %d, %d weekday %v", r.UnixNs, y, w, tm.Weekday())
		}
		viaTime++
	}
	t.Logf("instants: %d of %d rows passed field-for-field, 0 skipped; %d fit int64 nanoseconds; %d cross-checked against time.Time.ISOWeek",
		len(v.Instants), len(v.Instants), inInt64, viaTime)
}

func TestVectorsParse(t *testing.T) {
	v := loadVectors(t)
	for _, c := range v.ParseOK {
		got, err := Parse(c.Input)
		if err != nil || got != mustBig(t, c.UnixNs) {
			t.Errorf("Parse(%q) = %s, %v; want %s", c.Input, got.BigUnixNano(), err, c.UnixNs)
		}
	}
	for _, s := range v.ParseBad {
		if got, err := Parse(s); err == nil {
			t.Errorf("Parse(%q) accepted as %v", s, got)
		} else if !errors.Is(err, ErrSyntax) && !errors.Is(err, ErrRange) {
			t.Errorf("Parse(%q): unexpected error type %v", s, err)
		}
	}
	for _, c := range v.ParseURLOK {
		got, err := ParseURL(c.Input)
		if err != nil || got != mustBig(t, c.UnixNs) {
			t.Errorf("ParseURL(%q) = %v, %v; want %s", c.Input, got, err, c.UnixNs)
		}
	}
	for _, c := range v.TimeOK {
		got, err := ParseTimeOfDay(c.Input)
		if err != nil || got != bigInt(t, c.NsOfDay).Int64() {
			t.Errorf("ParseTimeOfDay(%q) = %d, %v; want %s", c.Input, got, err, c.NsOfDay)
		}
	}
	for _, s := range v.TimeBad {
		if got, err := ParseTimeOfDay(s); err == nil {
			t.Errorf("ParseTimeOfDay(%q) accepted as %d", s, got)
		}
	}
	if len(v.ParseOK) != 29 || len(v.ParseBad) != 41 || len(v.ParseURLOK) != 3 || len(v.TimeOK) != 9 || len(v.TimeBad) != 17 {
		t.Errorf("unexpected case counts: %d %d %d %d %d", len(v.ParseOK), len(v.ParseBad), len(v.ParseURLOK), len(v.TimeOK), len(v.TimeBad))
	}
}

func TestVectorsYears(t *testing.T) {
	v := loadVectors(t)
	if len(v.Years) != 863 || len(v.PlusYears) != 9 {
		t.Fatalf("unexpected case counts: %d years, %d plus_years", len(v.Years), len(v.PlusYears))
	}
	for _, c := range v.Years {
		start, err := YearStart(c.WeekYear)
		if err != nil || start != c.StartUnixDay || YearLength(c.WeekYear) != c.Length || IsLongYear(c.WeekYear) != (c.Length == 371) {
			t.Errorf("week-year %d: start %d length %d, want %d %d", c.WeekYear, start, YearLength(c.WeekYear), c.StartUnixDay, c.Length)
		}
		first, err := Date(c.WeekYear, 0, 0)
		if err != nil || first.UnixDay() != c.StartUnixDay || first.Weekday() != 0 {
			t.Errorf("week-year %d: day 0 is %v, %v", c.WeekYear, first, err)
		}
		last, err := Date(c.WeekYear, c.Length-1, NanosPerDay-1)
		if err != nil || last.WeekYear() != c.WeekYear || last.Day() != c.Length-1 || last.Weekday() != 6 {
			t.Errorf("week-year %d: last day is %v, %v", c.WeekYear, last, err)
		}
		if _, err := Date(c.WeekYear, c.Length, 0); !errors.Is(err, ErrRange) {
			t.Errorf("week-year %d: day %d accepted", c.WeekYear, c.Length)
		}
	}
	for _, c := range v.PlusYears {
		y, d, clamped, err := PlusYears(c.WeekYear, c.Day, c.Years, Clamp)
		if err != nil || y != c.ResultWeekYear || d != c.ResultDay || clamped != c.Clamped {
			t.Errorf("PlusYears(%d, %d, %d) = %d, %d, %v, %v", c.WeekYear, c.Day, c.Years, y, d, clamped, err)
		}
		_, _, _, err = PlusYears(c.WeekYear, c.Day, c.Years, Strict)
		if c.Clamped != errors.Is(err, ErrNoSuchDay) || (!c.Clamped && err != nil) {
			t.Errorf("PlusYears(%d, %d, %d, Strict): %v", c.WeekYear, c.Day, c.Years, err)
		}
		const tod = 46_137_600_000_000
		from, _ := Date(c.WeekYear, c.Day, tod)
		to, err := from.PlusYears(c.Years, Clamp)
		if err != nil || to.WeekYear() != c.ResultWeekYear || to.Day() != c.ResultDay || to.NsOfDay() != tod {
			t.Errorf("Instant.PlusYears(%v, %d) = %v, %v", from, c.Years, to, err)
		}
	}
}

func TestVectorsDurations(t *testing.T) {
	v := loadVectors(t)
	if len(v.Durations) != 9 {
		t.Fatalf("unexpected case count: %d", len(v.Durations))
	}
	for _, c := range v.Durations {
		d := time.Duration(bigInt(t, c["ns"]).Int64())
		for _, f := range []struct {
			key  string
			unit Unit
			prec int
		}{{"d3", Days, 3}, {"d6", Days, 6}, {"md1", Millidays, 1}, {"md0", Millidays, 0}, {"ud0", Microdays, 0}} {
			if got, err := FormatDuration(d, f.unit, f.prec); err != nil || got != c[f.key] {
				t.Errorf("FormatDuration(%d, %s) = %q, %v; want %q", d, f.key, got, err, c[f.key])
			}
		}
	}
}

// The roundtrip section pins the parse rule of SPEC section 3: the earliest nanosecond
// inside the named interval. From 14 digits up that is the original instant.
func TestVectorsRoundtrip(t *testing.T) {
	v := loadVectors(t)
	if len(v.Roundtrip) != 407 {
		t.Fatalf("unexpected case count: %d", len(v.Roundtrip))
	}
	for _, c := range v.Roundtrip {
		i := mustBig(t, c["unix_ns"])
		for _, p := range []struct {
			prec int
			n    string
		}{{12, "12"}, {14, "14"}, {18, "18"}} {
			want := mustBig(t, c["parsed"+p.n])
			if got := i.Stamp(p.prec); got != c["stamp"+p.n] {
				t.Errorf("%s: Stamp(%d) = %q, want %q", c["unix_ns"], p.prec, got, c["stamp"+p.n])
			}
			if got := i.MJD(p.prec); got != c["mjd"+p.n] {
				t.Errorf("%s: MJD(%d) = %q, want %q", c["unix_ns"], p.prec, got, c["mjd"+p.n])
			}
			for _, s := range []string{c["stamp"+p.n], c["mjd"+p.n]} {
				got, err := Parse(s)
				if err != nil || got != want {
					t.Errorf("Parse(%q) = %v, %v; want %s", s, got.BigUnixNano(), err, c["parsed"+p.n])
				}
			}
			if p.prec >= 14 && want != i {
				t.Errorf("%s: vector says %d digits do not round-trip", c["unix_ns"], p.prec)
			}
			if want.Stamp(p.prec) != c["stamp"+p.n] || want.MJD(p.prec) != c["mjd"+p.n] {
				t.Errorf("%s: format(parse(s)) != s at %d digits", c["unix_ns"], p.prec)
			}
		}
		if got := i.TimeOfDay(18); got != c["time18"] {
			t.Errorf("%s: TimeOfDay(18) = %q, want %q", c["unix_ns"], got, c["time18"])
		}
		if ns, err := ParseTimeOfDay(c["time18"]); err != nil || ns != i.NsOfDay() {
			t.Errorf("ParseTimeOfDay(%q) = %d, %v; want %d", c["time18"], ns, err, i.NsOfDay())
		}
		b, _ := i.MarshalText()
		var back Instant
		if err := back.UnmarshalText(b); err != nil || back != i {
			t.Errorf("%s: text round trip gives %v, %v", c["unix_ns"], back.BigUnixNano(), err)
		}
	}
}

func TestVectorsDurationParsing(t *testing.T) {
	v := loadVectors(t)
	if len(v.DurationOK) != 27 || len(v.DurationBad) != 26 {
		t.Fatalf("unexpected case counts: %d ok, %d bad", len(v.DurationOK), len(v.DurationBad))
	}
	fit := 0
	for _, c := range v.DurationOK {
		want := bigInt(t, c.Ns)
		got, err := ParseBigDuration(c.Input)
		if err != nil || got.Cmp(want) != 0 {
			t.Errorf("ParseBigDuration(%q) = %v, %v; want %s", c.Input, got, err, c.Ns)
		}
		d, err := ParseDuration(c.Input)
		if want.IsInt64() {
			fit++
			if err != nil || int64(d) != want.Int64() {
				t.Errorf("ParseDuration(%q) = %d, %v; want %s", c.Input, d, err, c.Ns)
			}
		} else if !errors.Is(err, ErrRange) {
			t.Errorf("ParseDuration(%q) = %d, %v; want ErrRange", c.Input, d, err)
		}
	}
	for _, s := range v.DurationBad {
		if got, err := ParseBigDuration(s); !errors.Is(err, ErrSyntax) {
			t.Errorf("ParseBigDuration(%q) = %v, %v; want ErrSyntax", s, got, err)
		}
		if got, err := ParseDuration(s); !errors.Is(err, ErrSyntax) {
			t.Errorf("ParseDuration(%q) = %v, %v; want ErrSyntax", s, got, err)
		}
	}
	t.Logf("duration_ok: %d of %d pass through ParseBigDuration; %d fit time.Duration and pass through ParseDuration, the other %d return ErrRange there", len(v.DurationOK), len(v.DurationOK), fit, len(v.DurationOK)-fit)
}

func TestVectorsSpoken(t *testing.T) {
	v := loadVectors(t)
	if len(v.Spoken) != 1000 {
		t.Fatalf("unexpected case count: %d", len(v.Spoken))
	}
	for _, c := range v.Spoken {
		if got, err := Spoken(c.Millidays); err != nil || got != c.Text {
			t.Errorf("Spoken(%d) = %q, %v; want %q", c.Millidays, got, err, c.Text)
		}
		i := Instant{20_000, int64(c.Millidays)*(NanosPerDay/1000) + 86_399_999_999}
		if i.Millidays() != c.Millidays || i.Spoken() != c.Text || !strings.HasPrefix(i.TimeOfDay(3), fmt.Sprintf("%03d", c.Millidays)) {
			t.Errorf("Instant.Spoken at %d millidays = %q", c.Millidays, i.Spoken())
		}
	}
	for _, bad := range []int{-1, 1000, math.MaxInt} {
		if _, err := Spoken(bad); !errors.Is(err, ErrRange) {
			t.Errorf("Spoken(%d): %v", bad, err)
		}
	}
}

// The duration_roundtrip section pins the draft-5 rule: parsing a duration returns the
// smallest magnitude inside the interval its digits name.
func TestVectorsDurationRoundtrip(t *testing.T) {
	v := loadVectors(t)
	if len(v.DurationRoundtrip) != 200 {
		t.Fatalf("unexpected case count: %d", len(v.DurationRoundtrip))
	}
	for _, c := range v.DurationRoundtrip {
		ns := time.Duration(bigInt(t, c["ns"]).Int64())
		for _, f := range []struct {
			key  string
			unit Unit
			prec int
		}{{"d18", Days, 18}, {"d14", Days, 14}, {"md15", Millidays, 15}, {"ud12", Microdays, 12}, {"d6", Days, 6}} {
			want := bigInt(t, c["parsed_"+f.key])
			if got, err := FormatDuration(ns, f.unit, f.prec); err != nil || got != c[f.key] {
				t.Errorf("FormatDuration(%d, %s) = %q, %v; want %q", ns, f.key, got, err, c[f.key])
			}
			got, err := ParseDuration(c[f.key])
			if err != nil || int64(got) != want.Int64() {
				t.Errorf("ParseDuration(%q) = %d, %v; want %s", c[f.key], got, err, want)
			}
			if again, _ := FormatDuration(got, f.unit, f.prec); again != c[f.key] && "-"+again != c[f.key] {
				t.Errorf("format(parse(%q)) = %q", c[f.key], again)
			}
			if f.key != "d6" && got != ns {
				t.Errorf("%q does not carry %d exactly", c[f.key], ns)
			}
		}
	}
}

// Draft 6 (SPEC section 3a): labels, every written-out style, and strict reading.
func TestVectorsWords(t *testing.T) {
	v := loadVectors(t)
	if len(v.Words) != 377 {
		t.Fatalf("unexpected case count: %d", len(v.Words))
	}
	styles := 0
	for _, c := range v.Words {
		day := (c.ISOWeek-1)*7 + c.ISOWeekday - 1
		l, err := DayLabels(c.WeekYear, day)
		if err != nil {
			t.Fatalf("DayLabels(%d, %d): %v", c.WeekYear, day, err)
		}
		wantQ, wantWoQ := 0, 0
		if c.QuarterNumber != nil {
			wantQ = *c.QuarterNumber
		}
		if c.WeekOfQuarter != nil {
			wantWoQ = *c.WeekOfQuarter
		}
		want := Labels{ISOWeek: c.ISOWeek, ISOWeekday: c.ISOWeekday, QuarterNumber: wantQ, WeekOfQuarter: wantWoQ,
			WeekdayName: c.WeekdayName, LeapWeek: c.LeapWeek}
		if !c.LeapWeek { // the words rows do not carry the moon fields; the moons section checks them
			want.Moon, want.DayOfMoon = day/28+1, day%28+1
		}
		if l != want || (c.QuarterNumber == nil) != c.LeapWeek || (c.WeekOfQuarter == nil) != c.LeapWeek {
			t.Errorf("DayLabels(%d, %d) = %+v; want %+v", c.WeekYear, day, l, want)
		}
		i, _ := Date(c.WeekYear, day, NanosPerDay-1)
		if i.Labels() != want || i.ISOWeek() != c.ISOWeek || i.ISOWeekday() != c.ISOWeekday {
			t.Errorf("Instant labels of %d@%03d = %+v", c.WeekYear, day, i.Labels())
		}
		if q, ok := i.QuarterNumber(); q != wantQ || ok == c.LeapWeek {
			t.Errorf("QuarterNumber of %d@%03d = %d, %v", c.WeekYear, day, q, ok)
		}
		for _, f := range []struct {
			style Style
			want  string
		}{{StyleDay, c.Day}, {StyleQuarter, c.Quarter}, {StyleSeason, c.Season}, {StyleYear, c.Year},
			{StyleWeek, c.Week}, {StyleDisplay, c.Display}} {
			got, err := Words(c.WeekYear, day, f.style)
			if err != nil || got != f.want {
				t.Errorf("Words(%d, %d, %d) = %q, %v; want %q", c.WeekYear, day, f.style, got, err, f.want)
			}
			if i.Words(f.style) != f.want {
				t.Errorf("Instant.Words(%d) = %q; want %q", f.style, i.Words(f.style), f.want)
			}
			if f.style == StyleDisplay {
				continue // a display line carries no year and is not read back
			}
			y, d, err := ParseWords(f.want)
			if err != nil || y != c.WeekYear || d != day {
				t.Errorf("ParseWords(%q) = %d, %d, %v; want %d, %d", f.want, y, d, err, c.WeekYear, day)
			}
			styles++
		}
		if c.QuarterNumber != nil && *c.QuarterNumber == 4 {
			autumn := strings.Replace(c.Season, " of Fall ", " of Autumn ", 1)
			if y, d, err := ParseWords(autumn); err != nil || y != c.WeekYear || d != day {
				t.Errorf("ParseWords(%q) = %d, %d, %v", autumn, y, d, err)
			}
		}
	}
	t.Logf("words: %d rows, %d written forms read back", len(v.Words), styles)
}

func TestVectorsWordsBad(t *testing.T) {
	v := loadVectors(t)
	if len(v.WordsBad) != 17 {
		t.Fatalf("unexpected case count: %d", len(v.WordsBad))
	}
	for _, s := range v.WordsBad {
		y, d, err := ParseWords(s)
		var pe *ParseError
		if err == nil || !errors.As(err, &pe) || pe.Input != s || (!errors.Is(err, ErrSyntax) && !errors.Is(err, ErrRange)) {
			t.Errorf("ParseWords(%q) = %d, %d, %v; want a *ParseError", s, y, d, err)
		}
	}
}

func TestVectorsRecurQuarter(t *testing.T) {
	v := loadVectors(t)
	if len(v.RecurQuarter) != 60 {
		t.Fatalf("unexpected case count: %d", len(v.RecurQuarter))
	}
	for _, c := range v.RecurQuarter {
		if got, err := NthWeekdayOfQuarter(c.WeekYear, c.QuarterNumber, c.N, c.ISOWeekday); err != nil || got != c.Day {
			t.Errorf("NthWeekdayOfQuarter(%d, %d, %d, %d) = %d, %v; want %d", c.WeekYear, c.QuarterNumber, c.N, c.ISOWeekday, got, err, c.Day)
		}
	}
}

func TestVectorsRecurYear(t *testing.T) {
	v := loadVectors(t)
	if len(v.RecurYear) != 25 {
		t.Fatalf("unexpected case count: %d", len(v.RecurYear))
	}
	for _, c := range v.RecurYear {
		if got, err := NthWeekdayOfYear(c.WeekYear, c.N, c.ISOWeekday); err != nil || got != c.Day {
			t.Errorf("NthWeekdayOfYear(%d, %d, %d) = %d, %v; want %d", c.WeekYear, c.N, c.ISOWeekday, got, err, c.Day)
		}
	}
}

func TestVectorsNextQuarterly(t *testing.T) {
	v := loadVectors(t)
	if len(v.NextQuarterly) != 60 {
		t.Fatalf("unexpected case count: %d", len(v.NextQuarterly))
	}
	for _, c := range v.NextQuarterly {
		after, want := mustBig(t, c.AfterUnixNs), mustBig(t, c.NextUnixNs)
		if got, err := NextQuarterly(after, c.N, c.ISOWeekday); err != nil || got != want {
			t.Errorf("NextQuarterly(%s, %d, %d) = %v, %v; want %v", c.AfterUnixNs, c.N, c.ISOWeekday, got, err, want)
		}
	}
}

// Draft 7 (SPEC section 3b and the moons of section 3a).
func TestVectorsDraft7Version(t *testing.T) {
	if v := loadVectors(t); v.SpecVersion != SpecVersion {
		t.Fatalf("vectors are %q, the library implements %q", v.SpecVersion, SpecVersion)
	}
}

func TestVectorsUnits(t *testing.T) {
	v := loadVectors(t)
	if len(v.Units) != 5 {
		t.Fatalf("unexpected case count: %d", len(v.Units))
	}
	consts := map[string]time.Duration{"DAY": Day, "DECIDAY": Deciday, "CENTIDAY": Centiday, "MILLIDAY": Milliday, "MICRODAY": Microday}
	units := map[string]Unit{"d": Days, "dd": Decidays, "cd": Centidays, "md": Millidays, "ud": Microdays}
	for _, c := range v.Units {
		want := bigInt(t, c.Ns).Int64()
		if int64(consts[c.Name]) != want {
			t.Errorf("%s = %d; want %d", c.Name, consts[c.Name], want)
		}
		per, sym, ok := unitInfo(units[c.Symbol])
		if !ok || per != want || sym != c.Symbol {
			t.Errorf("unit %s: %d %q", c.Symbol, per, sym)
		}
		if d, err := ParseDuration("1" + c.Symbol); err != nil || int64(d) != want {
			t.Errorf("ParseDuration(1%s) = %d, %v", c.Symbol, d, err)
		}
	}
}

func TestVectorsDurationUnits(t *testing.T) {
	v := loadVectors(t)
	if len(v.DurationUnits) != 52 {
		t.Fatalf("unexpected case count: %d", len(v.DurationUnits))
	}
	n := 0
	for _, c := range v.DurationUnits {
		ns := time.Duration(bigInt(t, c["ns"]).Int64())
		for _, f := range []struct {
			key  string
			unit Unit
			prec int
		}{{"dd0", Decidays, 0}, {"dd3", Decidays, 3}, {"dd13", Decidays, 13}, {"cd0", Centidays, 0}, {"cd2", Centidays, 2}, {"cd12", Centidays, 12}} {
			if got, err := FormatDuration(ns, f.unit, f.prec); err != nil || got != c[f.key] {
				t.Errorf("FormatDuration(%d, %s) = %q, %v; want %q", ns, f.key, got, err, c[f.key])
			}
			want := bigInt(t, c["parsed_"+f.key])
			if got, err := ParseBigDuration(c[f.key]); err != nil || got.Cmp(want) != 0 {
				t.Errorf("ParseBigDuration(%q) = %v, %v; want %s", c[f.key], got, err, want)
			}
			n++
		}
	}
	t.Logf("duration_units: %d rows, %d formatted and parsed", len(v.DurationUnits), n)
}

func TestVectorsDurationWords(t *testing.T) {
	v := loadVectors(t)
	if len(v.DurationWords) != 50 {
		t.Fatalf("unexpected case count: %d", len(v.DurationWords))
	}
	units := map[string]Unit{"d": Days, "dd": Decidays, "cd": Centidays, "md": Millidays, "ud": Microdays}
	n := 0
	for _, c := range v.DurationWords {
		ns := time.Duration(bigInt(t, c["ns"]).Int64())
		for key, want := range c {
			if key == "ns" {
				continue
			}
			// Keys are auto_short / auto_formal, or style_unitPRECISION (short_cd2).
			parts := strings.SplitN(key, "_", 2)
			unit, prec, styleName := AutoUnit, 0, parts[1]
			if parts[0] != "auto" {
				styleName = parts[0]
				k := strings.IndexAny(parts[1], "0123456789")
				unit, prec = units[parts[1][:k]], int(smallInt(parts[1][k:]))
			}
			style := DurationShort
			if styleName == "formal" {
				style = DurationFormal
			}
			got, err := DurationWords(ns, unit, style, prec)
			if err != nil || got != want {
				t.Errorf("DurationWords(%d, %s) = %q, %v; want %q", ns, key, got, err, want)
			}
			// What is written reads back to the value that formats identically.
			back, err := ParseDurationWords(want)
			if err != nil {
				t.Errorf("ParseDurationWords(%q): %v", want, err)
			} else if again, _ := DurationWords(back, unit, style, prec); again != want && unit != AutoUnit {
				t.Errorf("DurationWords(ParseDurationWords(%q)) = %q", want, again)
			}
			n++
		}
	}
	t.Logf("duration_words: %d rows, %d forms written and read back", len(v.DurationWords), n)
}

func TestVectorsDurationWordsParsing(t *testing.T) {
	v := loadVectors(t)
	if len(v.DurationWordsOK) != 19 || len(v.DurationWordsBad) != 24 {
		t.Fatalf("unexpected case counts: %d ok, %d bad", len(v.DurationWordsOK), len(v.DurationWordsBad))
	}
	for _, c := range v.DurationWordsOK {
		want := bigInt(t, c.Ns)
		if got, err := ParseBigDurationWords(c.Input); err != nil || got.Cmp(want) != 0 {
			t.Errorf("ParseBigDurationWords(%q) = %v, %v; want %s", c.Input, got, err, want)
		}
		if got, err := ParseDurationWords(c.Input); err != nil || int64(got) != want.Int64() {
			t.Errorf("ParseDurationWords(%q) = %d, %v; want %s", c.Input, got, err, want)
		}
	}
	for _, s := range v.DurationWordsBad {
		var pe *ParseError
		if got, err := ParseDurationWords(s); !errors.Is(err, ErrSyntax) || !errors.As(err, &pe) || pe.Input != s {
			t.Errorf("ParseDurationWords(%q) = %d, %v; want a *ParseError wrapping ErrSyntax", s, got, err)
		}
	}
}

func TestVectorsMoons(t *testing.T) {
	v := loadVectors(t)
	if len(v.Moons) != 377 || len(v.MoonsBad) != 14 {
		t.Fatalf("unexpected case counts: %d moons, %d bad", len(v.Moons), len(v.MoonsBad))
	}
	for _, c := range v.Moons {
		l, err := DayLabels(c.WeekYear, c.Day)
		wantMoon, wantDay := 0, 0
		if c.Moon != nil {
			wantMoon, wantDay = *c.Moon, *c.DayOfMoon
		}
		if err != nil || l.Moon != wantMoon || l.DayOfMoon != wantDay || (c.Moon == nil) != l.LeapWeek {
			t.Errorf("DayLabels(%d, %d) moon = %d, %d, %v; want %v, %v", c.WeekYear, c.Day, l.Moon, l.DayOfMoon, err, c.Moon, c.DayOfMoon)
		}
		if got, err := Words(c.WeekYear, c.Day, StyleMoon); err != nil || got != c.Words {
			t.Errorf("Words(%d, %d, StyleMoon) = %q, %v; want %q", c.WeekYear, c.Day, got, err, c.Words)
		}
		if y, d, err := ParseWords(c.Words); err != nil || y != c.WeekYear || d != c.Day {
			t.Errorf("ParseWords(%q) = %d, %d, %v", c.Words, y, d, err)
		}
	}
	for _, s := range v.MoonsBad {
		if y, d, err := ParseWords(s); err == nil {
			t.Errorf("ParseWords(%q) = %d, %d; want an error", s, y, d)
		}
	}
}
