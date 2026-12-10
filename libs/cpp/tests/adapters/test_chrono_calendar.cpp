// emt/chrono_calendar.hpp against the C++20 standard library calendar, including its
// ISO week formatting (%G %V %u) as an independent check.
#include <emt/chrono_calendar.hpp>

#include "common.hpp"

#include <format>

int main(int argc, char** argv) {
    const auto rows = adapter_test::load(argc, argv);
    long converted = 0, skipped = 0;
    for (const auto& r : rows) {
        const std::chrono::year_month_day ymd = emt::to_ymd(r.t);
        CHECK_NOTE(ymd.ok() && emt::from_ymd(ymd, r.f.ns_of_day) == r.t, r.unix_ns);
        CHECK(std::chrono::sys_days(ymd) == emt::to_sys_days(r.t));
        CHECK(std::chrono::weekday(emt::to_sys_days(r.t)) == emt::to_weekday(r.t));
        CHECK(emt::to_weekday(r.t).iso_encoding() == unsigned(r.f.weekday + 1));
        const std::string iso = std::format("{:%G %V %u}", emt::to_sys_days(r.t));
        char expect[64];
        const long long wy = r.f.week_year;
        std::snprintf(expect, sizeof expect, "%s%04lld %02d %d", wy < 0 ? "-" : "", wy < 0 ? -wy : wy, r.f.week + 1,
                      r.f.weekday + 1);
        CHECK_NOTE(iso == expect, r.unix_ns + " gives " + iso);
        ++converted;
    }
    using namespace std::chrono;
    static_assert(emt::from_ymd(year{2027} / 1 / 1).week_year() == 2026);
    static_assert(emt::to_ymd(emt::parse("2026@368")) == year{2027} / January / 1);
    static_assert(emt::to_weekday(emt::parse("2026@346")) == Thursday);
    CHECK(adapter_test::throws_range([] { (void)emt::from_ymd(year{2026} / 2 / 30); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_ymd(emt::instant::max()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_sys_days(emt::instant::min()); }));
    return adapter_test::finish("std::chrono calendar (C++20)", converted, skipped, "none");
}
