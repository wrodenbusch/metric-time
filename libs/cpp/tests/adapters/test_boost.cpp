// emt/boost.hpp against Boost.DateTime, including its ISO week number as an independent
// check. Boost's calendar covers the years 1400 to 9999.
#include <emt/boost.hpp>

#include "common.hpp"

#include <boost/date_time/posix_time/posix_time.hpp>  // for to_iso_extended_string

int main(int argc, char** argv) {
    const auto rows = adapter_test::load(argc, argv);
    long converted = 0, skipped = 0;
    const std::int64_t per_tick = 1'000'000'000 / boost::posix_time::time_duration::ticks_per_second();
    for (const auto& r : rows) {
        if (r.t.unix_day() < emt::detail::boost_min_day || r.t.unix_day() > emt::detail::boost_max_day) {
            CHECK(adapter_test::throws_range([&] { (void)emt::to_ptime(r.t); }));
            ++skipped;
            continue;
        }
        const boost::posix_time::ptime p = emt::to_ptime(r.t);
        const emt::instant back = emt::from_ptime(p);
        // Floored to Boost's resolution, never later than the instant.
        const auto lost = r.t - back;
        CHECK_NOTE(lost.count() >= 0 && lost.count() < per_tick && back.unix_day() == r.t.unix_day(), r.unix_ns);
        CHECK(emt::to_ptime(back) == p);
        const boost::gregorian::date d = emt::to_boost_date(r.t);
        CHECK(d == p.date() && emt::from_boost_date(d, r.f.ns_of_day) == r.t);
        // Boost's ISO week number and weekday; the ISO year is the Gregorian year of the week's Thursday.
        CHECK_NOTE(d.week_number() == r.f.week + 1, r.unix_ns);
        CHECK(((d.day_of_week().as_number() + 6) % 7) == r.f.weekday);
        const boost::gregorian::date thursday = d + boost::gregorian::date_duration(3 - r.f.weekday);
        CHECK_NOTE(thursday.year() == r.f.week_year, r.unix_ns);
        ++converted;
    }
    const emt::instant t = emt::parse("2026@346.534");
    CHECK(boost::posix_time::to_iso_extended_string(emt::to_ptime(t)) == "2026-12-10T12:48:57.600000" ||
          boost::posix_time::to_iso_extended_string(emt::to_ptime(t)) == "2026-12-10T12:48:57.600000000");
    CHECK(emt::from_boost_date(boost::gregorian::date(2027, 1, 1)).date() == "2026@368");
    CHECK(adapter_test::throws_range([] { (void)emt::from_ptime(boost::posix_time::ptime(boost::posix_time::not_a_date_time)); }));
    CHECK(adapter_test::throws_range([] { (void)emt::from_ptime(boost::posix_time::ptime(boost::posix_time::pos_infin)); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_boost_date(emt::parse("1399@000")); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_ptime(emt::parse("10000@010")); }));
    std::printf("boost: ptime resolution is %lld ns per tick\n", static_cast<long long>(per_tick));
    return adapter_test::finish("Boost.DateTime ptime", converted, skipped, "outside Boost's years 1400-9999; checked to throw");
}
