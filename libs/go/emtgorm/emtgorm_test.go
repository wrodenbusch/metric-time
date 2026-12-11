package emtgorm

import (
	"os"
	"testing"

	"earthmetrictime.org/go/emt"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
	"gorm.io/gorm/logger"
)

type event struct {
	ID    uint
	Name  string
	At    Instant `gorm:"index"`
	Exact UnixNano
	Seen  *Instant
}

// Needs a real PostgreSQL: set EMT_TEST_DATABASE_URL. Without it the test is skipped, loudly.
func TestGormPostgres(t *testing.T) {
	url := os.Getenv("EMT_TEST_DATABASE_URL")
	if url == "" {
		t.Skip("EMT_TEST_DATABASE_URL is not set: the GORM/PostgreSQL integration test did NOT run")
	}
	db, err := gorm.Open(postgres.Open(url), &gorm.Config{Logger: logger.Default.LogMode(logger.Silent)})
	if err != nil {
		t.Fatal(err)
	}
	_ = db.Migrator().DropTable(&event{})
	if err := db.AutoMigrate(&event{}); err != nil {
		t.Fatal(err)
	}
	defer db.Migrator().DropTable(&event{})

	// The migration chose native column types.
	types := map[string]string{}
	rows, err := db.Raw(`select column_name, data_type from information_schema.columns where table_name = 'events'`).Rows()
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var name, typ string
		rows.Scan(&name, &typ)
		types[name] = typ
	}
	rows.Close()
	if types["at"] != "timestamp with time zone" || types["exact"] != "bigint" || types["seen"] != "timestamp with time zone" {
		t.Fatalf("column types: %v", types)
	}

	base, _ := emt.Parse("2026@346.534000000000000001") // one nanosecond past a microsecond boundary
	seen := Of(base.AddDays(1))
	in := []event{
		{Name: "a", At: Of(base), Exact: NanoOf(base)},
		{Name: "b", At: Of(base.AddDays(30)), Exact: NanoOf(base.AddDays(30)), Seen: &seen},
		{Name: "c", At: Of(base.AddDays(-400)), Exact: NanoOf(base.AddDays(-400))},
	}
	if err := db.Create(&in).Error; err != nil {
		t.Fatal(err)
	}

	var out []event
	if err := db.Order("at").Find(&out).Error; err != nil || len(out) != 3 {
		t.Fatalf("find: %d rows, %v", len(out), err)
	}
	if out[0].Name != "c" || out[1].Name != "a" || out[2].Name != "b" {
		t.Fatalf("ORDER BY at gave %s %s %s", out[0].Name, out[1].Name, out[2].Name)
	}
	a := out[1]
	// The timestamp column keeps microseconds (floored); the bigint column is exact.
	if a.At.Stamp(18) != "2026@346.534000000000000000" || a.Exact.Instant != base || a.Seen != nil {
		t.Fatalf("row a: at %s, exact %s, seen %v", a.At.Stamp(18), a.Exact.Stamp(18), a.Seen)
	}
	if out[2].Seen == nil || out[2].Seen.Instant != seen.Instant || out[2].At.WeekYear() != 2027 {
		t.Fatalf("row b: %+v", out[2])
	}

	// Query by an instant, and by a range.
	var hit event
	if err := db.Where("exact = ?", NanoOf(base)).First(&hit).Error; err != nil || hit.Name != "a" {
		t.Fatalf("where exact: %v %v", hit.Name, err)
	}
	var count int64
	if err := db.Model(&event{}).Where("at > ? AND at < ?", Of(base.AddDays(-1)), Of(base.AddDays(31))).Count(&count).Error; err != nil || count != 2 {
		t.Fatalf("range query: %d %v", count, err)
	}
	// An instant that does not fit int64 nanoseconds is refused, not saturated.
	far, _ := emt.Parse("3000@000")
	if err := db.Create(&event{Name: "far", At: Of(far), Exact: NanoOf(far)}).Error; err == nil {
		t.Fatal("an out-of-range UnixNano was stored")
	}
	if err := db.Create(&event{Name: "far", At: Of(far), Exact: NanoOf(base)}).Error; err != nil {
		t.Fatalf("the timestamp column should hold year 3000: %v", err)
	}
}
