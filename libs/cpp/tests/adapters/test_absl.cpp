// emt/absl.hpp against Abseil, including absl::FormatTime's ISO week fields as an
// independent check where Abseil's civil calendar formats them.
#include <emt/absl.hpp>

#include "common.hpp"

int main(int argc, char** argv) {
    const auto rows = adapter_test::load(argc, argv);
    long converted = 0, skipped = 0, iso_checked = 0;
    const absl::TimeZone utc = absl::UTCTimeZone();
    for (const auto& r : rows) {
        const absl::Time a = emt::to_absl(r.t);
        CHECK_NOTE(emt::from_absl(a) == r.t, r.unix_ns);  // exact, to the nanosecond
        // Abseil's own arithmetic agrees on the instant.
        CHECK(absl::ToUnixSeconds(a) == r.t.to_time_t());
        if (const auto ns = r.t.unix_ns()) CHECK(absl::ToUnixNanos(a) == *ns);
        // Quarter-nanosecond ticks are floored, also before 1970.
        CHECK(emt::from_absl(a + absl::Nanoseconds(1) / 4) == r.t);
        CHECK(emt::from_absl(a - absl::Nanoseconds(1) / 4) + std::chrono::nanoseconds(1) == r.t ||
              r.t == emt::instant::min());
        // Abseil's civil calendar: weekday always; ISO week-year and week through FormatTime.
        const absl::CivilDay day = absl::ToCivilDay(a, utc);
        const int monday0 = (static_cast<int>(absl::GetWeekday(day)) + 0) % 7;  // absl::Weekday::monday == 0
        CHECK_NOTE(monday0 == r.f.weekday, r.unix_ns);
        if (r.f.week_year >= 1 && r.f.week_year <= 9999) {
            // %G is not zero-padded by Abseil, so compare the three numbers.
            const std::string iso = absl::FormatTime("%G %V %u", a, utc);
            long long g = 0;
            int v = 0, u = 0;
            const bool parsed = std::sscanf(iso.c_str(), "%lld %d %d", &g, &v, &u) == 3;
            CHECK_NOTE(parsed && g == r.f.week_year && v == r.f.week + 1 && u == r.f.weekday + 1, r.unix_ns + " gives " + iso);
            ++iso_checked;
        }
        ++converted;
    }
    const emt::instant t = emt::parse("2026@346.534");
    CHECK(absl::FormatTime(absl::RFC3339_full, emt::to_absl(t), utc) == "2026-12-10T12:48:57.6+00:00");
    CHECK(emt::from_absl(absl::FromUnixSeconds(1'798'761'600)).date() == "2026@368");
    // A time in another zone is the same instant.
    absl::TimeZone tokyo;
    if (absl::LoadTimeZone("Asia/Tokyo", &tokyo)) {
        CHECK(emt::from_absl(absl::FromCivil(absl::CivilSecond(2026, 12, 10, 21, 48, 57), tokyo) + absl::Milliseconds(600)) == t);
    } else {
        std::printf("absl: time zone database not available; the Asia/Tokyo check was not run\n");
    }
    CHECK(adapter_test::throws_range([] { (void)emt::from_absl(absl::InfiniteFuture()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::from_absl(absl::InfinitePast()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::from_absl(emt::to_absl(emt::instant::max()) + absl::Nanoseconds(1)); }));
    CHECK(emt::from_absl(emt::to_absl(emt::instant::max())) == emt::instant::max());
    CHECK(emt::from_absl(emt::to_absl(emt::instant::min())) == emt::instant::min());
    CHECK(emt::from_absl(absl::Minutes(90)) == std::chrono::minutes(90));
    CHECK(emt::to_absl(std::chrono::nanoseconds(emt::millidays(250))) == absl::Hours(6));
    CHECK(adapter_test::throws_range([] { (void)emt::from_absl(absl::InfiniteDuration()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::from_absl(absl::Hours(24) * 200'000); }));
    std::printf("absl: %ld rows also agree with absl::FormatTime %%G %%V %%u (years 1-9999)\n", iso_checked);
    return adapter_test::finish("Abseil absl::Time", converted, skipped, "none: absl::Time covers the whole range");
}
