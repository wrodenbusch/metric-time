// Command emt converts between Unix nanoseconds and Earth Metric Time.
//
//	emt now [-p N] [-form F]             the current stamp
//	emt format [-p N] [-form F] UNIX_NS  format an instant (any size of integer)
//	emt parse STRING                     stamp, restricted or MJD form -> Unix nanoseconds
//	emt time STRING                      a time alone ("534emt") -> nanoseconds of the day
//	emt fields UNIX_NS                   every field, one per line (0-based fields, then the
//	                                     1-based display labels)
//	emt words [-style S] UNIX_NS         the date in words; S is quarter (default), day,
//	                                     season, year, week, moon or display
//	emt readwords TEXT                   a date in words -> week-year and day
//	emt batch                            one tab-separated request per line on stdin
//
// Forms: stamp, date, restricted, url, short, time, clock, mjd.
package main

import (
	"bufio"
	"errors"
	"fmt"
	"math/big"
	"os"
	"strconv"
	"strings"
	"time"

	"earthmetrictime.org/go/emt"
)

var forms = map[string]emt.Form{
	"stamp": emt.FormStamp, "date": emt.FormDate, "restricted": emt.FormRestricted,
	"url": emt.FormURL, "short": emt.FormShort, "time": emt.FormTime,
	"clock": emt.FormClock, "mjd": emt.FormMJD,
}

var styles = map[string]emt.Style{
	"quarter": emt.StyleQuarter, "day": emt.StyleDay, "season": emt.StyleSeason,
	"year": emt.StyleYear, "week": emt.StyleWeek, "display": emt.StyleDisplay, "moon": emt.StyleMoon,
}

var units = map[string]emt.Unit{"d": emt.Days, "dd": emt.Decidays, "cd": emt.Centidays, "md": emt.Millidays,
	"ud": emt.Microdays, "auto": emt.AutoUnit}

var errUsage = errors.New("usage")

func instant(s string) (emt.Instant, error) {
	n, ok := new(big.Int).SetString(s, 10)
	if !ok || strings.HasPrefix(s, "+") {
		return emt.Instant{}, fmt.Errorf("not an integer: %q", s)
	}
	return emt.FromBigUnixNano(n)
}

func format(i emt.Instant, form string, prec int) (string, error) {
	f, ok := forms[form]
	if !ok {
		return "", fmt.Errorf("unknown form %q", form)
	}
	return i.Format(f, prec)
}

func fields(i emt.Instant) emt.Fields { return i.Fields() }

func b2i(b bool) int {
	if b {
		return 1
	}
	return 0
}

// request answers one batch line. The protocol is shared by the Go, Rust and C++
// command-line tools so that they can be tested against each other.
func request(line string) (string, error) {
	p := strings.Split(line, "\t")
	switch {
	case p[0] == "format" && len(p) == 4:
		prec, err := strconv.Atoi(p[2])
		if err != nil {
			return "", err
		}
		i, err := instant(p[3])
		if err != nil {
			return "", err
		}
		return format(i, p[1], prec)
	case p[0] == "parse" && len(p) == 2:
		i, err := emt.Parse(p[1])
		return i.BigUnixNano().String(), err
	case p[0] == "parseurl" && len(p) == 2:
		i, err := emt.ParseURL(p[1])
		return i.BigUnixNano().String(), err
	case p[0] == "time" && len(p) == 2:
		ns, err := emt.ParseTimeOfDay(p[1])
		return strconv.FormatInt(ns, 10), err
	case p[0] == "fields" && len(p) == 2:
		i, err := instant(p[1])
		if err != nil {
			return "", err
		}
		f := fields(i)
		return fmt.Sprintf("%d %d %d %d %d %d %d %d %d", f.WeekYear, f.Day, f.NsOfDay, f.Weekday,
			f.Week, f.Quarter, b2i(f.LeapWeek), b2i(f.LongYear), f.MJDDay), nil
	case p[0] == "duration" && len(p) == 4:
		u, ok := units[p[1]]
		prec, err := strconv.Atoi(p[2])
		ns, err2 := strconv.ParseInt(p[3], 10, 64)
		if !ok || u == emt.AutoUnit || err != nil || err2 != nil {
			return "", errUsage
		}
		return emt.FormatDuration(time.Duration(ns), u, prec)
	case p[0] == "durationwords" && len(p) == 5: // durationwords UNIT|auto short|formal PREC NS
		u, ok := units[p[1]]
		st := map[string]emt.DurationStyle{"short": emt.DurationShort, "formal": emt.DurationFormal}
		style, ok2 := st[p[2]]
		prec, err := strconv.Atoi(p[3])
		ns, err2 := strconv.ParseInt(p[4], 10, 64)
		if !ok || !ok2 || err != nil || err2 != nil {
			return "", errUsage
		}
		return emt.DurationWords(time.Duration(ns), u, style, prec)
	case p[0] == "parsedurationwords" && len(p) == 2:
		d, err := emt.ParseBigDurationWords(p[1])
		if err != nil {
			return "", err
		}
		return d.String(), nil
	case p[0] == "parseduration" && len(p) == 2:
		d, err := emt.ParseDuration(p[1])
		return strconv.FormatInt(int64(d), 10), err
	case p[0] == "spoken" && len(p) == 2:
		n, err := strconv.Atoi(p[1])
		if err != nil {
			return "", err
		}
		return emt.Spoken(n)
	case p[0] == "plusyears" && len(p) == 4:
		i, err := instant(p[1])
		n, err2 := strconv.Atoi(p[2])
		if err != nil || err2 != nil || (p[3] != "clamp" && p[3] != "error") {
			return "", errUsage
		}
		mode := emt.Clamp
		if p[3] == "error" {
			mode = emt.Strict
		}
		r, err := i.PlusYears(n, mode)
		return r.BigUnixNano().String(), err
	case p[0] == "words" && len(p) == 3:
		st, ok := styles[p[1]]
		i, err := instant(p[2])
		if !ok || err != nil {
			return "", errUsage
		}
		return i.Words(st), nil
	case p[0] == "parse_words" && len(p) == 2:
		y, d, err := emt.ParseWords(p[1])
		return fmt.Sprintf("%d %d", y, d), err
	}
	return "", errUsage
}

func run(args []string) error {
	if len(args) == 0 {
		return errUsage
	}
	// Flags are read by hand because the standard flag package would take a negative
	// Unix time for a flag.
	precV, formV, styleV := -1, "stamp", "quarter"
	prec, form := &precV, &formV
	var rest []string
	for k := 1; k < len(args); k++ {
		switch {
		case (args[k] == "-p" || args[k] == "--p") && k+1 < len(args):
			n, err := strconv.Atoi(args[k+1])
			if err != nil || n < 0 {
				return errUsage
			}
			precV = n
			k++
		case (args[k] == "-form" || args[k] == "--form") && k+1 < len(args):
			formV = args[k+1]
			k++
		case (args[k] == "-style" || args[k] == "--style") && k+1 < len(args):
			styleV = args[k+1]
			k++
		default:
			rest = append(rest, args[k])
		}
	}
	if *prec < 0 {
		*prec = 5
		if *form == "time" || *form == "clock" || *form == "short" {
			*prec = 3
		}
	}
	switch {
	case args[0] == "now" && len(rest) == 0:
		s, err := format(emt.Now(), *form, *prec)
		if err != nil {
			return err
		}
		fmt.Println(s)
	case args[0] == "format" && len(rest) == 1:
		i, err := instant(rest[0])
		if err != nil {
			return err
		}
		s, err := format(i, *form, *prec)
		if err != nil {
			return err
		}
		fmt.Println(s)
	case args[0] == "parse" && len(rest) == 1:
		i, err := emt.Parse(rest[0])
		if err != nil {
			return err
		}
		fmt.Println(i.BigUnixNano())
	case args[0] == "time" && len(rest) == 1:
		ns, err := emt.ParseTimeOfDay(rest[0])
		if err != nil {
			return err
		}
		fmt.Println(ns)
	case args[0] == "fields" && len(rest) == 1:
		i, err := instant(rest[0])
		if err != nil {
			return err
		}
		f := fields(i)
		fmt.Printf("week_year=%d\nday=%d\nns_of_day=%d\nweekday=%d\nweek=%d\nquarter=%d\nleap_week=%t\nlong_year=%t\nmjd_day=%d\n",
			f.WeekYear, f.Day, f.NsOfDay, f.Weekday, f.Week, f.Quarter, f.LeapWeek, f.LongYear, f.MJDDay)
		l := i.Labels()
		q, woq := strconv.Itoa(l.QuarterNumber), strconv.Itoa(l.WeekOfQuarter)
		if l.LeapWeek {
			q, woq = "none", "none"
		}
		fmt.Printf("iso_week=%d\niso_weekday=%d\nquarter_number=%s\nweek_of_quarter=%s\nweekday_name=%s\ndisplay=%s\n",
			l.ISOWeek, l.ISOWeekday, q, woq, l.WeekdayName, i.Words(emt.StyleDisplay))
		if l.LeapWeek {
			fmt.Println("moon=none\nday_of_moon=none")
		} else {
			fmt.Printf("moon=%d\nday_of_moon=%d\n", l.Moon, l.DayOfMoon)
		}
	case args[0] == "words" && len(rest) == 1:
		st, ok := styles[styleV]
		if !ok {
			return errUsage
		}
		i, err := instant(rest[0])
		if err != nil {
			return err
		}
		fmt.Println(i.Words(st))
	case args[0] == "readwords" && len(rest) == 1:
		y, d, err := emt.ParseWords(rest[0])
		if err != nil {
			return err
		}
		i, _ := emt.Date(y, d, 0)
		fmt.Printf("week_year=%d\nday=%d\ndate=%s\n", y, d, i.DateString())
	case args[0] == "batch" && len(rest) == 0:
		in := bufio.NewScanner(os.Stdin)
		in.Buffer(make([]byte, 1<<16), 1<<20)
		out := bufio.NewWriter(os.Stdout)
		defer out.Flush()
		for in.Scan() {
			s, err := request(in.Text())
			if err != nil {
				s = "ERR"
			}
			fmt.Fprintln(out, s)
		}
		return in.Err()
	default:
		return errUsage
	}
	return nil
}

func main() {
	if err := run(os.Args[1:]); err != nil {
		if errors.Is(err, errUsage) {
			fmt.Fprintln(os.Stderr, "usage: emt now|format|parse|time|fields|words|readwords|batch  (see 'go doc earthmetrictime.org/go/emt/cmd/emt')")
			os.Exit(2)
		}
		msg := err.Error()
		if !strings.HasPrefix(msg, "emt: ") {
			msg = "emt: " + msg
		}
		fmt.Fprintln(os.Stderr, msg)
		os.Exit(1)
	}
}
