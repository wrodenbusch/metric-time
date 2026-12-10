// emt/date.hpp against Howard Hinnant's date library, including its own ISO week
// calendar (iso_week.h) as an independent check.
#include <emt/date.hpp>

#include "common.hpp"

int main(int argc, char** argv) {
    const auto rows = adapter_test::load(argc, argv);
    long converted = 0, skipped = 0;
    for (const auto& r : rows) {
        if (r.f.week_year < -32000 || r.f.week_year > 32000) {
            ++skipped;
            continue;
        }
        const iso_week::year_weeknum_weekday yww = emt::to_iso_week(r.t);
        // The library's ISO week date is the EMT calendar.
        CHECK_NOTE(int(yww.year()) == r.f.week_year && unsigned(yww.weeknum()) == unsigned(r.f.week + 1) &&
                       unsigned(yww.weekday()) == unsigned(r.f.weekday + 1),
                   r.unix_ns);
        CHECK_NOTE(emt::from_iso_week(yww, r.f.ns_of_day) == r.t, r.unix_ns);
        const date::year_month_day ymd = emt::to_date_ymd(r.t);
        CHECK_NOTE(emt::from_date_ymd(ymd, r.f.ns_of_day) == r.t, r.unix_ns);
        CHECK(date::sys_days(ymd) == emt::to_date_sys_days(r.t));
        // date::sys_time is a std::chrono time_point: the core conversions apply directly.
        const date::sys_seconds s = r.t.to_time_point<std::chrono::seconds>();
        CHECK(date::floor<date::days>(s) == emt::to_date_sys_days(r.t));
        CHECK(emt::instant::from_time_point(s).unix_day() == r.t.unix_day());
        ++converted;
    }
    // 1 January 2027: Gregorian year 2027, ISO week-year 2026, week 53.
    const emt::instant ny = emt::from_date_ymd(date::year{2027} / 1 / 1);
    CHECK(ny.date() == "2026@368" && int(emt::to_date_ymd(ny).year()) == 2027);
    CHECK(int(emt::to_iso_week(ny).year()) == 2026 && unsigned(emt::to_iso_week(ny).weeknum()) == 53);
    CHECK(adapter_test::throws_range([] { (void)emt::from_date_ymd(date::year{2026} / 2 / 30); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_date_ymd(emt::instant::max()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_iso_week(emt::instant::min()); }));
    return adapter_test::finish("date (Howard Hinnant)", converted, skipped, "none expected: the vectors lie within its years");
}
