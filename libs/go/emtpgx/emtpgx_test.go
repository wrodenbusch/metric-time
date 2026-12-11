package emtpgx

import (
	"context"
	"database/sql"
	"encoding/json"
	"fmt"
	"math/big"
	"os"
	"sort"
	"testing"
	"time"

	"earthmetrictime.org/go/emt"
	"github.com/jackc/pgx/v5"
	_ "github.com/jackc/pgx/v5/stdlib"
)

// The tests need a real PostgreSQL: set EMT_TEST_DATABASE_URL (see STATUS.md). Without
// it they are skipped, loudly.
func connect(t *testing.T) (*pgx.Conn, string) {
	url := os.Getenv("EMT_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("EMT_TEST_DATABASE_URL is not set: the PostgreSQL integration tests did NOT run")
	}
	conn, err := pgx.Connect(context.Background(), url)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { conn.Close(context.Background()) })
	return conn, url
}

func vectorInstants(t *testing.T) []emt.Instant {
	raw, err := os.ReadFile("../../../vectors/vectors.json")
	if err != nil {
		t.Fatal(err)
	}
	var v struct {
		Instants []struct {
			UnixNs string `json:"unix_ns"`
		} `json:"instants"`
	}
	if err := json.Unmarshal(raw, &v); err != nil {
		t.Fatal(err)
	}
	out := make([]emt.Instant, 0, len(v.Instants))
	for _, r := range v.Instants {
		n, _ := new(big.Int).SetString(r.UnixNs, 10)
		i, err := emt.FromBigUnixNano(n)
		if err != nil {
			t.Fatal(err)
		}
		out = append(out, i)
	}
	if len(out) != 6576 {
		t.Fatalf("expected 6576 vector instants, got %d", len(out))
	}
	return out
}

// floorMicro is what a PostgreSQL timestamp can hold of an instant.
func floorMicro(i emt.Instant) emt.Instant {
	d, _ := emt.FromUnixDay(i.UnixDay(), i.NsOfDay()/1000*1000)
	return d
}

func TestVectorsThroughPostgres(t *testing.T) {
	conn, _ := connect(t)
	ctx := context.Background()
	if _, err := conn.Exec(ctx, `create temp table emt_rows (n int primary key, tz timestamptz, ts timestamp, ns bigint, stamp text)`); err != nil {
		t.Fatal(err)
	}
	all := vectorInstants(t)
	var stored []emt.Instant
	outOfRange, exact := 0, 0
	// PostgreSQL timestamps start in 4713 BC; the vectors go back to about 5000 BC.
	pgMin := emt.FromTime(mustTime(t, conn, "4713-01-02 00:00:00+00 BC"))
	for n, i := range all {
		if i.Before(pgMin) {
			if _, err := conn.Exec(ctx, `insert into emt_rows (n, tz) values ($1, $2)`, -n-1, Of(i)); err == nil {
				t.Fatalf("PostgreSQL accepted %v, before its documented range", i)
			}
			outOfRange++
			continue
		}
		nano := UnixNano{}
		if _, ok := i.UnixNano(); ok {
			nano = NanoOf(i)
			exact++
		} else if _, err := NanoOf(i).Int64Value(); err == nil {
			t.Fatalf("UnixNano accepted %v, which does not fit int64", i)
		}
		if _, err := conn.Exec(ctx, `insert into emt_rows values ($1, $2, $3, $4, $5)`, n, Of(i), Of(i), nano, i.Stamp(18)); err != nil {
			t.Fatalf("insert %v: %v", i, err)
		}
		stored = append(stored, i)
	}

	rows, err := conn.Query(ctx, `select n, tz, ts, ns, stamp, to_char(tz at time zone 'UTC', 'IYYY IW ID'), tz from emt_rows order by tz, n`)
	if err != nil {
		t.Fatal(err)
	}
	defer rows.Close()
	var inOrder []emt.Instant
	isoChecked := 0
	for rows.Next() {
		var n int
		var tz, ts Timestamptz
		var ns UnixNano
		var stamp, iso string
		var plain emt.Instant // the core type, through sql.Scanner
		if err := rows.Scan(&n, &tz, &ts, &ns, &stamp, &iso, &plain); err != nil {
			t.Fatal(err)
		}
		want := all[n]
		if !tz.Valid || tz.Instant != floorMicro(want) || ts != tz || plain != tz.Instant {
			t.Fatalf("row %d: timestamptz %v, timestamp %v, plain %v; want %v", n, tz.Instant.Stamp(18), ts.Instant.Stamp(18), plain.Stamp(18), floorMicro(want).Stamp(18))
		}
		if _, fits := want.UnixNano(); fits != ns.Valid || (fits && ns.Instant != want) {
			t.Fatalf("row %d: bigint nanoseconds gave %v (valid %v), want %v", n, ns.Instant, ns.Valid, want)
		}
		if back, err := emt.Parse(stamp); err != nil || back != want {
			t.Fatalf("row %d: text stamp %q gave %v, %v", n, stamp, back, err)
		}
		// PostgreSQL's own ISO 8601 week calendar is an independent check (it prints
		// years AD only, so years 1 and later are compared).
		f := want.Fields()
		if f.WeekYear >= 1 {
			if expect := fmt.Sprintf("%04d %02d %d", f.WeekYear, f.Week+1, f.Weekday+1); iso != expect {
				t.Fatalf("row %d (%v): PostgreSQL says ISO %q, EMT fields give %q", n, want, iso, expect)
			}
			isoChecked++
		}
		inOrder = append(inOrder, tz.Instant)
	}
	if err := rows.Err(); err != nil {
		t.Fatal(err)
	}
	if len(inOrder) != len(stored) || !sort.SliceIsSorted(inOrder, func(a, b int) bool { return inOrder[a].Before(inOrder[b]) }) {
		t.Fatalf("read %d rows of %d, or ORDER BY disagrees with Instant ordering", len(inOrder), len(stored))
	}
	t.Logf("PostgreSQL: %d of %d vector instants stored and read back (timestamptz, timestamp, text); %d before 4713 BC rejected by PostgreSQL; %d exact through bigint nanoseconds; %d agree with PostgreSQL's ISO week calendar",
		len(stored), len(all), outOfRange, exact, isoChecked)
	if len(stored)+outOfRange != len(all) || len(stored) < 6000 {
		t.Fatalf("unexpected counts: %d stored, %d out of range", len(stored), outOfRange)
	}
}

func mustTime(t *testing.T, conn *pgx.Conn, literal string) (out time.Time) {
	t.Helper()
	if err := conn.QueryRow(context.Background(), `select $1::timestamptz`, literal).Scan(&out); err != nil {
		t.Fatal(err)
	}
	return out
}

func TestNullInfinityAndComparisons(t *testing.T) {
	conn, _ := connect(t)
	ctx := context.Background()
	var tz Timestamptz
	var ns UnixNano
	if err := conn.QueryRow(ctx, `select null::timestamptz, null::bigint`).Scan(&tz, &ns); err != nil || tz.Valid || ns.Valid {
		t.Fatalf("NULL: %+v %+v %v", tz, ns, err)
	}
	if err := conn.QueryRow(ctx, `select $1::timestamptz is null, $2::bigint is null`, Timestamptz{}, UnixNano{}).Scan(new(bool), new(bool)); err != nil {
		t.Fatal(err)
	}
	if err := conn.QueryRow(ctx, `select 'infinity'::timestamptz`).Scan(&tz); err == nil {
		t.Fatal("infinity was accepted")
	}
	i, _ := emt.Parse("2026@346.534")
	// The instant is the same whatever the session time zone.
	for _, zone := range []string{"UTC", "Asia/Tokyo", "America/Chicago"} {
		if _, err := conn.Exec(ctx, "set time zone '"+zone+"'"); err != nil {
			t.Fatal(err)
		}
		var back Timestamptz
		var text string
		if err := conn.QueryRow(ctx, `select $1::timestamptz, ($1::timestamptz at time zone 'UTC')::text`, Of(i)).Scan(&back, &text); err != nil || back.Instant != i || text != "2026-12-10 12:48:57.6" {
			t.Fatalf("zone %s: %v %q %v", zone, back.Instant, text, err)
		}
	}
	var later bool
	if err := conn.QueryRow(ctx, `select $1::timestamptz > $2::timestamptz`, Of(i.Add(emt.Milliday)), Of(i)).Scan(&later); err != nil || !later {
		t.Fatalf("comparison in SQL: %v %v", later, err)
	}
	// 1 January 2027: PostgreSQL's ISO year agrees that it belongs to 2026.
	var isoYear, year int
	ny, _ := emt.Parse("2026@368")
	if err := conn.QueryRow(ctx, `select extract(isoyear from $1::timestamptz at time zone 'UTC')::int, extract(year from $1::timestamptz at time zone 'UTC')::int`, Of(ny)).Scan(&isoYear, &year); err != nil || isoYear != ny.WeekYear() || year != 2027 {
		t.Fatalf("isoyear %d, year %d, %v", isoYear, year, err)
	}
}

func TestDatabaseSQL(t *testing.T) {
	_, url := connect(t)
	db, err := sql.Open("pgx", url)
	if err != nil {
		t.Fatal(err)
	}
	defer db.Close()
	i, _ := emt.Parse("2026@346.534")
	var back emt.Instant
	var null sql.Null[emt.Instant]
	if err := db.QueryRow(`select $1::timestamptz, null::timestamptz`, i).Scan(&back, &null); err != nil || back != i || null.Valid {
		t.Fatalf("database/sql round trip: %v %+v %v", back, null, err)
	}
}
