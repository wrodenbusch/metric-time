// Test suite for emt.hpp. Usage: emt_test <path to vectors/vectors.json>
// The shared vectors are read from the repository at run time, never copied.
#include <emt/emt.hpp>

#include "json_min.hpp"

#include <array>
#include <cinttypes>
#include <cstdio>
#include <fstream>
#include <functional>
#include <limits>
#include <random>
#include <sstream>
#include <string>
#include <tuple>
#include <unordered_set>

namespace {

long checks = 0, failures = 0;

void check_at(bool ok, const char* expr, const char* file, int line, const std::string& note = {}) {
    ++checks;
    if (ok) return;
    if (++failures <= 25) std::fprintf(stderr, "FAIL %s:%d: %s %s\n", file, line, expr, note.c_str());
}

#define CHECK(cond) check_at(static_cast<bool>(cond), #cond, __FILE__, __LINE__)
#define CHECK_NOTE(cond, note) check_at(static_cast<bool>(cond), #cond, __FILE__, __LINE__, (note))
#define CHECK_EQ(a, b) check_eq((a), (b), #a " == " #b, __FILE__, __LINE__)

template <class A, class B>
void check_eq(const A& a, const B& b, const char* expr, const char* file, int line) {
    std::ostringstream note;
    if (!(a == b)) note << "(left: " << a << ", right: " << b << ")";
    check_at(a == b, expr, file, line, note.str());
}

/// Whether f() throws emt::error with the given code.
template <class F>
bool throws(emt::errc code, F&& f) {
    try {
        f();
    } catch (const emt::error& e) {
        return e.code() == code;
    }
    return false;
}

using emt::instant;
using ns = std::chrono::nanoseconds;

// ---------- compile-time checks: the core is constexpr ----------

constexpr instant sample = emt::parse("2026@346.534");
static_assert(sample.unix_ns() == 1'796'906'937'600'000'000);
static_assert(sample.week_year() == 2026 && sample.day() == 346 && sample.weekday() == 3);
static_assert(sample.week() == 49 && sample.quarter() == 3 && !sample.leap_week() && sample.long_year());
static_assert(sample.mjd_day() == 61'384 && sample.ns_of_day() == 46'137'600'000'000);
static_assert(emt::parse("mjd61384.534") == sample && emt::parse("2026emt346.534") == sample);
static_assert(emt::parse_url("2026%40346.534") == sample);
static_assert(!emt::try_parse("2025@364") && !emt::try_parse("@346.534") && !emt::try_parse("2026%40346.534"));
static_assert(emt::parse_time("534emt") == 46'137'600'000'000 && !emt::try_parse_time("534"));
static_assert(emt::is_stamp("2026@046.534") && !emt::is_stamp("2026@example.com"));
static_assert(emt::year_length(2026) == 371 && emt::year_length(2025) == 364 && emt::is_long_year(2026));
static_assert(instant::from_unix_ns(-1).ns_of_day() == emt::nanos_per_day - 1);  // floor, not truncation
static_assert(instant::from_unix_ns(-1).unix_day() == -1);
static_assert(instant().week_year() == 1970 && instant().day() == 3);
static_assert((sample + emt::days(25)).week_year() == 2027);
static_assert(sample.plus_years(1).week_year() == 2027 && emt::plus_years(2026, 370, 1).clamped);
static_assert(std::chrono::nanoseconds(emt::millidays(1)).count() == 86'400'000'000);
static_assert(std::chrono::nanoseconds(emt::microdays(1)).count() == 86'400'000);

// ---------- the shared vectors ----------

json_min::value load(const char* path) {
    std::ifstream in(path, std::ios::binary);
    if (!in) throw std::runtime_error(std::string("cannot open ") + path);
    std::stringstream buffer;
    buffer << in.rdbuf();
    return json_min::parse(buffer.str());
}

std::int64_t i64(const std::string& s) { return std::strtoll(s.c_str(), nullptr, 10); }

void test_instants(const json_min::value& v) {
    const auto& rows = v["instants"].array();
    CHECK_EQ(rows.size(), std::size_t{6576});
    long in_int64 = 0, time_t_rows = 0;
    for (const auto& r : rows) {
        const std::string& text = r["unix_ns"].str();
        const instant i = instant::from_unix_ns_string(text);
        CHECK_EQ(i.unix_ns_string(), text);
        const emt::fields want{r["week_year"].integer(), static_cast<int>(r["day"].integer()), i64(r["ns_of_day"].str()),
                               static_cast<int>(r["weekday"].integer()), static_cast<int>(r["week"].integer()),
                               static_cast<int>(r["quarter"].integer()), r["leap_week"].flag(), r["long_year"].flag(),
                               r["mjd_day"].integer()};
        CHECK_NOTE(i.fields() == want, text);
        const emt::fields single{i.week_year(), i.day(), i.ns_of_day(), i.weekday(), i.week(),
                                 i.quarter(), i.leap_week(), i.long_year(), i.mjd_day()};
        CHECK_NOTE(single == want, text);
        CHECK_EQ(i.unix_day(), want.mjd_day - 40'587);

        CHECK_EQ(i.date(), r["date"].str());
        CHECK_EQ(i.stamp(0), r["date"].str());
        CHECK_EQ(i.stamp(3), r["stamp3"].str());
        CHECK_EQ(i.stamp(), r["stamp5"].str());
        CHECK_EQ(i.stamp(9), r["stamp9"].str());
        CHECK_EQ(i.restricted(3), r["restricted3"].str());
        CHECK_EQ(i.url(3), r["url3"].str());
        CHECK_EQ(i.short_stamp(), r["short3"].str());
        CHECK_EQ(i.time(), r["time3"].str());
        CHECK_EQ(i.time(5), r["time5"].str());
        CHECK_EQ(i.clock(), r["clock3"].str());
        CHECK_EQ(i.clock(5), r["clock5"].str());
        CHECK_EQ(i.mjd(0), r["mjd0"].str());
        CHECK_EQ(i.mjd(3), r["mjd3"].str());
        CHECK_EQ(i.mjd(), r["mjd5"].str());

        // Every parseable form names an interval that contains the instant.
        const struct {
            const char* key;
            std::int64_t width;
        } forms[] = {{"date", emt::nanos_per_day}, {"stamp3", emt::nanos_per_day / 1'000},
                     {"stamp5", emt::nanos_per_day / 100'000}, {"stamp9", 86'400},
                     {"restricted3", emt::nanos_per_day / 1'000}, {"mjd0", emt::nanos_per_day},
                     {"mjd3", emt::nanos_per_day / 1'000}, {"mjd5", emt::nanos_per_day / 100'000}};
        for (const auto& f : forms) {
            const auto p = emt::try_parse(r[f.key].str());
            CHECK_NOTE(p.has_value(), r[f.key].str());
            if (!p) continue;
            const std::int64_t diff = (i - *p).count();
            CHECK_NOTE(diff >= 0 && diff < f.width, r[f.key].str());
        }
        CHECK(!emt::try_parse(r["url3"].str()));
        CHECK(emt::try_parse_url(r["url3"].str()) == emt::try_parse(r["stamp3"].str()));
        const auto tod = emt::try_parse_time(r["time5"].str());
        CHECK(tod && *tod <= want.ns_of_day && want.ns_of_day - *tod < emt::nanos_per_day / 100'000);

        // Adapters, through the instant.
        const auto n = i.unix_ns();
        const bool fits = text.size() < 19 || (text[0] == '-' && text.size() < 20) ||
                          std::to_string(i64(text)) == text;  // strtoll saturates when it does not fit
        CHECK_NOTE(n.has_value() == fits, text);
        if (n) {
            ++in_int64;
            CHECK(instant::from_unix_ns(*n) == i);
            CHECK(std::to_string(*n) == text);
            CHECK(instant::from_time_point(i.to_time_point<ns>()) == i);
        }
        // Review S7: where time_t is 32 bits, instants it cannot hold throw instead of wrapping.
        const std::int64_t sec = i.unix_day() * 86'400 + i.ns_of_day() / 1'000'000'000;
        if (sec >= static_cast<std::int64_t>(std::numeric_limits<std::time_t>::min()) &&
            sec <= static_cast<std::int64_t>(std::numeric_limits<std::time_t>::max())) {
            ++time_t_rows;
            const std::timespec ts = i.to_timespec();
            CHECK(instant::from_timespec(ts) == i);
            CHECK(instant::from_time_t(i.to_time_t()) + ns(ts.tv_nsec) == i);
        } else {
            CHECK_NOTE(throws(emt::errc::range, [&] { (void)i.to_time_t(); }), text);
            CHECK_NOTE(throws(emt::errc::range, [&] { (void)i.to_timespec(); }), text);
        }
        const auto seconds = i.to_time_point<std::chrono::seconds>();  // covers the whole range
        CHECK(instant::from_time_point(seconds) + ns(i.ns_of_day() % 1'000'000'000) == i);
#if defined(__cpp_lib_format) && EMT_CPLUSPLUS >= 202002L
        // libstdc++'s own ISO 8601 week calendar (%G, %V, %u) is an independent check.
        const std::string iso = std::format("{:%G %V %u}", std::chrono::floor<std::chrono::days>(seconds));
        // Compared as numbers: standard libraries disagree on how %G pads a negative year
        // (libstdc++ writes -0904, libc++ writes -904).
        long long got_year = 0;
        int got_week = 0, got_weekday = 0;
        CHECK_NOTE(std::sscanf(iso.c_str(), "%lld %d %d", &got_year, &got_week, &got_weekday) == 3, iso);
        CHECK_NOTE(got_year == static_cast<long long>(want.week_year) && got_week == want.week + 1 &&
                       got_weekday == want.weekday + 1, iso);
#endif
    }
    std::printf("instants: %zu of %zu rows checked field-for-field, 0 skipped; %ld fit int64 nanoseconds; "
                "%ld fit this platform's %zu-bit time_t (the rest checked to throw)\n",
                rows.size(), rows.size(), in_int64, time_t_rows, sizeof(std::time_t) * 8);
}

void test_parse(const json_min::value& v) {
    CHECK_EQ(v["parse_ok"].array().size(), std::size_t{29});
    for (const auto& c : v["parse_ok"].array()) {
        const auto p = emt::try_parse(c["input"].str());
        CHECK_NOTE(p && p->unix_ns_string() == c["unix_ns"].str(), c["input"].str());
        CHECK(emt::parse(c["input"].str()).unix_ns_string() == c["unix_ns"].str());
    }
    CHECK_EQ(v["parse_bad"].array().size(), std::size_t{41});
    for (const auto& c : v["parse_bad"].array()) {
        CHECK_NOTE(!emt::try_parse(c.str()), c.str());
        bool threw = false;
        try {
            (void)emt::parse(c.str());
        } catch (const emt::error& e) {
            threw = e.code() == emt::errc::syntax || e.code() == emt::errc::range;
        }
        CHECK_NOTE(threw, c.str());
    }
    CHECK_EQ(v["parse_url_ok"].array().size(), std::size_t{3});
    for (const auto& c : v["parse_url_ok"].array()) {
        const auto p = emt::try_parse_url(c["input"].str());
        CHECK_NOTE(p && p->unix_ns_string() == c["unix_ns"].str(), c["input"].str());
    }
    CHECK_EQ(v["time_ok"].array().size(), std::size_t{9});
    for (const auto& c : v["time_ok"].array()) {
        const auto t = emt::try_parse_time(c["input"].str());
        CHECK_NOTE(t && *t == i64(c["ns_of_day"].str()), c["input"].str());
    }
    CHECK_EQ(v["time_bad"].array().size(), std::size_t{17});
    for (const auto& c : v["time_bad"].array()) {
        CHECK_NOTE(!emt::try_parse_time(c.str()), c.str());
        CHECK(throws(emt::errc::syntax, [&] { (void)emt::parse_time(c.str()); }));
    }
}

void test_years(const json_min::value& v) {
    CHECK_EQ(v["years"].array().size(), std::size_t{863});
    for (const auto& c : v["years"].array()) {
        const std::int64_t y = c["week_year"].integer();
        const int length = static_cast<int>(c["length"].integer());
        CHECK_EQ(emt::year_start(y), c["start_unix_day"].integer());
        CHECK_EQ(emt::year_length(y), length);
        CHECK_EQ(emt::is_long_year(y), length == 371);
        const instant first = instant::from_week_year_day(y, 0);
        CHECK(first.unix_day() == c["start_unix_day"].integer() && first.weekday() == 0);
        const instant last = instant::from_week_year_day(y, length - 1, emt::nanos_per_day - 1);
        CHECK(last.week_year() == y && last.day() == length - 1 && last.weekday() == 6);
        CHECK(throws(emt::errc::range, [&] { (void)instant::from_week_year_day(y, length); }));
    }
    CHECK_EQ(v["plus_years"].array().size(), std::size_t{9});
    for (const auto& c : v["plus_years"].array()) {
        const std::int64_t y = c["week_year"].integer(), n = c["years"].integer();
        const int d = static_cast<int>(c["day"].integer());
        const emt::week_year_day r = emt::plus_years(y, d, n);
        CHECK(r.week_year == c["result_week_year"].integer() && r.day == c["result_day"].integer() &&
              r.clamped == c["clamped"].flag());
        const bool strict_throws =
            throws(emt::errc::no_such_day, [&] { (void)emt::plus_years(y, d, n, emt::overflow::error); });
        CHECK_EQ(strict_throws, c["clamped"].flag());
        const std::int64_t tod = 46'137'600'000'000;
        const instant to = instant::from_week_year_day(y, d, tod).plus_years(n);
        CHECK(to.week_year() == r.week_year && to.day() == r.day && to.ns_of_day() == tod);
    }
}

void test_durations(const json_min::value& v) {
    CHECK_EQ(v["durations"].array().size(), std::size_t{9});
    for (const auto& c : v["durations"].array()) {
        const ns d(i64(c["ns"].str()));
        CHECK_EQ(emt::format_duration(d), c["d3"].str());
        CHECK_EQ(emt::format_duration(d, emt::unit::d, 6), c["d6"].str());
        CHECK_EQ(emt::format_duration(d, emt::unit::md, 1), c["md1"].str());
        CHECK_EQ(emt::format_duration(d, emt::unit::md, 0), c["md0"].str());
        CHECK_EQ(emt::format_duration(d, emt::unit::ud, 0), c["ud0"].str());
    }
    CHECK_EQ(emt::format_duration(std::chrono::minutes(90), emt::unit::d, 4), std::string("0.0625d"));
    CHECK_EQ(emt::format_duration(emt::millidays(62) + emt::microdays(500), emt::unit::md, 1), std::string("62.5md"));
    CHECK_EQ(emt::format_duration(ns::min(), emt::unit::ud, 3), std::string("-106751991167.300ud"));
    CHECK(throws(emt::errc::precision, [] { (void)emt::format_duration(ns(1), emt::unit::d, 19); }));
}

void test_duration_parsing(const json_min::value& v) {
    CHECK_EQ(v["duration_ok"].array().size(), std::size_t{27});
    long passed = 0, beyond = 0;
    for (const auto& c : v["duration_ok"].array()) {
        const std::string& want = c["ns"].str();
        const std::string& input = c["input"].str();
        if (std::to_string(i64(want)) != want) {
            // The expected value does not fit int64 nanoseconds: the only possible answer
            // for std::chrono::nanoseconds is a range error.
            ++beyond;
            CHECK_NOTE(!emt::try_parse_duration(input), input);
            CHECK_NOTE(throws(emt::errc::range, [&] { (void)emt::parse_duration(input); }), input);
            continue;
        }
        ++passed;
        const auto d = emt::try_parse_duration(input);
        CHECK_NOTE(d && d->count() == i64(want), input);
        CHECK(emt::parse_duration(input).count() == i64(want));
    }
    CHECK_EQ(v["duration_bad"].array().size(), std::size_t{26});
    for (const auto& c : v["duration_bad"].array()) {
        CHECK_NOTE(!emt::try_parse_duration(c.str()), c.str());
        CHECK_NOTE(throws(emt::errc::syntax, [&] { (void)emt::parse_duration(c.str()); }), c.str());
    }
    // The edges of int64 nanoseconds (expected values from the reference).
    CHECK(emt::parse_duration("106751.991167300645914351d").count() == INT64_MAX);
    CHECK(emt::parse_duration("-106751.991167300645914351d").count() == -INT64_MAX);
    CHECK(emt::parse_duration("106751991167.30064ud").count() == INT64_MAX - 511);
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration("106752d"); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration("106751.991167300646d"); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration("-106751.991167300646d"); }));
    CHECK(emt::parse_duration("-106751.991167300645929d") == ns::min());  // exactly -2^63 ns
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration("106751.991167300645929d"); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration("99999999999999999999999999999999ud"); }));
    static_assert(emt::parse_duration("62.5md") == std::chrono::minutes(90));
    std::printf("duration_ok: %ld of 27 rows pass; %ld SKIPPED as unrepresentable in int64 nanoseconds "
                "(checked to be a range error)\n", passed, beyond);
}

void test_spoken(const json_min::value& v) {
    CHECK_EQ(v["spoken"].array().size(), std::size_t{1000});
    for (const auto& c : v["spoken"].array()) {
        const int md = static_cast<int>(c["millidays"].integer());
        CHECK_EQ(emt::spoken(md), c["text"].str());
        const instant i = instant::from_unix_day(20'000, md * (emt::nanos_per_day / 1'000) + 86'399'999'999);
        CHECK_EQ(i.milliday(), md);
        CHECK_EQ(i.spoken(), c["text"].str());
    }
    CHECK(throws(emt::errc::range, [] { (void)emt::spoken(-1); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::spoken(1000); }));
}

/// The duration_roundtrip section pins the draft-5 rule: parsing a duration returns the
/// smallest magnitude inside the interval its digits name.
void test_duration_roundtrip(const json_min::value& v) {
    CHECK_EQ(v["duration_roundtrip"].array().size(), std::size_t{200});
    const struct {
        const char* key;
        emt::unit u;
        int p;
    } forms[] = {{"d18", emt::unit::d, 18}, {"d14", emt::unit::d, 14}, {"md15", emt::unit::md, 15},
                 {"ud12", emt::unit::ud, 12}, {"d6", emt::unit::d, 6}};
    for (const auto& c : v["duration_roundtrip"].array()) {
        const ns d(i64(c["ns"].str()));
        for (const auto& f : forms) {
            const std::string& text = c[f.key].str();
            const ns want(i64(c[std::string("parsed_") + f.key].str()));
            CHECK_EQ(emt::format_duration(d, f.u, f.p), text);
            const auto back = emt::try_parse_duration(text);
            CHECK_NOTE(back && *back == want, text);
            const std::string again = emt::format_duration(want, f.u, f.p);
            CHECK_NOTE(again == text || "-" + again == text, text);
            if (std::string(f.key) != "d6") CHECK_NOTE(want == d, text);
        }
    }
}

/// The roundtrip section pins the parse rule of SPEC section 3: the earliest nanosecond
/// inside the named interval. From 14 digits up that is the original instant.
void test_roundtrip(const json_min::value& v) {
    CHECK_EQ(v["roundtrip"].array().size(), std::size_t{407});
    for (const auto& c : v["roundtrip"].array()) {
        const instant i = instant::from_unix_ns_string(c["unix_ns"].str());
        for (int p : {12, 14, 18}) {
            const std::string n = std::to_string(p);
            const instant want = instant::from_unix_ns_string(c["parsed" + n].str());
            const std::string& stamp = c["stamp" + n].str();
            const std::string& mjd = c["mjd" + n].str();
            CHECK_EQ(i.stamp(p), stamp);
            CHECK_EQ(i.mjd(p), mjd);
            CHECK_NOTE(emt::try_parse(stamp) == std::optional<instant>(want), stamp);
            CHECK_NOTE(emt::try_parse(mjd) == std::optional<instant>(want), mjd);
            CHECK_EQ(want.stamp(p), stamp);
            CHECK_EQ(want.mjd(p), mjd);
            CHECK_NOTE(p < 14 || want == i, stamp);
        }
        CHECK_EQ(i.time(18), c["time18"].str());
        CHECK_NOTE(emt::try_parse_time(c["time18"].str()) == std::optional<std::int64_t>(i.ns_of_day()),
                   c["time18"].str());
    }
}

// ---------- properties against the reference formulas in 128-bit arithmetic ----------

#ifdef __SIZEOF_INT128__
__extension__ typedef unsigned __int128 u128;

std::string digits(u128 v, int width) {
    std::string s;
    do {
        s.insert(s.begin(), static_cast<char>('0' + static_cast<int>(v % 10)));
        v /= 10;
    } while (v != 0);
    while (static_cast<int>(s.size()) < width) s.insert(s.begin(), '0');
    return s;
}

u128 pow10(int n) {
    u128 p = 1;
    while (n-- > 0) p *= 10;
    return p;
}

__extension__ typedef __int128 i128;

i128 floor_div128(i128 a, i128 b) { return a / b - ((a % b != 0 && ((a < 0) != (b < 0))) ? 1 : 0); }

/// instant + d and instant - d for random counts of one duration type, against exact
/// 128-bit arithmetic: the result is t + floor(d in ns), or errc::range outside the EMT range.
template <class Duration>
void check_shifts(std::mt19937_64& rng, const char* name) {
    using rep = typename Duration::rep;
    using period = typename Duration::period;
    const i128 lo = static_cast<i128>(instant::min().unix_day()) * emt::nanos_per_day;
    const i128 hi = static_cast<i128>(instant::max().unix_day() + 1) * emt::nanos_per_day - 1;
    long failures_before = failures;
    for (int k = 0; k < 20'000; ++k) {
        rep c{};
        const std::uint64_t raw = rng();
        switch (k % 4) {
        case 0: c = static_cast<rep>(raw); break;                                 // anything
        case 1: c = static_cast<rep>(static_cast<std::int64_t>(raw % 2'000'001) - 1'000'000); break;  // small
        case 2: c = static_cast<rep>(static_cast<std::int64_t>(raw >> (raw % 64))); break;  // every magnitude
        default: c = (raw & 1) ? std::numeric_limits<rep>::max() : std::numeric_limits<rep>::min(); break;
        }
        const Duration d(c);
        const instant t = instant::from_unix_day(
            static_cast<std::int64_t>(rng() % 2'000'000) - 1'000'000 + ((k % 7 == 0) ? 365'000'000 : 0),
            static_cast<std::int64_t>(rng() % static_cast<std::uint64_t>(emt::nanos_per_day)));
        const i128 base = static_cast<i128>(t.unix_day()) * emt::nanos_per_day + t.ns_of_day();
        const i128 delta = floor_div128(static_cast<i128>(c) * period::num * 1'000'000'000, period::den);
        for (int sub = 0; sub < 2; ++sub) {
            // t - d is t + (-d) with -d floored, i.e. minus the ceiling of d.
            const i128 want = sub == 0 ? base + delta
                                       : base - (-floor_div128(-static_cast<i128>(c) * period::num * 1'000'000'000, period::den));
            if (want < lo || want > hi) {
                CHECK_NOTE(throws(emt::errc::range, [&] { (void)(sub == 0 ? t + d : t - d); }), name);
            } else {
                instant got;
                try {
                    got = sub == 0 ? t + d : t - d;
                } catch (const emt::error&) {
                    std::fprintf(stderr, "%s: count %lld sub %d threw\n", name, static_cast<long long>(c), sub);
                }
                const i128 got_ns = static_cast<i128>(got.unix_day()) * emt::nanos_per_day + got.ns_of_day();
                CHECK_NOTE(got_ns == want, name);
            }
        }
        if (failures - failures_before > 5) break;
    }
}

void test_shift_properties() {
    std::mt19937_64 rng(9);
    check_shifts<std::chrono::nanoseconds>(rng, "nanoseconds");
    check_shifts<std::chrono::microseconds>(rng, "microseconds");
    check_shifts<std::chrono::seconds>(rng, "seconds");
    check_shifts<std::chrono::hours>(rng, "hours");
    check_shifts<emt::days>(rng, "days");
    check_shifts<emt::weeks>(rng, "weeks");
    check_shifts<emt::millidays>(rng, "millidays");
    check_shifts<emt::microdays>(rng, "microdays");
    check_shifts<std::chrono::duration<std::int64_t, std::ratio<31'556'952>>>(rng, "Gregorian years");
    check_shifts<std::chrono::duration<std::int64_t, std::ratio<100'000>>>(rng, "100000 s");
    check_shifts<std::chrono::duration<std::int64_t, std::ratio<1, 3'000'000'000>>>(rng, "third-nanoseconds");
    check_shifts<std::chrono::duration<std::int64_t, std::pico>>(rng, "picoseconds");
    check_shifts<std::chrono::duration<std::int32_t, std::ratio<86'400>>>(rng, "int32 days");
    check_shifts<std::chrono::duration<std::int16_t, std::ratio<3'600>>>(rng, "int16 hours");
    check_shifts<std::chrono::duration<std::uint64_t, std::nano>>(rng, "uint64 nanoseconds");
    check_shifts<std::chrono::duration<std::uint32_t, std::ratio<604'800>>>(rng, "uint32 weeks");
    std::printf("shift properties: instant +/- 16 duration types x 20000 random counts against 128-bit arithmetic\n");
}

void test_properties() {
    std::mt19937_64 rng(20261210);
    const auto below = [&](std::int64_t n) {
        return static_cast<std::int64_t>(rng() % static_cast<std::uint64_t>(n));
    };
    const std::int64_t first = instant::min().unix_day(), last = instant::max().unix_day();
    const u128 day = static_cast<u128>(emt::nanos_per_day);
    const long n = 200'000;
    for (long k = 0; k < n; ++k) {
        std::int64_t unix_day = 0, tod = 0;
        switch (rng() % 4) {
        case 0: unix_day = 20'000 + below(2'000); break;
        case 1: unix_day = -2'600'000 + below(9'200'000); break;
        case 2: unix_day = (rng() % 2 ? 0 : -emt::mjd_unix_epoch) + below(7) - 3; break;
        default: unix_day = first + below(last - first + 1); break;
        }
        switch (rng() % 5) {
        case 0: tod = 0; break;
        case 1: tod = emt::nanos_per_day - 1 - below(3); break;
        case 2: tod = below(86'400) * 1'000'000'000; break;
        default: tod = below(emt::nanos_per_day); break;
        }
        const instant i = instant::from_unix_day(unix_day, tod);
        const int p = static_cast<int>(rng() % 19);
        const emt::fields f = i.fields();

        // Stamp: the reference's truncated fraction digits.
        const std::string frac = p ? digits(static_cast<u128>(tod) * pow10(p) / day, p) : "";
        std::string want = (f.week_year < 0 ? "-" : "") +
                           digits(static_cast<u128>(f.week_year < 0 ? -f.week_year : f.week_year), 4) + "@" +
                           digits(static_cast<u128>(f.day), 3);
        if (p) want += "." + frac;
        const std::string stamp = i.stamp(p);
        CHECK_EQ(stamp, want);
        CHECK(instant::from_unix_ns_string(i.unix_ns_string()) == i);
        CHECK(instant::from_week_year_day(f.week_year, f.day, f.ns_of_day) == i);

        // MJD: the reference formula, floor((ns + epoch) * 10^p / day), done on the magnitude.
        const std::int64_t m = f.mjd_day;
        std::string mjd_want = "mjd";
        if (m >= 0) {
            mjd_want += digits(static_cast<u128>(m), 1) + (p ? "." + frac : "");
        } else {
            // units = m * 10^p + F is negative; its magnitude is |m| * 10^p - F.
            const u128 mag = static_cast<u128>(-m) * pow10(p) - static_cast<u128>(tod) * pow10(p) / day;
            mjd_want += "-" + digits(mag / pow10(p), 1) + (p ? "." + digits(mag % pow10(p), p) : "");
        }
        const std::string mjd = i.mjd(p);
        CHECK_EQ(mjd, mjd_want);

        // parse(format(t, p)) <= t < parse(format(t, p)) + 10^-p day; equality from 14
        // digits up; and format(parse(s), p) == s.
        for (const std::string& text : {stamp, i.restricted(p), mjd}) {
            const auto back = emt::try_parse(text);
            CHECK_NOTE(back.has_value(), text);
            if (!back) continue;
            CHECK_NOTE(*back <= i, text);
            const bool near = emt::days_between(i, *back).count() <= 1;
            CHECK_NOTE(near, text);
            if (!near) continue;
            const u128 diff = static_cast<u128>((i - *back).count());
            CHECK_NOTE(diff * pow10(p) < day, text);
            CHECK_NOTE(p < 14 || diff == 0, text);
            const emt::form shape = text[0] == 'm' ? emt::form::mjd
                                : text.find('@') == std::string::npos ? emt::form::restricted : emt::form::stamp;
            CHECK_EQ(back->format(shape, p), text);
        }
        CHECK(emt::try_parse_url(i.url(p)) == emt::try_parse(stamp));
        CHECK(emt::is_stamp(stamp) && !emt::is_stamp(i.restricted(p)) && !emt::is_stamp(i.short_stamp(p)));
        if (p >= 3) {
            const std::string t = frac.substr(0, 3) + (p > 3 ? "." + frac.substr(3) : "") + "emt";
            CHECK_EQ(i.time(p), t);
            const auto back = emt::try_parse_time(t);
            CHECK(back && *back <= tod && (p < 14 || *back == tod));
        }
        if (p >= 1) {
            CHECK_EQ(i.clock(p), "." + frac);
            CHECK_EQ(i.short_stamp(p), want.substr(want.find('@')));
        }

        // Durations: |ns| * scale * 10^q / day, truncated toward zero.
        const std::int64_t dur = k < 4 ? std::int64_t{k == 0 ? INT64_MIN : k == 1 ? INT64_MAX : k == 2 ? -1 : 0}
                                       : static_cast<std::int64_t>(rng());
        const int q = static_cast<int>(rng() % 13);  // keeps the 128-bit oracle from overflowing
        const u128 a = dur < 0 ? static_cast<u128>(std::uint64_t{0} - static_cast<std::uint64_t>(dur))
                               : static_cast<u128>(dur);
        const struct {
            emt::unit u;
            u128 scale;
            const char* suffix;
        } units[] = {{emt::unit::d, 1, "d"}, {emt::unit::dd, 10, "dd"}, {emt::unit::cd, 100, "cd"}, {emt::unit::md, 1'000, "md"}, {emt::unit::ud, 1'000'000, "ud"}};
        for (const auto& u : units) {
            const u128 value = a * u.scale * pow10(q) / day;
            std::string dw = (dur < 0 && value != 0 ? "-" : "") + digits(value / pow10(q), 1);
            if (q) dw += "." + digits(value % pow10(q), q);
            CHECK_EQ(emt::format_duration(ns(dur), u.u, q), dw + u.suffix);
            // Parsing is the reference's rule: the smallest whole nanosecond inside
            // [value, value + 1) * day / (scale * 10^q), else the floor of its start.
            const auto back = emt::try_parse_duration(dw + u.suffix);
            const u128 scale = u.scale * pow10(q);
            const u128 start = value * day;
            u128 mag = start / scale;
            if (start % scale != 0 && (mag + 1) * scale < start + day) mag += 1;
            const u128 got = back ? static_cast<u128>(back->count() < 0 ? std::uint64_t{0} - static_cast<std::uint64_t>(back->count())
                                                                         : static_cast<std::uint64_t>(back->count()))
                                  : 0;
            CHECK_NOTE(back && got == mag && got <= a && (back->count() == 0 || (back->count() < 0) == (dur < 0)),
                       dw + u.suffix);
            if (back) {
                const std::string again = emt::format_duration(*back, u.u, q);
                CHECK_NOTE(again == dw + u.suffix || "-" + again == dw + u.suffix, dw + u.suffix);
            }
        }
    }
    std::printf("properties: %ld random instants checked against 128-bit reference formulas\n", n);
}
#else
void test_properties() { std::printf("properties: SKIPPED (no 128-bit integer type on this compiler)\n"); }
void test_shift_properties() { std::printf("shift properties: SKIPPED (no 128-bit integer type)\n"); }
#endif


// ---------- draft 6: labels, dates in words, recurrences (SPEC section 3a) ----------

static_assert(sample.iso_week() == 50 && sample.iso_weekday() == 4 && *sample.quarter_number() == 4 &&
              *sample.week_of_quarter() == 11 && sample.weekday_name() == "Thursday");
static_assert(emt::parse_words("the 11th Thursday of Q4 2026") == emt::calendar_day{2026, 346});
static_assert(!emt::try_parse_words("the 11st Thursday of Q4 2026"));
static_assert(emt::nth_weekday_of_quarter(2026, 2, 1, 4) == 94 && emt::nth_weekday_of_year(2026, -1, 7) == 370);
static_assert(emt::next_quarterly(sample, 3, 1) == emt::parse("2027@014"));

const emt::words_style all_styles[] = {emt::words_style::day, emt::words_style::quarter, emt::words_style::season,
                                       emt::words_style::year, emt::words_style::week, emt::words_style::display};
const char* const style_keys[] = {"day", "quarter", "season", "year", "week", "display"};

std::optional<int> optional_int(const json_min::value& v) {
    if (v.type == json_min::value::kind::null) return std::nullopt;
    return static_cast<int>(v.integer());
}

void test_words(const json_min::value& v) {
    const auto& rows = v["words"].array();
    CHECK_EQ(rows.size(), std::size_t{377});
    for (const auto& r : rows) {
        const std::string& day_text = r["day"].str();
        const std::optional<emt::calendar_day> cd = emt::try_parse_words(day_text);
        CHECK_NOTE(cd && cd->week_year == r["week_year"].integer(), day_text);
        if (!cd) continue;
        const emt::labels want{static_cast<int>(r["iso_week"].integer()), static_cast<int>(r["iso_weekday"].integer()),
                               optional_int(r["quarter_number"]), optional_int(r["week_of_quarter"]),
                               r["weekday_name"].str(), r["leap_week"].flag(),
                               // the words rows carry no moon fields; the moons section checks them
                               emt::labels_of(cd->week_year, cd->day).moon,
                               emt::labels_of(cd->week_year, cd->day).day_of_moon};
        CHECK_NOTE(emt::labels_of(cd->week_year, cd->day) == want, day_text);
        const instant i = instant::from_week_year_day(cd->week_year, cd->day, 12'345);
        CHECK_NOTE(i.labels() == want, day_text);
        CHECK_NOTE(i.iso_week() == want.iso_week && i.iso_weekday() == want.iso_weekday &&
                       i.quarter_number() == want.quarter_number && i.week_of_quarter() == want.week_of_quarter &&
                       i.weekday_name() == want.weekday_name && i.leap_week() == want.leap_week,
                   day_text);
        for (int k = 0; k < 6; ++k) {
            const std::string& text = r[style_keys[k]].str();
            CHECK_EQ(emt::words(cd->week_year, cd->day, all_styles[k]), text);
            CHECK_EQ(i.words(all_styles[k]), text);
            if (all_styles[k] != emt::words_style::display) CHECK_NOTE(emt::try_parse_words(text) == cd, text);
        }
    }
    const auto& bad = v["words_bad"].array();
    CHECK_EQ(bad.size(), std::size_t{17});
    for (const auto& b : bad) {
        CHECK_NOTE(!emt::try_parse_words(b.str()), b.str());
        bool threw = false;
        try {
            (void)emt::parse_words(b.str());
        } catch (const emt::error&) {
            threw = true;
        }
        CHECK_NOTE(threw, b.str());
    }

    // Every day of a short and a long year, and of the far ends, round-trips in every style.
    for (std::int64_t y : {std::int64_t{2025}, std::int64_t{2026}, std::int64_t{-1}, std::int64_t{0},
                           std::int64_t{12345}, emt::min_week_year, emt::max_week_year}) {
        for (int d = 0; d < emt::year_length(y); ++d) {
            for (int k = 0; k < 5; ++k) {
                const std::string text = emt::words(y, d, all_styles[k]);
                CHECK_NOTE((emt::try_parse_words(text) == emt::calendar_day{y, d}), text);
            }
            const std::string moon_text = emt::words(y, d, emt::words_style::moon);
            CHECK_NOTE((emt::try_parse_words(moon_text) == emt::calendar_day{y, d}), moon_text);
        }
    }
    CHECK_EQ(emt::words(-1, 0, emt::words_style::day), std::string("-0001 day 000"));
    CHECK_EQ(emt::words(2026, 368), std::string("leap Friday 2026"));
    CHECK_EQ(emt::words(2026, 368, emt::words_style::display), std::string("Friday \xC2\xB7 leap week"));
    CHECK_EQ(emt::words(2026, 94, emt::words_style::season), std::string("the 1st Thursday of Spring 2026"));
    CHECK(emt::parse_words("the 11th Thursday of Autumn 2026") == (emt::calendar_day{2026, 346}));
    CHECK(emt::parse_words("the 11th Thursday of Fall 2026") == (emt::calendar_day{2026, 346}));
    CHECK(throws(emt::errc::range, [] { (void)emt::words(2025, 364); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::words(2026, -1); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::labels_of(emt::max_week_year + 1, 0); }));

    // Ordinals: 1st 2nd 3rd 4th ... 11th 12th 13th ... 21st 22nd 23rd ... 111th.
    const struct { int n; const char* text; } ordinals[] = {{0, "0th"}, {1, "1st"}, {2, "2nd"}, {3, "3rd"}, {4, "4th"},
        {10, "10th"}, {11, "11th"}, {12, "12th"}, {13, "13th"}, {20, "20th"}, {21, "21st"}, {22, "22nd"}, {23, "23rd"},
        {53, "53rd"}, {101, "101st"}, {111, "111th"}, {112, "112th"}};
    for (const auto& o : ordinals) CHECK_EQ(emt::ordinal(o.n), std::string(o.text));
    CHECK(throws(emt::errc::range, [] { (void)emt::ordinal(-1); }));

    // More strings that must be rejected, with the error kind where it is meaningful.
    for (const char* s : {"", "the", "the 1st", "the 1st Monday", "the 1st Monday of", "the 1st Monday of Q1",
                          "the 1st Monday of Q1 ", "the 1st Monday of Q 2026", "the 1st Monday of Q12026",
                          "the 1st Monday of q1 2026", "the 1st  Monday of Q1 2026", "the 01st Monday of Q1 2026",
                          "the 1th Monday of Q1 2026", "the 2st Monday of Q1 2026", "the 3nd Monday of Q1 2026",
                          "the 12nd Monday of 2026", "the 13rd Monday of 2026", "the 100th Monday of 2026",
                          "the 1ST Monday of Q1 2026", "the 1st Monday of Winter2026", "the 1st Monday of +2026",
                          "the 1st Monday of 026", " the 1st Monday of Q1 2026", "the 1st Monday of Q1 2026\n",
                          "Monday of week 1 2026", "Monday of week 01, 2026", "Monday of week 100, 2026",
                          "Monday of week 1,2026", "monday of week 1, 2026", "Leap Monday 2026", "leap monday 2026",
                          "leap Monday  2026", "2026 day 0460", "2026 Day 046", "2026  day 046", "2026 day -46",
                          "026 day 046", "-0000 day 000", "02026 day 000", "2026@346", "Thursday \xC2\xB7 week 50 \xC2\xB7 Q4"})
        CHECK_NOTE(throws(emt::errc::syntax, [&] { (void)emt::parse_words(s); }), s);
    for (const char* s : {"the 14th Monday of Q1 2026", "the 99th Monday of Spring 2026", "the 53rd Monday of 2025",
                          "Monday of week 54, 2026", "leap Sunday 2025", "2025 day 364", "2026 day 999",
                          "1000000000 day 000", "-1000000000 day 000", "99999999999999999999 day 000"})
        CHECK_NOTE(throws(emt::errc::range, [&] { (void)emt::parse_words(s); }), s);
    CHECK(emt::parse_words("999999999 day 363") == (emt::calendar_day{999'999'999, 363}));
    CHECK(emt::parse_words("-999999999 day 000") == (emt::calendar_day{-999'999'999, 0}));
    std::printf("words: %zu rows x 6 styles written and read back; %zu words_bad rejected\n", rows.size(), bad.size());
}

void test_recurrences(const json_min::value& v) {
    const auto& quarter = v["recur_quarter"].array();
    CHECK_EQ(quarter.size(), std::size_t{60});
    for (const auto& r : quarter)
        CHECK_EQ(emt::nth_weekday_of_quarter(r["week_year"].integer(), static_cast<int>(r["quarter_number"].integer()),
                                             static_cast<int>(r["n"].integer()), static_cast<int>(r["iso_weekday"].integer())),
                 static_cast<int>(r["day"].integer()));
    const auto& year = v["recur_year"].array();
    CHECK_EQ(year.size(), std::size_t{25});
    for (const auto& r : year)
        CHECK_EQ(emt::nth_weekday_of_year(r["week_year"].integer(), static_cast<int>(r["n"].integer()),
                                          static_cast<int>(r["iso_weekday"].integer())),
                 static_cast<int>(r["day"].integer()));
    const auto& next = v["next_quarterly"].array();
    CHECK_EQ(next.size(), std::size_t{60});
    for (const auto& r : next) {
        const instant after = instant::from_unix_ns_string(r["after_unix_ns"].str());
        CHECK_EQ(emt::next_quarterly(after, static_cast<int>(r["n"].integer()), static_cast<int>(r["iso_weekday"].integer()))
                     .unix_ns_string(),
                 r["next_unix_ns"].str());
    }

    // "Every third Monday of the quarter" falls on days 014, 105, 196, 287 in every year.
    for (std::int64_t y = 1990; y < 2100; ++y)
        for (int q = 1; q <= 4; ++q) CHECK_EQ(emt::nth_weekday_of_quarter(y, q, 3, 1), 14 + (q - 1) * 91);
    // The 13th is the last; -13 is the first.
    for (int q = 1; q <= 4; ++q)
        for (int w = 1; w <= 7; ++w) {
            CHECK_EQ(emt::nth_weekday_of_quarter(2026, q, 13, w), emt::nth_weekday_of_quarter(2026, q, -1, w));
            CHECK_EQ(emt::nth_weekday_of_quarter(2026, q, 1, w), emt::nth_weekday_of_quarter(2026, q, -13, w));
        }
    CHECK_EQ(emt::nth_weekday_of_year(2026, 53, 7), 370);
    CHECK_EQ(emt::nth_weekday_of_year(2025, -52, 1), 0);
    CHECK_EQ(emt::nth_weekday_of_year(2026, -53, 1), 0);
    for (auto bad : {std::array<int, 3>{0, 1, 1}, {5, 1, 1}, {1, 0, 1}, {1, 14, 1}, {1, -14, 1}, {1, 1, 0}, {1, 1, 8}})
        CHECK(throws(emt::errc::range, [&] { (void)emt::nth_weekday_of_quarter(2026, bad[0], bad[1], bad[2]); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::nth_weekday_of_quarter(emt::max_week_year + 1, 1, 1, 1); }));
    for (auto bad : {std::array<int, 2>{53, 1}, {-53, 1}, {0, 1}, {1, 0}, {1, 8}})
        CHECK(throws(emt::errc::range, [&] { (void)emt::nth_weekday_of_year(2025, bad[0], bad[1]); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::nth_weekday_of_year(2026, 54, 1); }));
    // Strictly after: from the start of the day itself, the next one is a quarter later.
    const instant third_monday = emt::parse("2026@014");
    CHECK(emt::next_quarterly(third_monday, 3, 1) == emt::parse("2026@105"));
    CHECK(emt::next_quarterly(instant::from_unix_ns(third_monday.unix_ns().value() - 1), 3, 1) == third_monday);
    CHECK(emt::next_quarterly(emt::parse("2026@370.9"), -1, 7) == emt::parse("2027@090"));
    CHECK(throws(emt::errc::range, [] { (void)emt::next_quarterly(emt::parse("2026@000"), 0, 1); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::next_quarterly(instant::max(), 1, 1); }));
    std::printf("recurrences: %zu recur_quarter, %zu recur_year, %zu next_quarterly rows\n", quarter.size(), year.size(),
                next.size());
}


// ---------- draft 7: units, durations in words, moons (SPEC sections 3a, 3b) ----------

static_assert(emt::CENTIDAY == std::chrono::nanoseconds(864'000'000'000) && emt::CENTIDAY == emt::centidays(1));
static_assert(emt::DECIDAY == emt::decidays(1) && emt::DAY == emt::days(1) && emt::MILLIDAY == emt::millidays(1) &&
              emt::MICRODAY == emt::microdays(1));
static_assert(emt::parse_duration("2cd") == 2 * emt::CENTIDAY && emt::parse_duration_words("2 centi") == 2 * emt::CENTIDAY);
static_assert(*sample.moon() == 13 && *sample.day_of_moon() == 11);
static_assert(emt::parse_words("moon 13, day 11, 2026") == emt::calendar_day{2026, 346});

emt::unit unit_of(std::string_view sym) {
    for (const auto& u : emt::units)
        if (u.symbol == sym) return u.unit;
    throw std::runtime_error("unknown unit " + std::string(sym));
}

void test_units(const json_min::value& v) {
    const auto& rows = v["units"].array();
    CHECK_EQ(rows.size(), std::size_t{5});
    for (std::size_t k = 0; k < rows.size() && k < 5; ++k) {
        CHECK_EQ(std::string(emt::units[k].name), rows[k]["name"].str());
        CHECK_EQ(std::string(emt::units[k].symbol), rows[k]["symbol"].str());
        CHECK_EQ(std::to_string(emt::units[k].size.count()), rows[k]["ns"].str());
        CHECK(emt::info(emt::units[k].unit).size == emt::units[k].size);
    }
    CHECK_EQ(emt::DAY.count(), i64(rows[0]["ns"].str()));
    CHECK_EQ(emt::DECIDAY.count(), i64(rows[1]["ns"].str()));
    CHECK_EQ(emt::CENTIDAY.count(), i64(rows[2]["ns"].str()));
    CHECK_EQ(emt::MILLIDAY.count(), i64(rows[3]["ns"].str()));
    CHECK_EQ(emt::MICRODAY.count(), i64(rows[4]["ns"].str()));

    // duration_units: formatting in dd and cd at three precisions, and reading back.
    const auto& du = v["duration_units"].array();
    CHECK_EQ(du.size(), std::size_t{52});
    long cells = 0;
    for (const auto& r : du) {
        const ns d(i64(r["ns"].str()));
        CHECK_EQ(std::to_string(d.count()), r["ns"].str());
        for (const auto& [key, u, p] : {std::tuple<const char*, emt::unit, int>{"dd0", emt::unit::dd, 0},
                                        {"dd3", emt::unit::dd, 3}, {"dd13", emt::unit::dd, 13},
                                        {"cd0", emt::unit::cd, 0}, {"cd2", emt::unit::cd, 2}, {"cd12", emt::unit::cd, 12}}) {
            const std::string& text = r[key].str();
            CHECK_EQ(emt::format_duration(d, u, p), text);
            CHECK_NOTE(emt::parse_duration(text).count() == i64(r[std::string("parsed_") + key].str()), text);
            ++cells;
        }
    }
    std::printf("units: 5 constants; duration_units: %zu rows x 6 formats written and read back (%ld)\n", du.size(), cells);
}

void test_duration_words(const json_min::value& v) {
    const auto& rows = v["duration_words"].array();
    CHECK_EQ(rows.size(), std::size_t{50});
    long cells = 0;
    for (const auto& r : rows) {
        const ns d(i64(r["ns"].str()));
        CHECK_EQ(std::to_string(d.count()), r["ns"].str());
        for (const auto& [key, cell] : r.members) {
            if (key == "ns") continue;
            // Keys: auto_short, auto_formal, or <style>_<unit><precision> (short_cd2, formal_d3, ...).
            const std::size_t us = key.find('_');
            const std::string style_name = key.substr(0, us), rest = key.substr(us + 1);
            std::function<std::string(ns)> write;
            if (style_name == "auto") {
                const emt::duration_style style = rest == "short" ? emt::duration_style::everyday : emt::duration_style::formal;
                write = [style](ns x) { return emt::duration_words(x, style); };
            } else {
                const std::size_t digit = rest.find_first_of("0123456789");
                const emt::duration_style style =
                    style_name == "short" ? emt::duration_style::everyday : emt::duration_style::formal;
                const emt::unit u = unit_of(rest.substr(0, digit));
                const int precision = std::stoi(rest.substr(digit));
                write = [=](ns x) { return emt::duration_words(x, u, style, precision); };
            }
            CHECK_EQ(write(d), cell.str());
            // Everything written reads back to a value that writes the same text.
            const auto back = emt::try_parse_duration_words(cell.str());
            CHECK_NOTE(back && write(*back) == cell.str(), cell.str());
            ++cells;
        }
    }
    const auto& ok = v["duration_words_ok"].array();
    CHECK_EQ(ok.size(), std::size_t{19});
    for (const auto& r : ok) {
        const auto d = emt::try_parse_duration_words(r["input"].str());
        CHECK_NOTE(d && d->count() == i64(r["ns"].str()), r["input"].str());
    }
    const auto& bad = v["duration_words_bad"].array();
    CHECK_EQ(bad.size(), std::size_t{24});
    for (const auto& b : bad) {
        CHECK_NOTE(!emt::try_parse_duration_words(b.str()), b.str());
        CHECK_NOTE(throws(emt::errc::syntax, [&] { (void)emt::parse_duration_words(b.str()); }), b.str());
    }
    // The examples of SPEC section 3b.
    CHECK_EQ(emt::duration_words(std::chrono::minutes(30)), std::string("2 centi"));
    CHECK_EQ(emt::duration_words(std::chrono::hours(3)), std::string("1 deci"));
    CHECK_EQ(emt::duration_words(std::chrono::hours(36)), std::string("1 day"));
    CHECK_EQ(emt::duration_words(std::chrono::hours(36), emt::unit::d, emt::duration_style::everyday, 1),
             std::string("1.5 days"));
    CHECK_EQ(emt::duration_words(emt::days(1), emt::unit::d, emt::duration_style::formal, 1), std::string("1.0 days"));
    CHECK_EQ(emt::duration_words(-emt::DECIDAY, emt::unit::dd, emt::duration_style::formal), std::string("-1 deciday"));
    CHECK_EQ(emt::duration_words(emt::days(200'000)), std::string("200000 days"));  // beyond int64 ns: still exact
    CHECK_EQ(emt::format_duration(std::chrono::minutes(30), emt::unit::cd, 2), std::string("2.08cd"));
    CHECK(emt::parse_duration_words("-1 day") == -emt::DAY && emt::parse_duration_words("1 micro") == emt::MICRODAY);
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_duration_words("106752 days"); }));
    for (const char* s : {"1 Day", "1 microday ", "1  micro", "1\tmicro", "1 microdays", "2 microday", "1 µd", "1 ud"})
        CHECK_NOTE(!emt::try_parse_duration_words(s), s);
    std::printf("duration_words: %zu rows (%ld cells) written and read back; %zu duration_words_ok, %zu duration_words_bad\n",
                rows.size(), cells, ok.size(), bad.size());
}

void test_moons(const json_min::value& v) {
    const auto& rows = v["moons"].array();
    CHECK_EQ(rows.size(), std::size_t{377});
    for (const auto& r : rows) {
        const std::int64_t y = r["week_year"].integer();
        const int d = static_cast<int>(r["day"].integer());
        const std::string& text = r["words"].str();
        const emt::labels l = emt::labels_of(y, d);
        CHECK_NOTE(l.moon == optional_int(r["moon"]) && l.day_of_moon == optional_int(r["day_of_moon"]), text);
        const instant i = instant::from_week_year_day(y, d, 1);
        CHECK_NOTE(i.moon() == l.moon && i.day_of_moon() == l.day_of_moon && i.labels() == l, text);
        CHECK_EQ(emt::words(y, d, emt::words_style::moon), text);
        CHECK_EQ(i.words(emt::words_style::moon), text);
        CHECK_NOTE((emt::try_parse_words(text) == emt::calendar_day{y, d}), text);
    }
    const auto& bad = v["moons_bad"].array();
    CHECK_EQ(bad.size(), std::size_t{14});
    for (const auto& b : bad) {
        CHECK_NOTE(!emt::try_parse_words(b.str()), b.str());
        bool threw = false;
        try {
            (void)emt::parse_words(b.str());
        } catch (const emt::error&) {
            threw = true;
        }
        CHECK_NOTE(threw, b.str());
    }
    CHECK_EQ(emt::words(2026, 94, emt::words_style::moon), std::string("moon 4, day 11, 2026"));
    CHECK_EQ(emt::words(2026, 368, emt::words_style::moon), std::string("leap Friday 2026"));
    // Every moon begins on a Monday, so the 13th of every moon is a Saturday.
    for (int m = 1; m <= 13; ++m) CHECK_EQ(emt::labels_of(2026, (m - 1) * 28 + 12).weekday_name, std::string_view("Saturday"));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_words("moon 14, day 1, 2026"); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse_words("moon 1, day 29, 2026"); }));
    CHECK(throws(emt::errc::syntax, [] { (void)emt::parse_words("moon 0, day 1, 2026"); }));
    CHECK(throws(emt::errc::syntax, [] { (void)emt::parse_words("moon 100, day 1, 2026"); }));
    std::printf("moons: %zu rows labelled, written and read back; %zu moons_bad rejected\n", rows.size(), bad.size());
}

void test_spec_version(const json_min::value& v) {
    CHECK_EQ(std::string(EMT_SPEC_VERSION), v["spec_version"].str());
}

// ---------- everything else ----------

void test_arithmetic() {
    const instant t = emt::parse("2026@346.534");
    CHECK_EQ((t + emt::millidays(466)).stamp(), std::string("2026@347.00000"));
    CHECK_EQ((t - emt::millidays(535)).stamp(3), std::string("2026@345.999"));
    CHECK_EQ((t + emt::days(25)).stamp(3), std::string("2027@000.534"));
    CHECK_EQ((emt::weeks(-1) + t).weekday(), t.weekday());
    CHECK_EQ(t.plus_days(25).stamp(3), std::string("2027@000.534"));
    CHECK((t.plus_days(1) - t) == emt::days(1) && (t - t.plus_days(1)) == -emt::days(1));
    CHECK(emt::days_between(t.plus_days(-400), t) == emt::days(-400));
    CHECK_EQ(t.start_of_day().stamp(9), std::string("2026@346.000000000"));
    instant u = t;
    u += emt::microdays(1);
    CHECK(u > t && u >= t && t < u && t <= u && t != u);
    u -= emt::microdays(1);
    CHECK(u == t);

    // Review B1: a coarse duration used to be converted to int64 nanoseconds before the
    // addition, which overflowed past ~292 years (t + days(200000) gave 1989@352.551).
    CHECK_EQ((t + emt::days(200'000)).stamp(3), std::string("2574@188.534"));
    CHECK_EQ((t - emt::weeks(100'000)).stamp(3), std::string("0110@150.534"));
    CHECK_EQ((emt::days(200'000) + t).stamp(3), std::string("2574@188.534"));
    CHECK_EQ((t + emt::weeks(1'000'000)).stamp(3), std::string("21192@108.534"));
    CHECK_EQ((t - emt::weeks(1'000'000)).stamp(3), std::string("-17139@213.534"));
    CHECK((t + emt::weeks(1'000'000)) - emt::weeks(1'000'000) == t);
    CHECK(days_between(t + std::chrono::hours(24 * (INT64_MAX / 240'000'000)), t) == emt::days(INT64_MAX / 240'000'000));
    CHECK(throws(emt::errc::range, [&] { (void)(t + std::chrono::hours(INT64_MAX / 4)); }));
    CHECK(throws(emt::errc::range, [&] { (void)(t + std::chrono::hours(INT64_MAX)); }));
    CHECK(throws(emt::errc::range, [&] { (void)(t - std::chrono::hours(INT64_MIN)); }));
    CHECK(throws(emt::errc::range, [&] { (void)(t + emt::days(INT64_MIN)); }));
    CHECK(throws(emt::errc::range, [&] { (void)(t + emt::weeks(INT64_MAX)); }));
    CHECK(throws(emt::errc::range, [&] { (void)(t + std::chrono::seconds(INT64_MAX / 2)); }));
    CHECK((t + std::chrono::seconds(1'000'000'000'000'000)).week_year() == 31'690'765);
    {
        instant w = t;
        w += emt::days(200'000);
        CHECK_EQ(w.stamp(3), std::string("2574@188.534"));
        w -= emt::days(200'000);
        CHECK(w == t);
    }
    // Finer than a nanosecond: floored in both directions.
    using third_ns = std::chrono::duration<std::int64_t, std::ratio<1, 3'000'000'000>>;
    CHECK((t + third_ns(1)) == t && (t - third_ns(1)) == t - ns(1) && (t + third_ns(-1)) == t - ns(1));
    CHECK((t + third_ns(3)) == t + ns(1));
    // format_duration had the same trap; it is now exact for any integer duration.
    CHECK_EQ(emt::format_duration(emt::days(200'000)), std::string("200000.000d"));
    CHECK_EQ(emt::format_duration(emt::weeks(-1'000'000), emt::unit::md, 0), std::string("-7000000000md"));
    CHECK_EQ(emt::format_duration(emt::days(INT64_MAX / 1'000'000), emt::unit::ud, 1),
             std::string("9223372036854000000.0ud"));
    CHECK_EQ(emt::format_duration(std::chrono::hours(-25), emt::unit::d, 5), std::string("-1.04166d"));
    CHECK_EQ(emt::format_duration(third_ns(-1), emt::unit::ud, 18), std::string("0.000000000000000000ud"));
    CHECK_EQ(emt::format_duration(ns::min(), emt::unit::d, 18), std::string("-106751.991167300645925925d"));
    CHECK(throws(emt::errc::range, [] { (void)emt::format_duration(emt::weeks(INT64_MAX)); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::format_duration(emt::days(INT64_MAX / 100'000), emt::unit::ud); }));
    // Review S2: the names can be parenthesised against <windows.h>'s min/max macros.
    CHECK((instant::min)() == instant::min() && (instant::max)() == instant::max());
    // Subtracting the most negative duration must not overflow (UBSan would trap): the
    // result is 2^63 ns later, a difference that no longer fits in nanoseconds.
    CHECK_EQ((t - ns::min()).unix_ns_string(), std::string("11020278974454775808"));
    CHECK(throws(emt::errc::range, [&] { (void)((t - ns::min()) - t); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::max() + ns(1)); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::min() - ns(1)); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::max() - instant::min()); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::min() - instant::max()); }));
    CHECK(throws(emt::errc::range, [] { (void)instant::max().plus_days(1); }));
    CHECK(throws(emt::errc::range, [] { (void)instant::min().plus_days(INT64_MIN); }));
    CHECK(throws(emt::errc::range, [] { (void)instant::max().plus_days(INT64_MAX); }));
    CHECK(throws(emt::errc::range, [&] { (void)t.plus_years(INT64_MAX); }));
    CHECK(throws(emt::errc::range, [&] { (void)t.plus_years(INT64_MIN); }));
    CHECK(instant::min().week_year() == emt::min_week_year && instant::min().day() == 0);
    CHECK(instant::max().week_year() == emt::max_week_year);
    CHECK_EQ(instant::max().stamp(18), std::string("999999999@363.999999999999988425"));

    // The edges of int64 nanoseconds.
    for (std::int64_t v : {INT64_MAX, INT64_MIN, INT64_MAX - 1, INT64_MIN + 1, std::int64_t{0}, std::int64_t{-1}}) {
        const instant i = instant::from_unix_ns(v);
        CHECK(i.unix_ns() && *i.unix_ns() == v);
        CHECK_EQ(i.unix_ns_string(), std::to_string(v));
        CHECK(i - instant() == ns(v));
    }
    CHECK(!(instant::from_unix_ns(INT64_MAX) + ns(1)).unix_ns());
    CHECK(!(instant::from_unix_ns(INT64_MIN) - ns(1)).unix_ns());
    CHECK_EQ((instant::from_unix_ns(INT64_MAX) + ns(1)).unix_ns_string(), std::string("9223372036854775808"));
    CHECK_EQ((instant::from_unix_ns(INT64_MIN) - ns(1)).unix_ns_string(), std::string("-9223372036854775809"));
    CHECK(throws(emt::errc::range, [] { (void)((instant::from_unix_ns(INT64_MAX) + ns(1)) - instant()); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::from_unix_ns(INT64_MIN) - instant::from_unix_ns(1)); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::from_unix_ns(INT64_MAX) - instant::from_unix_ns(-1)); }));
    CHECK(instant::from_unix_ns(INT64_MAX) - instant::from_unix_ns(0) == ns::max());
    CHECK(instant::from_unix_ns(INT64_MIN) - instant::from_unix_ns(0) == ns::min());
    CHECK(instant::from_unix_ns(-1) - instant::from_unix_ns(INT64_MAX) == ns::min());

    for (const char* bad : {"", "+5", "05", "-0", "1.5", " 5", "5 ", "1e3", "--5"})
        CHECK_NOTE(throws(emt::errc::syntax, [&] { (void)instant::from_unix_ns_string(bad); }), bad);
    CHECK(throws(emt::errc::range, [] { (void)instant::from_unix_ns_string("99999999999999999999999999999999999999999"); }));

    // 1 January 2027 is in week-year 2026.
    const instant new_year = instant::from_time_t(1'798'761'600);
    CHECK_EQ(new_year.date(), std::string("2026@368"));
    CHECK(new_year.leap_week() && new_year.quarter() == 4 && new_year.week() == 52);
    CHECK_EQ(new_year.plus_years(1).date(), std::string("2027@363"));
    CHECK(throws(emt::errc::no_such_day, [&] { (void)new_year.plus_years(1, emt::overflow::error); }));
    int long_years = 0;
    for (int y = 2000; y < 2400; ++y) long_years += emt::is_long_year(y) ? 1 : 0;
    CHECK_EQ(long_years, 71);
    CHECK(throws(emt::errc::range, [] { (void)emt::year_length(emt::max_week_year + 1); }));
}

void test_precision_and_ranges() {
    const instant t = emt::parse("2026@346.534");
    const struct {
        emt::form f;
        int min;
    } forms[] = {{emt::form::stamp, 0}, {emt::form::restricted, 0}, {emt::form::url, 0}, {emt::form::short_stamp, 0},
                 {emt::form::time, 3}, {emt::form::clock, 1}, {emt::form::mjd, 0}};
    for (const auto& f : forms)
        for (int p = -1; p <= 19; ++p) {
            const bool bad = throws(emt::errc::precision, [&] { (void)t.format(f.f, p); });
            CHECK_EQ(bad, p < f.min || p > 18);
        }
    CHECK_EQ(t.format(emt::form::date, 99), std::string("2026@346"));
    for (const char* bad : {"1000000000@000", "-1000000000@000", "99999999999999999999999999@000",
                            "mjd9999999999999999999", "mjd-400000000000", "mjd400000000000"})
        CHECK_NOTE(throws(emt::errc::range, [&] { (void)emt::parse(bad); }), bad);
    CHECK(emt::parse("999999999@363.999999999999999999") == instant::max());
    CHECK(emt::parse("-999999999@000") == instant::min());
}

void test_adapters() {
    const instant t = emt::parse("2026@346.534");
    CHECK_EQ(t.to_time_t(), std::time_t{1'796'906'937});
    // Review S7: after 2038 a 32-bit time_t cannot hold the instant; it throws, never wraps.
    const instant y2300 = emt::parse("2300@000");
    if (sizeof(std::time_t) < 8)
        CHECK(throws(emt::errc::range, [&] { (void)y2300.to_time_t(); }));
    else
        CHECK(static_cast<std::int64_t>(y2300.to_time_t()) == y2300.unix_day() * 86'400);
    const std::timespec ts = t.to_timespec();
    CHECK(ts.tv_sec == 1'796'906'937 && ts.tv_nsec == 600'000'000);
    CHECK(instant::from_timespec(ts) == t);
    CHECK(instant::from_time_t(-1).stamp(9) == "1970@002.999988425");
    std::timespec bad{};
    bad.tv_nsec = 1'000'000'000;
    CHECK(throws(emt::errc::range, [&] { (void)instant::from_timespec(bad); }));
    const std::timespec before = instant::from_unix_ns(-1).to_timespec();
    CHECK(before.tv_sec == -1 && before.tv_nsec == 999'999'999);

    const std::chrono::system_clock::time_point tp = t.to_time_point();
    CHECK(std::chrono::system_clock::to_time_t(tp) == 1'796'906'937);
    CHECK(instant::from_time_point(tp) == t);
    CHECK(instant::from_time_point(std::chrono::system_clock::from_time_t(-86'401)).stamp(5) == "1970@001.99998");
    const auto ms = std::chrono::time_point<std::chrono::system_clock, std::chrono::milliseconds>(
        std::chrono::milliseconds(-1));
    CHECK_EQ(instant::from_time_point(ms).unix_ns_string(), std::string("-1000000"));
    CHECK(t.to_time_point<std::chrono::milliseconds>().time_since_epoch().count() == 1'796'906'937'600);
    CHECK(instant::from_unix_ns(-1).to_time_point<std::chrono::seconds>().time_since_epoch().count() == -1);
    CHECK(throws(emt::errc::range, [] { (void)emt::parse("2300@000").to_time_point<ns>(); }));
    // Review nit, confirmed by the cross-check: every instant that int64 nanoseconds can hold
    // converts, up to the last nanosecond at each end (a second's margin used to be refused).
    for (std::int64_t v : {INT64_MAX, INT64_MAX - 1, INT64_MIN, INT64_MIN + 1, INT64_MAX - 999'999'999}) {
        const instant i = instant::from_unix_ns(v);
        CHECK_NOTE(i.to_time_point<ns>().time_since_epoch().count() == v, std::to_string(v));
        CHECK_NOTE(instant::from_time_point(i.to_time_point<ns>()) == i, std::to_string(v));
    }
    CHECK(throws(emt::errc::range, [] { (void)(instant::from_unix_ns(INT64_MAX) + ns(1)).to_time_point<ns>(); }));
    CHECK(throws(emt::errc::range, [] { (void)(instant::from_unix_ns(INT64_MIN) - ns(1)).to_time_point<ns>(); }));
    using ums = std::chrono::duration<std::uint64_t, std::milli>;
    CHECK(instant().to_time_point<ums>().time_since_epoch().count() == 0);
    CHECK(throws(emt::errc::range, [] { (void)instant::from_unix_ns(-1).to_time_point<ums>(); }));
    using i32ms = std::chrono::duration<std::int32_t, std::milli>;  // about +/- 24.8 days
    CHECK(instant::from_unix_ns(2'147'483'647'999'999).to_time_point<i32ms>().time_since_epoch().count() == INT32_MAX);
    CHECK(throws(emt::errc::range, [] { (void)instant::from_unix_ns(2'147'483'648'000'000).to_time_point<i32ms>(); }));
    CHECK(instant::from_unix_ns(-2'147'483'648'000'000).to_time_point<i32ms>().time_since_epoch().count() == INT32_MIN);
    CHECK(throws(emt::errc::range, [] { (void)emt::parse("1600@000").to_time_point<ns>(); }));
    CHECK(emt::parse("20000@000").to_time_point<std::chrono::seconds>().time_since_epoch().count() > 0);
    const auto far = std::chrono::time_point<std::chrono::system_clock, std::chrono::seconds>(
        std::chrono::seconds(INT64_MAX / 2));
    CHECK(throws(emt::errc::range, [&] { (void)instant::from_time_point(far); }));
    using days16 = std::chrono::duration<std::int16_t, std::ratio<86'400>>;
    CHECK(t.to_time_point<days16>().time_since_epoch().count() == 20'797);
    CHECK(throws(emt::errc::range, [] { (void)emt::parse("2100@000").to_time_point<days16>(); }));
    CHECK(throws(emt::errc::range, [] { (void)emt::parse("1800@000").to_time_point<days16>(); }));
    CHECK(instant::max().to_time_point<emt::days>().time_since_epoch().count() == instant::max().unix_day());
    CHECK(instant::min().to_time_point<std::chrono::seconds>().time_since_epoch().count() ==
          instant::min().unix_day() * 86'400);
    const instant now = instant::now();
    CHECK(now > t.plus_days(-400));

    std::ostringstream os;
    os << t << ' ' << instant();
    CHECK_EQ(os.str(), std::string("2026@346.53400 1970@003.00000"));
    std::unordered_set<instant> set{t, t, t.plus_days(1)};
    CHECK_EQ(set.size(), std::size_t{2});

#if EMT_CPLUSPLUS >= 202002L
    const std::chrono::sys_time<ns> st = t.to_sys_time();
    CHECK(st.time_since_epoch().count() == 1'796'906'937'600'000'000);
    CHECK(instant::from_sys_time(st) == t);
    const std::chrono::sys_days sd = std::chrono::floor<std::chrono::days>(st);
    CHECK(instant::from_sys_time(sd) == t.start_of_day());
    CHECK(t.to_sys_time<std::chrono::days>() == sd);
    // Conversions go through the instant: the Gregorian year of 1 January 2027 is 2027,
    // the week-year is 2026.
    const std::chrono::sys_days jan1 = std::chrono::year{2027} / 1 / 1;
    CHECK(instant::from_sys_time(jan1).week_year() == 2026 && instant::from_sys_time(jan1).day() == 368);
#endif
#if defined(__cpp_lib_format) && EMT_CPLUSPLUS >= 202002L
    CHECK_EQ(std::format("{}", t), std::string("2026@346.53400"));
    CHECK_EQ(std::format("{:.3}", t), std::string("2026@346.534"));
    CHECK_EQ(std::format("{:.0}", t), std::string("2026@346"));
    CHECK_EQ(std::format("{:d}", t), std::string("2026@346"));
    CHECK_EQ(std::format("{:.3r}", t), std::string("2026emt346.534"));
    CHECK_EQ(std::format("{:.3u}", t), std::string("2026%40346.534"));
    CHECK_EQ(std::format("{:h}", t), std::string("@346.534"));
    CHECK_EQ(std::format("{:t} {:.5t}", t, t), std::string("534emt 534.00emt"));
    CHECK_EQ(std::format("{:c}", t), std::string(".534"));
    CHECK_EQ(std::format("{:m} {:.3m}", t, t), std::string("mjd61384.53400 mjd61384.534"));
    CHECK_EQ(std::format("[{0:.3}] [{0:s}]", t), std::string("[2026@346.534] [2026@346.53400]"));
    for (const char* spec : {"{:.19}", "{:x}", "{:.2t}", "{:.0c}", "{:.}", "{:.3sx}"}) {
        bool threw = false;
        try {
            (void)std::vformat(spec, std::make_format_args(t));
        } catch (const std::format_error&) {
            threw = true;
        }
        CHECK_NOTE(threw, spec);
    }
    std::printf("C++20: std::format formatter and sys_time adapters checked\n");
#elif EMT_CPLUSPLUS >= 202002L
    std::printf("C++20: sys_time adapters checked; std::format NOT available in this standard library\n");
#endif
}

/// SPEC section 4: a stamp must not be classified as an e-mail address, URL, host or mention.
void test_guards() {
    for (const char* s : {"2026@346.534", "2026@046.534", "2026@100.5"}) CHECK_NOTE(emt::is_stamp(s), s);
    for (const char* s : {"user@example.com", "2026@example.com", "a@b", "@346.534", "2026emt346.534", "2025@364",
                          "", "2026@346.534 "})
        CHECK_NOTE(!emt::is_stamp(s), s);
    const instant t = emt::parse("2026@046.534");
    CHECK_EQ(t.url(3), std::string("2026%40046.534"));
    CHECK(t.url(18).find('@') == std::string::npos && t.restricted(18).find('@') == std::string::npos);
    CHECK(emt::parse_url(t.url(3)) == t);
}


/// Review nit: the header's version macros must agree with project(VERSION) in CMakeLists.txt.
void test_version() {
#ifdef EMT_PROJECT_VERSION
    CHECK_EQ(std::string(EMT_VERSION), std::string(EMT_PROJECT_VERSION));
    CHECK_EQ(std::to_string(EMT_VERSION_MAJOR) + '.' + std::to_string(EMT_VERSION_MINOR) + '.' +
                 std::to_string(EMT_VERSION_PATCH),
             std::string(EMT_PROJECT_VERSION));
#else
    std::printf("version: NOT checked (EMT_PROJECT_VERSION not defined by the build)\n");
#endif
}

}  // namespace

int main(int argc, char** argv) {
    if (argc != 2) {
        std::fprintf(stderr, "usage: %s path/to/vectors.json\n", argv[0]);
        return 2;
    }
    try {
        const json_min::value v = load(argv[1]);
        test_instants(v);
        test_parse(v);
        test_years(v);
        test_durations(v);
        test_roundtrip(v);
        test_duration_parsing(v);
        test_duration_roundtrip(v);
        test_spoken(v);
        test_words(v);
        test_recurrences(v);
        test_units(v);
        test_duration_words(v);
        test_moons(v);
        test_spec_version(v);
        test_properties();
        test_shift_properties();
        test_arithmetic();
        test_precision_and_ranges();
        test_adapters();
        test_guards();
        test_version();
    } catch (const std::exception& e) {
        std::fprintf(stderr, "unexpected exception: %s\n", e.what());
        return 1;
    }
    std::printf("C++%ld: %ld checks, %ld failures\n", static_cast<long>(EMT_CPLUSPLUS / 100 % 100), checks, failures);
    return failures == 0 ? 0 : 1;
}
