// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time (https://earthmetrictime.org): one decimal clock and one calendar
// for the whole Earth. Header-only, C++17, no dependencies beyond the standard library.
//
//     2026@346.534    week-year 2026, day 346, 53.4 % of the UTC day elapsed
//     534emt          the time of day alone
//
// An emt::instant is an exact function of POSIX time. It is stored as a Unix day number
// and the nanoseconds elapsed in that day, so it covers week-years -999,999,999 to
// 999,999,999 at nanosecond resolution using only 64-bit integers (no __int128, no
// floating point). Fractions are truncated, never rounded, and every division is a
// floor division.
//
// The year of an EMT date is the ISO 8601 week-numbering year, NOT the Gregorian year:
// 1 January 2027 is 2026@368. The accessor is therefore week_year(); nothing here is
// called plain "year". Days count from 0; so do the week(), weekday() and quarter() fields
// used for arithmetic. For display use the 1-based labels (iso_week, iso_weekday,
// quarter_number, week_of_quarter, and the optional moon, day_of_moon) and words():
// "Thursday · week 50 · Q4". Durations use the units of SPEC section 3b: emt::DAY,
// DECIDAY, CENTIDAY, MILLIDAY, MICRODAY; duration_words writes "2 centi".
//
// With C++20 the header additionally provides instant::from_sys_time / to_sys_time and a
// std::formatter<emt::instant> specialisation.
#ifndef EMT_EMT_HPP
#define EMT_EMT_HPP

#include <algorithm>
#include <chrono>
#include <cstddef>
#include <cstdint>
#include <ctime>
#include <functional>
#include <limits>
#include <optional>
#include <ostream>
#include <ratio>
#include <stdexcept>
#include <string>
#include <string_view>
#include <type_traits>

// The language standard in use. MSVC reports __cplusplus as 199711L unless /Zc:__cplusplus is
// given, but always sets _MSVC_LANG correctly.
#if defined(_MSVC_LANG) && _MSVC_LANG > __cplusplus
#define EMT_CPLUSPLUS _MSVC_LANG
#else
#define EMT_CPLUSPLUS __cplusplus
#endif

#if EMT_CPLUSPLUS >= 202002L && defined(__has_include)
#if __has_include(<format>)
#include <format>
#endif
#endif

#define EMT_VERSION_MAJOR 0
#define EMT_VERSION_MINOR 1
#define EMT_VERSION_PATCH 0
#define EMT_VERSION "0.1.0"
/// The specification draft this header implements (vectors/vectors.json "spec_version").
#define EMT_SPEC_VERSION "1.0-draft7"

namespace emt {

/// The length of every EMT day in nanoseconds: exactly 86 400 SI seconds.
inline constexpr std::int64_t nanos_per_day = 86'400'000'000'000;
/// The Modified Julian Date of 1970-01-01.
inline constexpr std::int64_t mjd_unix_epoch = 40'587;
/// The largest number of fraction digits that can be formatted or parsed.
inline constexpr int max_precision = 18;
/// The supported range of week-years.
inline constexpr std::int64_t min_week_year = -999'999'999;
inline constexpr std::int64_t max_week_year = 999'999'999;

/// Durations in EMT units, usable with all of <chrono>.
using days = std::chrono::duration<std::int64_t, std::ratio<86'400>>;
using weeks = std::chrono::duration<std::int64_t, std::ratio<604'800>>;
using decidays = std::chrono::duration<std::int64_t, std::ratio<8'640>>;      // 2 h 24 min
using centidays = std::chrono::duration<std::int64_t, std::ratio<864>>;       // 14 min 24 s
using millidays = std::chrono::duration<std::int64_t, std::ratio<432, 5>>;    // 86.4 s
using microdays = std::chrono::duration<std::int64_t, std::ratio<54, 625>>;   // 86.4 ms

/// The five units of duration of SPEC section 3b, as nanoseconds. (The duration types
/// above are the same sizes for use as <chrono> types.)
inline constexpr std::chrono::nanoseconds DAY{86'400'000'000'000};    ///< d   24 h
inline constexpr std::chrono::nanoseconds DECIDAY{8'640'000'000'000}; ///< dd  2 h 24 min, everyday name "deci"
inline constexpr std::chrono::nanoseconds CENTIDAY{864'000'000'000};  ///< cd  14 min 24 s, "centi"
inline constexpr std::chrono::nanoseconds MILLIDAY{86'400'000'000};   ///< md  86.4 s, "milli"
inline constexpr std::chrono::nanoseconds MICRODAY{86'400'000};       ///< ud  0.0864 s, "micro"

/// What went wrong.
enum class errc {
    syntax,       ///< not a strictly valid Earth Metric Time string
    range,        ///< out of the supported range, or a day that does not exist (2025@364)
    precision,    ///< that number of fraction digits is not allowed for the form
    no_such_day,  ///< plus_years in overflow::error mode hit a leap-week day in a short year
};

/// The exception thrown by every throwing function in this header.
class error : public std::runtime_error {
public:
    explicit error(errc c) : std::runtime_error(message(c)), code_(c) {}
    errc code() const noexcept { return code_; }

private:
    static const char* message(errc c) noexcept {
        switch (c) {
        case errc::syntax: return "emt: not an Earth Metric Time string";
        case errc::range: return "emt: value out of range";
        case errc::precision: return "emt: precision out of range";
        case errc::no_such_day: return "emt: no such day in target week-year";
        }
        return "emt: error";
    }
    errc code_;
};

namespace detail {

// ---------- calendar arithmetic (all divisions are FLOOR divisions) ----------
// C++'s / and % truncate toward zero. Every division whose dividend can be negative
// goes through floor_div / floor_mod.

constexpr std::int64_t floor_div(std::int64_t a, std::int64_t b) noexcept {
    return a / b - ((a % b != 0 && ((a < 0) != (b < 0))) ? 1 : 0);
}

constexpr std::int64_t floor_mod(std::int64_t a, std::int64_t b) noexcept {
    // Not a - floor_div(a, b) * b: that product overflows for a near INT64_MIN.
    const std::int64_t r = a % b;
    return (r != 0 && ((r < 0) != (b < 0))) ? r + b : r;
}

constexpr std::int64_t days_from_civil(std::int64_t y, std::int64_t m, std::int64_t d) noexcept {
    y -= (m <= 2) ? 1 : 0;
    const std::int64_t era = floor_div(y, 400);
    const std::int64_t yoe = y - era * 400;  // 0..399
    const std::int64_t doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    const std::int64_t doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    return era * 146'097 + doe - 719'468;
}

constexpr std::int64_t civil_year(std::int64_t unix_day) noexcept {
    const std::int64_t z = unix_day + 719'468;
    const std::int64_t era = floor_div(z, 146'097);
    const std::int64_t doe = z - era * 146'097;  // 0..146096
    const std::int64_t yoe = (doe - doe / 1'460 + doe / 36'524 - doe / 146'096) / 365;
    const std::int64_t doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    const std::int64_t mp = (5 * doy + 2) / 153;
    return yoe + era * 400 + (mp >= 10 ? 1 : 0);  // mp >= 10 is January or February
}

constexpr std::int64_t weekday_of_unix_day(std::int64_t unix_day) noexcept {
    return floor_mod(unix_day + 3, 7);  // 0 = Monday; 1970-01-01 was a Thursday
}

constexpr std::int64_t year_start(std::int64_t week_year) noexcept {
    const std::int64_t jan4 = days_from_civil(week_year, 1, 4);
    return jan4 - weekday_of_unix_day(jan4);
}

constexpr std::int64_t year_length(std::int64_t week_year) noexcept {
    return year_start(week_year + 1) - year_start(week_year);
}

constexpr bool week_year_ok(std::int64_t y) noexcept {
    return y >= min_week_year && y <= max_week_year;
}

inline constexpr std::int64_t min_unix_day = year_start(min_week_year);
inline constexpr std::int64_t max_unix_day = year_start(max_week_year + 1) - 1;

// ---------- text helpers ----------

constexpr bool is_digit(char c) noexcept { return c >= '0' && c <= '9'; }

constexpr std::size_t digit_run(std::string_view s) noexcept {
    std::size_t n = 0;
    while (n < s.size() && is_digit(s[n])) ++n;
    return n;
}

constexpr bool all_zero(std::string_view s) noexcept {
    for (char c : s)
        if (c != '0') return false;
    return true;
}

constexpr bool starts_with(std::string_view s, std::string_view prefix) noexcept {
    return s.size() >= prefix.size() && s.substr(0, prefix.size()) == prefix;
}

constexpr bool ends_with(std::string_view s, std::string_view suffix) noexcept {
    return s.size() >= suffix.size() && s.substr(s.size() - suffix.size()) == suffix;
}

/// Up to 18 ASCII digits as an integer.
constexpr std::uint64_t small_int(std::string_view digits) noexcept {
    std::uint64_t v = 0;
    for (char c : digits) v = v * 10 + static_cast<std::uint64_t>(c - '0');
    return v;
}

struct frac_parts_t {
    std::int64_t floor;  // whole nanoseconds below the interval start
    std::uint64_t rem;   // the start is floor + rem / p nanoseconds
    std::uint64_t p;     // and the interval is 864 / p nanoseconds wide
};

/// 0-18 fraction digits of a day. nanos_per_day is 864 x 10^11, which keeps
/// D x 864 x 10^11 / 10^len inside 64 bits. Up to 11 digits the interval start is a whole
/// nanosecond (rem 0, p 1).
constexpr frac_parts_t frac_parts(std::string_view digits) noexcept {
    std::uint64_t d = small_int(digits);
    if (digits.size() <= 11) {
        for (std::size_t k = digits.size(); k < 11; ++k) d *= 10;
        return {static_cast<std::int64_t>(d * 864), 0, 1};
    }
    std::uint64_t p = 1;
    for (std::size_t k = 11; k < digits.size(); ++k) p *= 10;  // at most 10^7
    const std::uint64_t hi = d / p, lo = d % p, t = lo * 864;
    return {static_cast<std::int64_t>(hi * 864 + t / p), t % p, p};
}

/// The earliest whole nanosecond inside the interval the digits name,
/// [D, D+1) x 10^-len day; if the interval is narrower than a nanosecond and contains
/// none, the floor of its start (SPEC section 3).
constexpr std::int64_t frac_to_ns(std::string_view digits) noexcept {
    const frac_parts_t f = frac_parts(digits);
    return f.floor + ((f.rem != 0 && f.p - f.rem < 864) ? 1 : 0);  // ceil(start) < start + width
}

/// The same rule for a negative day count -(n + 0.D), whose interval starts at
/// -(n + D x 10^-len) days and runs toward zero: how many nanoseconds to go back from
/// -n days.
constexpr std::int64_t frac_to_ns_negative(std::string_view digits) noexcept {
    const frac_parts_t f = frac_parts(digits);
    return f.floor + (f.rem < 864 ? 0 : 1);
}

/// The rest of a string that must be empty or '.' followed by 1 to max digits.
constexpr bool optional_fraction(std::string_view s, std::size_t max, std::string_view& digits) noexcept {
    digits = std::string_view{};
    if (s.empty()) return true;
    if (s[0] != '.') return false;
    s.remove_prefix(1);
    const std::size_t n = digit_run(s);
    if (n == 0 || n != s.size() || n > max) return false;
    digits = s;
    return true;
}

/// Appends exactly `precision` digits of ns / per, truncated; returns whether any digit
/// is non-zero. Long division one digit at a time stays inside int64.
inline bool append_frac(std::string& out, std::int64_t ns, std::int64_t per, int precision) {
    bool nonzero = false;
    for (int k = 0; k < precision; ++k) {
        ns *= 10;
        const char digit = static_cast<char>('0' + ns / per);
        ns %= per;
        nonzero = nonzero || digit != '0';
        out.push_back(digit);
    }
    return nonzero;
}

/// Appends v in decimal, zero-padded to at least `width` digits.
inline void append_uint(std::string& out, std::uint64_t v, std::size_t width) {
    char tmp[20];
    std::size_t n = 0;
    do {
        tmp[n++] = static_cast<char>('0' + v % 10);
        v /= 10;
    } while (v != 0);
    for (std::size_t k = n; k < width; ++k) out.push_back('0');
    while (n > 0) out.push_back(tmp[--n]);
}

inline void check_precision(int precision, int min) {
    if (precision < min || precision > max_precision) throw error(errc::precision);
}


/// Spans of days beyond this are out of range everywhere (the EMT range is about 7.3e11
/// days); checking against it first keeps every later sum inside int64.
inline constexpr std::int64_t max_span_days = std::int64_t{1} << 50;

/// A duration as sign and magnitude, the magnitude as whole days and nanoseconds
/// (0 <= ns < nanos_per_day), truncated toward zero; `inexact` if a sub-nanosecond part was
/// dropped. `ok` is false if the day count does not fit in 62 bits.
struct split_t {
    bool ok;
    bool neg;
    std::uint64_t days;
    std::int64_t ns;
    bool inexact;
};

/// Splits any integer duration without multiplying its count by anything that could
/// overflow. With days per tick a/b in lowest terms, b ticks are exactly a days: the count
/// is first divided by b, and only the remainder (< b ticks) is converted.
template <class Rep, class Period>
constexpr split_t split(std::chrono::duration<Rep, Period> d) noexcept {
    static_assert(!std::chrono::treat_as_floating_point_v<Rep>,
                  "EMT instants are never moved by floating-point time (SPEC section 4.5)");
    static_assert(std::is_integral_v<Rep> && sizeof(Rep) <= 8, "emt: the duration's count must be an integer of up to 64 bits");
    using per_day = std::ratio_divide<Period, std::ratio<86'400>>;  // days per tick, a/b
    constexpr std::uint64_t a = static_cast<std::uint64_t>(per_day::num);
    constexpr std::uint64_t b = static_cast<std::uint64_t>(per_day::den);
    static_assert(a == 1 || (b <= 10'000'000'000'000ULL && a <= 1'000'000'000'000'000'000ULL / b),
                  "emt: this duration's period is not supported");
    bool neg = false;
    std::uint64_t mag = 0;  // the magnitude, correct for the most negative value too
    if constexpr (std::is_signed_v<Rep>) {
        const std::int64_t c = d.count();
        neg = c < 0;
        mag = neg ? std::uint64_t{0} - static_cast<std::uint64_t>(c) : static_cast<std::uint64_t>(c);
    } else {
        mag = d.count();
    }
    const std::uint64_t q = mag / b, r = mag % b;  // q blocks of a days, then r ticks
    constexpr std::uint64_t limit = std::uint64_t{1} << 62;
    if (q > limit / a) return {false, neg, 0, 0, false};
    std::uint64_t days = q * a;
    std::int64_t ns = 0;
    bool inexact = false;
    if constexpr (a == 1) {
        // r ticks are less than one day, so their nanoseconds fit.
        using tick = std::chrono::duration<std::int64_t, Period>;
        const auto part = std::chrono::floor<std::chrono::nanoseconds>(tick(static_cast<std::int64_t>(r)));
        ns = part.count();
        inexact = part != tick(static_cast<std::int64_t>(r));
    } else {
        // r ticks are r*a/b days (r*a is small by the static_assert): whole days, then the
        // remaining fraction of a day digit by digit, as in append_frac.
        const std::uint64_t ra = r * a;
        days += ra / b;
        std::uint64_t rem = ra % b;
        for (int k = 0; k < 11; ++k) {  // nanos_per_day = 864 x 10^11
            rem *= 10;
            ns = ns * 10 + static_cast<std::int64_t>(rem / b);
            rem %= b;
        }
        rem *= 864;
        ns = ns * 864 + static_cast<std::int64_t>(rem / b);
        inexact = rem % b != 0;
    }
    if (days > limit) return {false, neg, 0, 0, false};
    return {true, neg, days, ns, inexact};
}

}  // namespace detail

// ---------- week-years ----------

/// The Unix day (days since 1970-01-01) of day 0 of a week-year: the Monday of the week
/// containing 4 January of that Gregorian year.
constexpr std::int64_t year_start(std::int64_t week_year) {
    if (!detail::week_year_ok(week_year)) throw error(errc::range);
    return detail::year_start(week_year);
}

/// The number of days in a week-year: 364, or 371 in a long year.
constexpr int year_length(std::int64_t week_year) {
    if (!detail::week_year_ok(week_year)) throw error(errc::range);
    return static_cast<int>(detail::year_length(week_year));
}

/// Whether a week-year has a leap week (371 days). 71 years in every 400 are long.
constexpr bool is_long_year(std::int64_t week_year) { return year_length(week_year) == 371; }

/// What plus_years does when a leap-week day (364-370) lands in a short year.
enum class overflow {
    clamp,  ///< move to day 363, the last day of the short year (the default)
    error,  ///< throw emt::error(errc::no_such_day)
};

/// A date in a week-year; `clamped` reports whether plus_years moved it to day 363.
struct week_year_day {
    std::int64_t week_year;
    int day;
    bool clamped;
};

/// The same day number n week-years on.
constexpr week_year_day plus_years(std::int64_t week_year, int day, std::int64_t n,
                                   overflow mode = overflow::clamp) {
    if (!detail::week_year_ok(week_year) || day < 0 || day >= detail::year_length(week_year) ||
        n > 2 * max_week_year || n < 2 * min_week_year)
        throw error(errc::range);
    const std::int64_t y = week_year + n;
    if (!detail::week_year_ok(y)) throw error(errc::range);
    if (day >= detail::year_length(y)) {
        if (mode != overflow::clamp) throw error(errc::no_such_day);
        return {y, 363, true};
    }
    return {y, day, false};
}

/// Every EMT field of an instant.
struct fields {
    std::int64_t week_year;  ///< ISO week-numbering year (not the Gregorian year)
    int day;                 ///< 0-based day of the week-year
    std::int64_t ns_of_day;  ///< nanoseconds since 00:00 UTC
    int weekday;             ///< 0 = Monday ... 6 = Sunday
    int week;                ///< 0-based; the ISO week number is week + 1
    int quarter;             ///< 0-3, or 4 for the leap week
    bool leap_week;          ///< days 364-370
    bool long_year;          ///< the week-year has 371 days
    std::int64_t mjd_day;    ///< whole Modified Julian Date
};

constexpr bool operator==(const fields& a, const fields& b) noexcept {
    return a.week_year == b.week_year && a.day == b.day && a.ns_of_day == b.ns_of_day &&
           a.weekday == b.weekday && a.week == b.week && a.quarter == b.quarter &&
           a.leap_week == b.leap_week && a.long_year == b.long_year && a.mjd_day == b.mjd_day;
}
constexpr bool operator!=(const fields& a, const fields& b) noexcept { return !(a == b); }

// ---------- display labels and dates in words (SPEC section 3a) ----------
// Days count from 0 because a day number is a measurement. Weeks, weekdays and quarters are
// labels and, for display, count from 1. The 0-based week/weekday/quarter fields above stay
// for arithmetic.

/// English weekday names, index 0 = Monday (the 0-based weekday).
inline constexpr std::string_view weekday_names[7] = {"Monday", "Tuesday", "Wednesday", "Thursday",
                                                      "Friday", "Saturday", "Sunday"};
/// Casual names for quarters 1-4 (not astronomical seasons; northern hemisphere).
/// "Autumn" is accepted for Q4 when reading.
inline constexpr std::string_view season_names[4] = {"Winter", "Spring", "Summer", "Fall"};

/// The 1-based display labels of a day (SPEC section 3a).
struct labels {
    int iso_week;                         ///< 1-53, the ISO 8601 week number
    int iso_weekday;                      ///< 1 = Monday ... 7 = Sunday
    std::optional<int> quarter_number;    ///< 1-4; none in the leap week
    std::optional<int> week_of_quarter;   ///< 1-13; none in the leap week
    std::string_view weekday_name;        ///< "Monday" ... "Sunday"
    bool leap_week;                       ///< days 364-370, "the leap week"
    std::optional<int> moon;              ///< 1-13, the four-week moon (draft 7); none in the leap week
    std::optional<int> day_of_moon;       ///< 1-28; none in the leap week
};

constexpr bool operator==(const labels& a, const labels& b) noexcept {
    return a.iso_week == b.iso_week && a.iso_weekday == b.iso_weekday && a.quarter_number == b.quarter_number &&
           a.week_of_quarter == b.week_of_quarter && a.weekday_name == b.weekday_name && a.leap_week == b.leap_week &&
           a.moon == b.moon && a.day_of_moon == b.day_of_moon;
}
constexpr bool operator!=(const labels& a, const labels& b) noexcept { return !(a == b); }

/// The display labels of day `day` (from 0) of a week-year. Throws error(errc::range) if
/// that day does not exist.
constexpr labels labels_of(std::int64_t week_year, int day) {
    if (!detail::week_year_ok(week_year) || day < 0 || day >= detail::year_length(week_year))
        throw error(errc::range);
    const bool leap = day >= 364;
    return {day / 7 + 1,
            day % 7 + 1,
            leap ? std::nullopt : std::optional<int>(day / 91 + 1),
            leap ? std::nullopt : std::optional<int>(day % 91 / 7 + 1),
            weekday_names[day % 7],
            leap,
            leap ? std::nullopt : std::optional<int>(day / 28 + 1),
            leap ? std::nullopt : std::optional<int>(day % 28 + 1)};
}

/// "1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", ... Throws errc::range if n < 0.
inline std::string ordinal(int n) {
    if (n < 0) throw error(errc::range);
    const int h = n % 100, t = n % 10;
    const char* suffix = (h >= 10 && h <= 20) ? "th" : t == 1 ? "st" : t == 2 ? "nd" : t == 3 ? "rd" : "th";
    return std::to_string(n) + suffix;
}

/// The written-out forms of SPEC section 3a, shown for 2026@346.
enum class words_style {
    day,      ///< "2026 day 346"
    quarter,  ///< "the 11th Thursday of Q4 2026"; in the leap week "leap Thursday 2026"
    season,   ///< "the 11th Thursday of Fall 2026"; in the leap week "leap Thursday 2026"
    year,     ///< "the 50th Thursday of 2026"
    week,     ///< "Thursday of week 50, 2026"
    display,  ///< "Thursday · week 50 · Q4" (U+00B7 middle dots, UTF-8); "Thursday · leap week"
    moon,     ///< "moon 13, day 11, 2026" (draft 7); in the leap week "leap Thursday 2026"
};

namespace detail {

inline void append_week_year(std::string& out, std::int64_t y) {
    if (y < 0) out.push_back('-');
    append_uint(out, static_cast<std::uint64_t>(y < 0 ? -y : y), 4);
}

}  // namespace detail

/// Day `day` (from 0) of a week-year written out in English, with exactly the reference's
/// wording. Throws error(errc::range) if that day does not exist.
inline std::string words(std::int64_t week_year, int day, words_style style = words_style::quarter) {
    const labels l = labels_of(week_year, day);
    std::string out;
    const auto the_nth = [&](int n) {
        out += "the ";
        out += ordinal(n);
        out.push_back(' ');
        out += l.weekday_name;
        out += " of ";
    };
    switch (style) {
    case words_style::day:
        detail::append_week_year(out, week_year);
        out += " day ";
        detail::append_uint(out, static_cast<std::uint64_t>(day), 3);
        return out;
    case words_style::display:
        out += l.weekday_name;
        if (l.leap_week) {
            out += " \xC2\xB7 leap week";
        } else {
            out += " \xC2\xB7 week ";
            out += std::to_string(l.iso_week);
            out += " \xC2\xB7 Q";
            out += std::to_string(*l.quarter_number);
        }
        return out;
    case words_style::moon:
        if (!l.leap_week) {
            out += "moon ";
            out += std::to_string(*l.moon);
            out += ", day ";
            out += std::to_string(*l.day_of_moon);
            out += ", ";
            detail::append_week_year(out, week_year);
            return out;
        }
        [[fallthrough]];
    case words_style::quarter:
    case words_style::season:
        if (l.leap_week) {
            out += "leap ";
            out += l.weekday_name;
            out.push_back(' ');
        } else {
            the_nth(*l.week_of_quarter);
            if (style == words_style::quarter) {
                out.push_back('Q');
                out += std::to_string(*l.quarter_number);
            } else {
                out += season_names[*l.quarter_number - 1];
            }
            out.push_back(' ');
        }
        detail::append_week_year(out, week_year);
        return out;
    case words_style::year:
        the_nth(l.iso_week);
        detail::append_week_year(out, week_year);
        return out;
    case words_style::week:
        out += l.weekday_name;
        out += " of week ";
        out += std::to_string(l.iso_week);
        out += ", ";
        detail::append_week_year(out, week_year);
        return out;
    }
    throw error(errc::syntax);
}

/// A day of a week-year, as read by parse_words.
struct calendar_day {
    std::int64_t week_year;  ///< ISO week-numbering year (not the Gregorian year)
    int day;                 ///< 0-based day of the week-year
};

constexpr bool operator==(const calendar_day& a, const calendar_day& b) noexcept {
    return a.week_year == b.week_year && a.day == b.day;
}
constexpr bool operator!=(const calendar_day& a, const calendar_day& b) noexcept { return !(a == b); }

/// The written forms of SPEC section 3.
enum class form {
    stamp,       ///< 2026@346.53412    the canonical date and time; precision 0-18
    date,        ///< 2026@346          a whole day; precision ignored
    restricted,  ///< 2026emt346.53412  the only fallback where '@' is not allowed
    url,         ///< 2026%40346.53412  inside a URL path or query
    short_stamp, ///< @346.534          display only; never stored, exchanged or parsed
    time,        ///< 534emt, 534.12emt the time of day alone; precision 3-18
    clock,       ///< .534              clock faces only; precision 1-18
    mjd,         ///< mjd61384.53412    the Modified Julian Date; precision 0-18
};

/// The spoken English form of a three-digit time, 0-999 millidays: 534 is
/// "five thirty-four E M T". The first digit is said as a word, then the last two digits
/// as a number; a final 00 is "hundred", 0n is "oh n", and the suffix is always said.
/// Throws error(errc::range) outside 0-999.
inline std::string spoken(int md) {
    static constexpr const char* ones[] = {"zero", "one", "two", "three", "four", "five", "six",
                                           "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
                                           "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"};
    static constexpr const char* tens[] = {"", "", "twenty", "thirty", "forty", "fifty",
                                           "sixty", "seventy", "eighty", "ninety"};
    if (md < 0 || md > 999) throw error(errc::range);
    const int h = md / 100, r = md % 100;
    std::string out = ones[h];
    out.push_back(' ');
    if (r == 0) {
        out += "hundred";
    } else if (r < 10) {
        out += "oh ";
        out += ones[r];
    } else if (r < 20) {
        out += ones[r];
    } else {
        out += tens[r / 10];
        if (r % 10 != 0) {
            out.push_back('-');
            out += ones[r % 10];
        }
    }
    out += " E M T";
    return out;
}

/// A point on the POSIX time scale with nanosecond resolution, read as Earth Metric
/// Time. A default-constructed instant is the Unix epoch, 1970@003.
class instant {
public:
    constexpr instant() noexcept = default;

    // ----- construction -----

    /// From nanoseconds since the Unix epoch. Every int64 is in range.
    static constexpr instant from_unix_ns(std::int64_t ns) noexcept {
        return instant(detail::floor_div(ns, nanos_per_day), detail::floor_mod(ns, nanos_per_day));
    }

    /// From a Unix day number (days since 1970-01-01, may be negative) and the
    /// nanoseconds elapsed in that day. Throws error(errc::range).
    static constexpr instant from_unix_day(std::int64_t unix_day, std::int64_t ns_of_day = 0) {
        if (unix_day < detail::min_unix_day || unix_day > detail::max_unix_day || ns_of_day < 0 ||
            ns_of_day >= nanos_per_day)
            throw error(errc::range);
        return instant(unix_day, ns_of_day);
    }

    /// From EMT fields. `day` counts from 0 and must exist in the week-year.
    static constexpr instant from_week_year_day(std::int64_t week_year, int day,
                                                std::int64_t ns_of_day = 0) {
        if (!detail::week_year_ok(week_year) || day < 0 || day >= detail::year_length(week_year))
            throw error(errc::range);
        return from_unix_day(detail::year_start(week_year) + day, ns_of_day);
    }

    /// From nanoseconds since the Unix epoch written as a decimal integer of any size
    /// ("-219331669874692564364"). Throws errc::syntax or errc::range.
    static instant from_unix_ns_string(std::string_view s) {
        const bool neg = detail::starts_with(s, "-");
        if (neg) s.remove_prefix(1);
        if (s.empty() || detail::digit_run(s) != s.size() || (s.size() > 1 && s[0] == '0') ||
            (neg && s == "0"))
            throw error(errc::syntax);
        std::int64_t q = 0, r = 0;  // long division of the magnitude by nanos_per_day
        for (char c : s) {
            r = r * 10 + (c - '0');
            q = q * 10 + r / nanos_per_day;
            r %= nanos_per_day;
            if (q > 4'000'000'000'000) throw error(errc::range);
        }
        if (!neg) return from_unix_day(q, r);
        return r == 0 ? from_unix_day(-q, 0) : from_unix_day(-q - 1, nanos_per_day - r);
    }

    /// The earliest and latest representable instants. The parentheses around the names
    /// keep <windows.h>'s min/max macros from expanding here; callers write instant::min()
    /// when NOMINMAX is defined, or (instant::min)() always.
    static constexpr instant(min)() noexcept { return instant(detail::min_unix_day, 0); }
    static constexpr instant(max)() noexcept {
        return instant(detail::max_unix_day, nanos_per_day - 1);
    }

    /// The current instant from the system clock.
    static instant now() { return from_time_point(std::chrono::system_clock::now()); }

    /// From any system_clock time_point (in C++20: any std::chrono::sys_time). Exact for
    /// resolutions of a nanosecond or coarser; finer ones are floored. Throws
    /// error(errc::range) beyond the EMT range.
    template <class Duration>
    static constexpr instant from_time_point(
        std::chrono::time_point<std::chrono::system_clock, Duration> tp) {
        static_assert(!std::chrono::treat_as_floating_point_v<typename Duration::rep>,
                      "EMT instants are never built from floating-point time (SPEC section 4.5)");
        // The same exact split as instant + duration: whole days first, so nothing overflows
        // (since - floor<days>(since) used to, for the earliest int64-nanosecond instant).
        return instant() + tp.time_since_epoch();
    }

    /// From a time_t holding POSIX seconds.
    static constexpr instant from_time_t(std::time_t t) {
        const auto sec = static_cast<std::int64_t>(t);
        return from_unix_day(detail::floor_div(sec, 86'400),
                             detail::floor_mod(sec, 86'400) * 1'000'000'000);
    }

    /// From a timespec holding POSIX seconds and 0 <= tv_nsec < 10^9.
    static constexpr instant from_timespec(const std::timespec& ts) {
        if (ts.tv_nsec < 0 || ts.tv_nsec >= 1'000'000'000) throw error(errc::range);
        const auto sec = static_cast<std::int64_t>(ts.tv_sec);
        return from_unix_day(detail::floor_div(sec, 86'400),
                             detail::floor_mod(sec, 86'400) * 1'000'000'000 +
                                 static_cast<std::int64_t>(ts.tv_nsec));
    }

    // ----- conversion -----

    /// Nanoseconds since the Unix epoch, or nullopt before 1677 or after 2262.
    constexpr std::optional<std::int64_t> unix_ns() const noexcept {
        constexpr std::int64_t max_day = 106'751;  // floor(INT64_MAX / nanos_per_day)
        constexpr std::int64_t last_ns = INT64_MAX - max_day * nanos_per_day;
        constexpr std::int64_t first_ns = nanos_per_day - last_ns - 1;
        if (day_ > max_day || (day_ == max_day && ns_ > last_ns)) return std::nullopt;
        if (day_ < -max_day - 1 || (day_ == -max_day - 1 && ns_ < first_ns)) return std::nullopt;
        // For the earliest day the product alone would overflow; add in a safe order.
        if (day_ < 0) return (day_ + 1) * nanos_per_day + (ns_ - nanos_per_day);
        return day_ * nanos_per_day + ns_;
    }

    /// Nanoseconds since the Unix epoch as a decimal string. Never overflows.
    std::string unix_ns_string() const {
        constexpr std::int64_t e11 = 100'000'000'000;  // nanos_per_day == 864 * e11
        std::int64_t hi = 0, lo = 0;
        std::string out;
        if (day_ >= 0) {
            hi = day_ * 864 + ns_ / e11;
            lo = ns_ % e11;
        } else {
            out.push_back('-');
            hi = -day_ * 864 - ns_ / e11;
            lo = ns_ % e11;
            if (lo > 0) {
                hi -= 1;
                lo = e11 - lo;
            }
        }
        if (hi == 0) {
            detail::append_uint(out, static_cast<std::uint64_t>(lo), 1);
        } else {
            detail::append_uint(out, static_cast<std::uint64_t>(hi), 1);
            detail::append_uint(out, static_cast<std::uint64_t>(lo), 11);
        }
        return out;
    }

    /// As a system_clock time_point of the given resolution, floored. Throws
    /// error(errc::range) if that type cannot hold the instant: nanoseconds reach only
    /// from 1677 to 2262, seconds cover the whole EMT range.
    template <class Duration = std::chrono::system_clock::duration>
    constexpr std::chrono::time_point<std::chrono::system_clock, Duration> to_time_point() const {
        using std::chrono::duration_cast;
        using std::chrono::seconds;
        using rep = typename Duration::rep;
        static_assert(!std::chrono::treat_as_floating_point_v<rep>,
                      "EMT instants are never converted to floating-point time (SPEC section 4.5)");
        using time_point = std::chrono::time_point<std::chrono::system_clock, Duration>;
        const std::int64_t sec = day_ * 86'400 + ns_ / 1'000'000'000;  // always fits
        if constexpr (std::ratio_less<typename Duration::period, std::ratio<1>>::value) {
            // Finer than seconds: converting the limits to seconds divides, so it is safe.
            // duration_cast truncates toward zero, so hi and lo are the whole seconds that
            // lie inside the type's range, and sec * ticks-per-second cannot overflow there.
            const auto hi = static_cast<std::int64_t>(duration_cast<seconds>(Duration::max()).count());
            const auto lo = static_cast<std::int64_t>(duration_cast<seconds>(Duration::min()).count());
            const std::int64_t sub_ns = ns_ % 1'000'000'000;
            if (sec > hi || sec < lo - (std::is_signed_v<rep> ? 1 : 0)) throw error(errc::range);
            if (sec < lo) {
                // One second below the lowest whole second the type holds: count back from lo.
                const Duration whole = duration_cast<Duration>(seconds(lo));
                const Duration back = std::chrono::floor<Duration>(std::chrono::nanoseconds(sub_ns - 1'000'000'000));
                if (whole < Duration::min() - back) throw error(errc::range);  // back <= 0
                return time_point(whole + back);
            }
            const Duration whole = duration_cast<Duration>(seconds(sec));
            const Duration sub = std::chrono::floor<Duration>(std::chrono::nanoseconds(sub_ns));
            if (whole > Duration::max() - sub) throw error(errc::range);  // sub >= 0
            return time_point(whole + sub);
        } else {
            // Seconds or coarser: flooring the whole seconds divides, so it is safe; the
            // sub-second part cannot change the floor.
            using wide = std::chrono::duration<std::int64_t, typename Duration::period>;
            const std::int64_t count = std::chrono::floor<wide>(seconds(sec)).count();
            if (count > static_cast<std::int64_t>(Duration::max().count()) ||
                count < static_cast<std::int64_t>(Duration::min().count()))
                throw error(errc::range);
            return time_point(Duration(static_cast<rep>(count)));
        }
    }

    /// POSIX seconds, floored. Where time_t is narrower than 64 bits (32-bit time_t ends
    /// in 2038), throws error(errc::range) if it cannot hold the instant.
    constexpr std::time_t to_time_t() const {
        const std::int64_t sec = day_ * 86'400 + ns_ / 1'000'000'000;  // always fits
        if constexpr (sizeof(std::time_t) < sizeof(std::int64_t)) {
            if (sec > static_cast<std::int64_t>(std::numeric_limits<std::time_t>::max()) ||
                sec < static_cast<std::int64_t>(std::numeric_limits<std::time_t>::min()))
                throw error(errc::range);
        }
        return static_cast<std::time_t>(sec);
    }

    /// POSIX seconds and nanoseconds. Exact; throws as to_time_t does.
    constexpr std::timespec to_timespec() const {
        std::timespec ts{};
        ts.tv_sec = to_time_t();
        ts.tv_nsec = static_cast<decltype(ts.tv_nsec)>(ns_ % 1'000'000'000);
        return ts;
    }

#if EMT_CPLUSPLUS >= 202002L
    /// C++20: from any std::chrono::sys_time.
    template <class Duration>
    static constexpr instant from_sys_time(std::chrono::sys_time<Duration> tp) {
        return from_time_point(tp);
    }

    /// C++20: as a std::chrono::sys_time; see to_time_point.
    template <class Duration = std::chrono::nanoseconds>
    constexpr std::chrono::sys_time<Duration> to_sys_time() const {
        return to_time_point<Duration>();
    }
#endif

    // ----- fields -----

    /// The day number counted from 1970-01-01 (negative before it).
    constexpr std::int64_t unix_day() const noexcept { return day_; }
    /// Nanoseconds since the day began at 00:00 UTC, 0 <= ns_of_day < nanos_per_day.
    constexpr std::int64_t ns_of_day() const noexcept { return ns_; }
    /// The whole Modified Julian Date.
    constexpr std::int64_t mjd_day() const noexcept { return day_ + mjd_unix_epoch; }
    /// 0 = Monday ... 6 = Sunday.
    constexpr int weekday() const noexcept {
        return static_cast<int>(detail::weekday_of_unix_day(day_));
    }
    /// The ISO 8601 week-numbering year. NOT the Gregorian year.
    constexpr std::int64_t week_year() const noexcept {
        return detail::civil_year(day_ - detail::weekday_of_unix_day(day_) + 3);
    }
    /// Day of the week-year, counting from 0 (0-363, or 0-370 in a long year).
    constexpr int day() const noexcept {
        return static_cast<int>(day_ - detail::year_start(week_year()));
    }
    /// Week of the week-year, counting from 0. The ISO week number is week() + 1.
    constexpr int week() const noexcept { return day() / 7; }
    /// The 91-day quarter, 0-3; 4 means the leap week, which belongs to no quarter.
    constexpr int quarter() const noexcept { return day() / 91; }
    /// Whether the instant falls in the leap week (days 364-370).
    constexpr bool leap_week() const noexcept { return day() >= 364; }
    /// Whether the instant's week-year has 371 days.
    constexpr bool long_year() const noexcept { return detail::year_length(week_year()) == 371; }

    /// Every field at once.
    constexpr emt::fields fields() const noexcept {
        const std::int64_t wd = detail::weekday_of_unix_day(day_);
        const std::int64_t wy = detail::civil_year(day_ - wd + 3);  // this week's Thursday
        const int d = static_cast<int>(day_ - detail::year_start(wy));
        return {wy, d, ns_, static_cast<int>(wd), d / 7, d / 91, d >= 364,
                detail::year_length(wy) == 371, day_ + mjd_unix_epoch};
    }

    /// The ISO 8601 week number, 1-53 (= week() + 1). For display.
    constexpr int iso_week() const noexcept { return week() + 1; }
    /// 1 = Monday ... 7 = Sunday (= weekday() + 1). For display.
    constexpr int iso_weekday() const noexcept { return weekday() + 1; }
    /// The quarter for display, 1-4; nullopt in the leap week, which belongs to no quarter.
    constexpr std::optional<int> quarter_number() const noexcept {
        const int d = day();
        return d >= 364 ? std::nullopt : std::optional<int>(d / 91 + 1);
    }
    /// The week of the quarter for display, 1-13; nullopt in the leap week.
    constexpr std::optional<int> week_of_quarter() const noexcept {
        const int d = day();
        return d >= 364 ? std::nullopt : std::optional<int>(d % 91 / 7 + 1);
    }
    /// "Monday" ... "Sunday".
    constexpr std::string_view weekday_name() const noexcept { return weekday_names[weekday()]; }
    /// The four-week moon for display, 1-13 (draft 7); nullopt in the leap week.
    constexpr std::optional<int> moon() const noexcept {
        const int d = day();
        return d >= 364 ? std::nullopt : std::optional<int>(d / 28 + 1);
    }
    /// The day of the moon, 1-28; nullopt in the leap week. Every moon begins on a Monday.
    constexpr std::optional<int> day_of_moon() const noexcept {
        const int d = day();
        return d >= 364 ? std::nullopt : std::optional<int>(d % 28 + 1);
    }
    /// Every 1-based display label at once (SPEC section 3a).
    constexpr emt::labels labels() const {
        const emt::fields f = fields();
        return labels_of(f.week_year, f.day);
    }
    /// The instant's day written out in English: "the 11th Thursday of Q4 2026", ...
    std::string words(words_style style = words_style::quarter) const {
        const emt::fields f = fields();
        return emt::words(f.week_year, f.day, style);
    }

    /// The thousandths of the day elapsed, 0-999, truncated: the digits of the time alone.
    constexpr int milliday() const noexcept { return static_cast<int>(ns_ / (nanos_per_day / 1'000)); }
    /// The spoken English form of the time of day, e.g. "five thirty-four E M T".
    std::string spoken() const { return emt::spoken(milliday()); }

    // ----- formatting (fractions are TRUNCATED, never rounded) -----

    /// Any form. Throws error(errc::precision) if `precision` is not allowed for it.
    std::string format(form f, int precision) const {
        std::string out;
        switch (f) {
        case form::stamp: append_stamp(out, "@", precision, true); break;
        case form::date: append_stamp(out, "@", 0, true); break;
        case form::restricted: append_stamp(out, "emt", precision, true); break;
        case form::url: append_stamp(out, "%40", precision, true); break;
        case form::short_stamp: append_stamp(out, "@", precision, false); break;
        case form::time: {
            detail::check_precision(precision, 3);
            std::string all;
            detail::append_frac(all, ns_, nanos_per_day, precision);
            out.append(all, 0, 3);
            if (precision > 3) {
                out.push_back('.');
                out.append(all, 3, std::string::npos);
            }
            out += "emt";
            break;
        }
        case form::clock:
            detail::check_precision(precision, 1);
            out.push_back('.');
            detail::append_frac(out, ns_, nanos_per_day, precision);
            break;
        case form::mjd: append_mjd(out, precision); break;
        default: throw error(errc::syntax);
        }
        return out;
    }

    /// "2026@346.53412". precision 0 gives the date alone.
    std::string stamp(int precision = 5) const { return format(form::stamp, precision); }
    /// "2026@346".
    std::string date() const { return format(form::date, 0); }
    /// "2026emt346.53412": the only fallback where '@' is not allowed.
    std::string restricted(int precision = 5) const { return format(form::restricted, precision); }
    /// "2026%40346.53412" for a URL path or query. Never place a stamp directly after
    /// "//": "http://2026@046.534/" is user 2026 at host 38.0.2.22.
    std::string url(int precision = 5) const { return format(form::url, precision); }
    /// "@346.534": DISPLAY ONLY (the year is implied). Never stored or parsed.
    std::string short_stamp(int precision = 3) const { return format(form::short_stamp, precision); }
    /// The time alone: "534emt" for precision 3, "534.12emt" for precision 5.
    std::string time(int precision = 3) const { return format(form::time, precision); }
    /// ".534": clock faces only.
    std::string clock(int precision = 3) const { return format(form::clock, precision); }
    /// "mjd61384.53412": the Modified Julian Date, truncated toward minus infinity.
    std::string mjd(int precision = 5) const { return format(form::mjd, precision); }

    // ----- arithmetic -----

    /// The instant n days later (earlier if negative), same time of day. Throws errc::range.
    constexpr instant plus_days(std::int64_t n) const {
        constexpr std::int64_t span = std::int64_t{1} << 50;  // far beyond the EMT range
        if (n > span || n < -span) throw error(errc::range);
        return from_unix_day(day_ + n, ns_);
    }

    /// The same day number and time of day n week-years on. A leap-week day (364-370)
    /// landing in a short year becomes day 363, or throws with overflow::error.
    constexpr instant plus_years(std::int64_t n, overflow mode = overflow::clamp) const {
        const emt::fields f = fields();
        const week_year_day r = emt::plus_years(f.week_year, f.day, n, mode);
        return from_week_year_day(r.week_year, r.day, ns_);
    }

    /// The instant at which this day began (fraction .000).
    constexpr instant start_of_day() const noexcept { return instant(day_, 0); }

    /// i + d for any integer <chrono> duration: std::chrono::nanoseconds, seconds, hours,
    /// emt::days, weeks, millidays, microdays, ... The duration is split into whole days and
    /// nanoseconds in its own unit before anything is multiplied, so a large count in a coarse
    /// unit (emt::days(200000)) is exact instead of overflowing on the way to nanoseconds.
    /// Units finer than a nanosecond are floored. Throws error(errc::range) beyond the EMT
    /// range; it never wraps.
    template <class Rep, class Period>
    friend constexpr instant operator+(const instant& i, std::chrono::duration<Rep, Period> d) {
        return i.shifted(d, false);
    }
    template <class Rep, class Period>
    friend constexpr instant operator+(std::chrono::duration<Rep, Period> d, const instant& i) {
        return i.shifted(d, false);
    }
    template <class Rep, class Period>
    friend constexpr instant operator-(const instant& i, std::chrono::duration<Rep, Period> d) {
        return i.shifted(d, true);
    }
    template <class Rep, class Period>
    constexpr instant& operator+=(std::chrono::duration<Rep, Period> d) { return *this = shifted(d, false); }
    template <class Rep, class Period>
    constexpr instant& operator-=(std::chrono::duration<Rep, Period> d) { return *this = shifted(d, true); }

    /// a - b in nanoseconds. Throws error(errc::range) if the difference does not fit in
    /// int64 nanoseconds (about 292 years); use days_between for larger spans.
    friend constexpr std::chrono::nanoseconds operator-(const instant& a, const instant& b) {
        std::int64_t dd = a.day_ - b.day_, dn = a.ns_ - b.ns_;
        // Give both parts the same sign so that no intermediate value overflows needlessly.
        if (dd > 0 && dn < 0) {
            --dd;
            dn += nanos_per_day;
        } else if (dd < 0 && dn > 0) {
            ++dd;
            dn -= nanos_per_day;
        }
        constexpr std::int64_t max_day = 106'751;  // floor(INT64_MAX / nanos_per_day)
        if (dd > max_day || dd < -max_day) throw error(errc::range);
        const std::int64_t p = dd * nanos_per_day;
        if ((dn > 0 && p > INT64_MAX - dn) || (dn < 0 && p < INT64_MIN - dn)) throw error(errc::range);
        return std::chrono::nanoseconds(p + dn);
    }

    /// The number of day boundaries from b to a (a's Unix day minus b's). Never overflows.
    friend constexpr days days_between(const instant& a, const instant& b) noexcept {
        return days(a.day_ - b.day_);
    }

    friend constexpr bool operator==(const instant& a, const instant& b) noexcept {
        return a.day_ == b.day_ && a.ns_ == b.ns_;
    }
    friend constexpr bool operator!=(const instant& a, const instant& b) noexcept { return !(a == b); }
    friend constexpr bool operator<(const instant& a, const instant& b) noexcept {
        return a.day_ < b.day_ || (a.day_ == b.day_ && a.ns_ < b.ns_);
    }
    friend constexpr bool operator>(const instant& a, const instant& b) noexcept { return b < a; }
    friend constexpr bool operator<=(const instant& a, const instant& b) noexcept { return !(b < a); }
    friend constexpr bool operator>=(const instant& a, const instant& b) noexcept { return !(a < b); }

private:
    constexpr instant(std::int64_t day, std::int64_t ns) noexcept : day_(day), ns_(ns) {}

    template <class Rep, class Period>
    constexpr instant shifted(std::chrono::duration<Rep, Period> d, bool subtract) const {
        const detail::split_t s = detail::split(d);
        if (!s.ok || s.days > static_cast<std::uint64_t>(detail::max_span_days)) throw error(errc::range);
        std::int64_t dd = static_cast<std::int64_t>(s.days), ns = s.ns;
        if (s.neg != subtract) {
            // Moving back: floor, so a sub-nanosecond remainder takes one more nanosecond.
            if (s.inexact && ++ns == nanos_per_day) {
                ns = 0;
                ++dd;
            }
            dd = -dd;
            ns = -ns;
        }
        std::int64_t day = day_ + dd, n = ns_ + ns;
        if (n >= nanos_per_day) {
            n -= nanos_per_day;
            ++day;
        } else if (n < 0) {
            n += nanos_per_day;
            --day;
        }
        return from_unix_day(day, n);
    }

    void append_stamp(std::string& out, std::string_view sep, int precision, bool with_year) const {
        detail::check_precision(precision, 0);
        const emt::fields f = fields();
        if (with_year) {
            if (f.week_year < 0) out.push_back('-');
            detail::append_uint(out, static_cast<std::uint64_t>(f.week_year < 0 ? -f.week_year : f.week_year), 4);
        }
        out.append(sep);
        detail::append_uint(out, static_cast<std::uint64_t>(f.day), 3);
        if (precision > 0) {
            out.push_back('.');
            detail::append_frac(out, ns_, nanos_per_day, precision);
        }
    }

    void append_mjd(std::string& out, int precision) const {
        // The MJD is a real number truncated toward minus infinity: with M the whole MJD
        // day and F the truncated fraction digits, the value is M + 0.F. For negative M
        // that is written -(|M| - 0.F), which needs a borrow whenever F is not zero.
        detail::check_precision(precision, 0);
        std::int64_t m = day_ + mjd_unix_epoch;
        std::string frac;
        const bool nonzero = detail::append_frac(frac, ns_, nanos_per_day, precision);
        out += "mjd";
        if (m < 0) {
            out.push_back('-');
            m = -m;
            if (nonzero) {
                --m;
                // frac = 10^precision - frac, digit by digit (ten's complement).
                std::size_t k = frac.size() - 1;
                while (frac[k] == '0') --k;
                frac[k] = static_cast<char>('0' + (10 - (frac[k] - '0')));
                while (k-- > 0) frac[k] = static_cast<char>('0' + (9 - (frac[k] - '0')));
            }
        }
        detail::append_uint(out, static_cast<std::uint64_t>(m), 1);
        if (precision > 0) {
            out.push_back('.');
            out += frac;
        }
    }

    std::int64_t day_ = 0;  // Unix day: floor(unix_ns / nanos_per_day)
    std::int64_t ns_ = 0;   // nanoseconds of the day, 0 <= ns_ < nanos_per_day
};

/// Declared here as well so that the qualified name emt::days_between is found.
constexpr days days_between(const instant& a, const instant& b) noexcept;

/// Writes the stamp with the default 5 fraction digits.
template <class CharT, class Traits>
std::basic_ostream<CharT, Traits>& operator<<(std::basic_ostream<CharT, Traits>& os, const instant& i) {
    for (char c : i.stamp()) os << os.widen(c);
    return os;
}

// ---------- parsing (strict) ----------

namespace detail {

struct parsed {
    bool ok;
    errc code;
    instant value;
};

constexpr parsed parse_failed(errc c) noexcept { return {false, c, instant{}}; }

constexpr parsed make_day(std::int64_t unix_day, std::int64_t ns) noexcept {
    if (unix_day < min_unix_day || unix_day > max_unix_day) return parse_failed(errc::range);
    return {true, errc::syntax, instant::from_unix_day(unix_day, ns)};
}

constexpr parsed parse_stamp(std::string_view s, bool url) noexcept {
    const bool neg = starts_with(s, "-");
    if (neg) s.remove_prefix(1);
    const std::size_t n = digit_run(s);
    if (n < 4) return parse_failed(errc::syntax);
    const std::string_view year = s.substr(0, n);
    s.remove_prefix(n);
    if (starts_with(s, "@"))
        s.remove_prefix(1);
    else if (url && starts_with(s, "%40"))
        s.remove_prefix(3);
    else if (starts_with(s, "emt"))
        s.remove_prefix(3);
    else
        return parse_failed(errc::syntax);
    if (digit_run(s) < 3) return parse_failed(errc::syntax);
    const std::string_view day = s.substr(0, 3);
    std::string_view frac;
    if (!optional_fraction(s.substr(3), max_precision, frac)) return parse_failed(errc::syntax);
    if ((n > 4 && year[0] == '0') || (neg && all_zero(year)))
        return parse_failed(errc::syntax);  // non-canonical year
    if (n > 9) return parse_failed(errc::range);
    const std::int64_t y = neg ? -static_cast<std::int64_t>(small_int(year))
                               : static_cast<std::int64_t>(small_int(year));
    const std::int64_t d = static_cast<std::int64_t>(small_int(day));
    if (d >= year_length(y)) return parse_failed(errc::range);
    return make_day(year_start(y) + d, frac_to_ns(frac));
}

constexpr parsed parse_mjd(std::string_view s) noexcept {
    s.remove_prefix(starts_with(s, "MJD ") ? 4 : 3);
    const bool neg = starts_with(s, "-");
    if (neg) s.remove_prefix(1);
    const std::size_t n = digit_run(s);
    if (n == 0) return parse_failed(errc::syntax);
    const std::string_view whole = s.substr(0, n);
    std::string_view frac;
    if (!optional_fraction(s.substr(n), max_precision, frac) || (n > 1 && whole[0] == '0'))
        return parse_failed(errc::syntax);
    if (neg && all_zero(whole) && all_zero(frac)) return parse_failed(errc::syntax);  // negative zero
    if (n > 15) return parse_failed(errc::range);
    const std::int64_t m = static_cast<std::int64_t>(small_int(whole));
    if (!neg) return make_day(m - mjd_unix_epoch, frac_to_ns(frac));
    std::int64_t ns = frac_to_ns_negative(frac);
    std::int64_t day = -m - mjd_unix_epoch;
    if (ns > 0) {
        --day;
        ns = nanos_per_day - ns;
    }
    return make_day(day, ns);
}

constexpr parsed parse_any(std::string_view s, bool url) noexcept {
    if (starts_with(s, "mjd") || starts_with(s, "MJD")) return parse_mjd(s);
    return parse_stamp(s, url);
}

}  // namespace detail

/// Parses a stamp ("2026@346.534"), a date ("2026@346"), the restricted form
/// ("2026emt346.534") or a labelled day count ("mjd61384.534", "MJD 61384.534") and
/// returns the earliest nanosecond inside the interval it names (for up to 11 fraction
/// digits that is exactly the interval's start), so parse(t.stamp(p)) == t for p >= 14
/// and a parsed string formats back to itself. Returns nullopt on any error.
///
/// Parsing is strict: the whole string must match, with no surrounding white space, no
/// sign on non-negative years, ASCII digits only, and the day must exist in that
/// week-year. The short form ("@346.534"), the clock form (".534"), a time alone
/// ("534emt") and the URL form (see parse_url) are rejected.
constexpr std::optional<instant> try_parse(std::string_view s) noexcept {
    const detail::parsed p = detail::parse_any(s, false);
    return p.ok ? std::optional<instant>(p.value) : std::nullopt;
}

/// As try_parse, but throws error(errc::syntax) or error(errc::range).
constexpr instant parse(std::string_view s) {
    const detail::parsed p = detail::parse_any(s, false);
    if (!p.ok) throw error(p.code);
    return p.value;
}

/// try_parse that also accepts the URL spelling "2026%40346.534".
constexpr std::optional<instant> try_parse_url(std::string_view s) noexcept {
    const detail::parsed p = detail::parse_any(s, true);
    return p.ok ? std::optional<instant>(p.value) : std::nullopt;
}

/// parse that also accepts the URL spelling "2026%40346.534".
constexpr instant parse_url(std::string_view s) {
    const detail::parsed p = detail::parse_any(s, true);
    if (!p.ok) throw error(p.code);
    return p.value;
}

/// Parses a time alone ("534emt", "534.12emt", or the prose form "534 EMT") into
/// nanoseconds since the start of the day (the earliest nanosecond inside the named
/// interval). A time alone is not an instant.
constexpr std::optional<std::int64_t> try_parse_time(std::string_view s) noexcept {
    if (detail::ends_with(s, " EMT"))
        s.remove_suffix(4);
    else if (detail::ends_with(s, "emt"))
        s.remove_suffix(3);
    else
        return std::nullopt;
    if (detail::digit_run(s) < 3) return std::nullopt;
    std::string_view decimals;
    if (!detail::optional_fraction(s.substr(3), max_precision - 3, decimals)) return std::nullopt;
    char digits[max_precision] = {};
    std::size_t n = 0;
    for (char c : s.substr(0, 3)) digits[n++] = c;
    for (char c : decimals) digits[n++] = c;
    return detail::frac_to_ns(std::string_view(digits, n));
}

/// As try_parse_time, but throws error(errc::syntax).
constexpr std::int64_t parse_time(std::string_view s) {
    const std::optional<std::int64_t> ns = try_parse_time(s);
    if (!ns) throw error(errc::syntax);
    return *ns;
}

/// Whether s is a valid stamp or date in the '@' form ("2026@346.534").
///
/// A stamp has the shape of an e-mail address and of user@host, and e-mail validators
/// accept it. Check this first wherever text is classified as an address, a host or a
/// mention, and never auto-link a stamp (SPEC section 4).
constexpr bool is_stamp(std::string_view s) noexcept {
    return s.find('@') != std::string_view::npos && detail::parse_stamp(s, false).ok;
}

// ---------- reading dates in words, and recurrences (SPEC section 3a) ----------

namespace detail {

struct words_parsed {
    bool ok;
    errc code;
    calendar_day value;
};

constexpr words_parsed words_failed(errc c) noexcept { return {false, c, {0, 0}}; }

constexpr bool eat(std::string_view& s, std::string_view literal) noexcept {
    if (!starts_with(s, literal)) return false;
    s.remove_prefix(literal.size());
    return true;
}

/// A weekday name -> 0-6, or -1.
constexpr int eat_weekday(std::string_view& s) noexcept {
    for (int k = 0; k < 7; ++k)
        if (eat(s, weekday_names[k])) return k;
    return -1;
}

/// [1-9][0-9]? -> 1-99, or -1.
constexpr int eat_small(std::string_view& s) noexcept {
    if (s.empty() || s[0] < '1' || s[0] > '9') return -1;
    int v = s[0] - '0';
    s.remove_prefix(1);
    if (!s.empty() && is_digit(s[0])) {
        v = v * 10 + (s[0] - '0');
        s.remove_prefix(1);
    }
    return v;
}

/// -?[0-9]{4,} -> the text of the year, or empty.
constexpr std::string_view eat_year(std::string_view& s) noexcept {
    const std::size_t sign = starts_with(s, "-") ? 1 : 0;
    const std::size_t n = digit_run(s.substr(sign));
    if (n < 4) return {};
    const std::string_view y = s.substr(0, sign + n);
    s.remove_prefix(sign + n);
    return y;
}

/// The ordinal suffix that belongs to n.
constexpr std::string_view ordinal_suffix(int n) noexcept {
    const int h = n % 100, t = n % 10;
    return (h >= 10 && h <= 20) ? "th" : t == 1 ? "st" : t == 2 ? "nd" : t == 3 ? "rd" : "th";
}

constexpr words_parsed parse_words(std::string_view s) noexcept {
    std::string_view year;
    std::int64_t day = 0;
    if (eat(s, "the ")) {
        // the N(st|nd|rd|th) Weekday of (Q[1-4] YEAR | Season YEAR | YEAR)
        const int n = eat_small(s);
        if (n < 0 || s.size() < 2) return words_failed(errc::syntax);
        const std::string_view suffix = s.substr(0, 2);
        if (suffix != "st" && suffix != "nd" && suffix != "rd" && suffix != "th") return words_failed(errc::syntax);
        s.remove_prefix(2);
        if (!eat(s, " ")) return words_failed(errc::syntax);
        const int w = eat_weekday(s);
        if (w < 0 || !eat(s, " of ")) return words_failed(errc::syntax);
        int q = -1;
        if (eat(s, "Q")) {
            if (s.empty() || s[0] < '1' || s[0] > '4') return words_failed(errc::syntax);
            q = s[0] - '1';
            s.remove_prefix(1);
            if (!eat(s, " ")) return words_failed(errc::syntax);
        } else {
            for (int k = 0; k < 4 && q < 0; ++k)
                if (eat(s, season_names[k])) q = k;
            if (q < 0 && eat(s, "Autumn")) q = 3;
            if (q >= 0 && !eat(s, " ")) return words_failed(errc::syntax);
        }
        year = eat_year(s);
        if (year.empty() || !s.empty() || suffix != ordinal_suffix(n)) return words_failed(errc::syntax);
        if (q < 0) {
            day = (n - 1) * 7 + w;
        } else {
            if (n > 13) return words_failed(errc::range);  // a quarter has 13 weeks
            day = q * 91 + (n - 1) * 7 + w;
        }
    } else if (eat(s, "moon ")) {
        // moon N, day M, YEAR
        const int mo = eat_small(s);
        if (mo < 0 || !eat(s, ", day ")) return words_failed(errc::syntax);
        const int dm = eat_small(s);
        if (dm < 0 || !eat(s, ", ")) return words_failed(errc::syntax);
        year = eat_year(s);
        if (year.empty() || !s.empty()) return words_failed(errc::syntax);
        if (mo > 13 || dm > 28) return words_failed(errc::range);  // 13 moons of 28 days
        day = (mo - 1) * 28 + dm - 1;
    } else if (eat(s, "leap ")) {
        // leap Weekday YEAR
        const int w = eat_weekday(s);
        if (w < 0 || !eat(s, " ")) return words_failed(errc::syntax);
        year = eat_year(s);
        if (year.empty() || !s.empty()) return words_failed(errc::syntax);
        day = 364 + w;
    } else if (const int w = eat_weekday(s); w >= 0) {
        // Weekday of week N, YEAR
        if (!eat(s, " of week ")) return words_failed(errc::syntax);
        const int n = eat_small(s);
        if (n < 0 || !eat(s, ", ")) return words_failed(errc::syntax);
        year = eat_year(s);
        if (year.empty() || !s.empty()) return words_failed(errc::syntax);
        day = (n - 1) * 7 + w;
    } else {
        // YEAR day DDD
        year = eat_year(s);
        if (year.empty() || !eat(s, " day ") || s.size() != 3 || digit_run(s) != 3) return words_failed(errc::syntax);
        day = static_cast<std::int64_t>(small_int(s));
    }
    const bool neg = year[0] == '-';
    const std::string_view digits = year.substr(neg ? 1 : 0);
    if ((neg && all_zero(digits)) || (digits.size() > 4 && digits[0] == '0'))
        return words_failed(errc::syntax);  // non-canonical year
    if (digits.size() > 9) return words_failed(errc::range);
    const std::int64_t y = neg ? -static_cast<std::int64_t>(small_int(digits)) : static_cast<std::int64_t>(small_int(digits));
    if (day >= year_length(y)) return words_failed(errc::range);  // no such day in that week-year
    return {true, errc::syntax, {y, static_cast<int>(day)}};
}

}  // namespace detail

/// Reads exactly the forms that words() writes, except the display line: "2026 day 346",
/// "the 11th Thursday of Q4 2026", "the 11th Thursday of Fall 2026" (or "Autumn"),
/// "the 50th Thursday of 2026", "Thursday of week 50, 2026", "leap Thursday 2026".
/// Strict: exact casing and single spaces, the ordinal suffix that belongs to the number,
/// no surrounding white space, and the day must exist in that week-year. Free-form
/// natural language is out of scope. Returns nullopt on any error.
constexpr std::optional<calendar_day> try_parse_words(std::string_view s) noexcept {
    const detail::words_parsed p = detail::parse_words(s);
    return p.ok ? std::optional<calendar_day>(p.value) : std::nullopt;
}

/// As try_parse_words, but throws error(errc::syntax), or error(errc::range) for a day
/// that does not exist ("leap Thursday 2025") or a year beyond the supported range.
constexpr calendar_day parse_words(std::string_view s) {
    const detail::words_parsed p = detail::parse_words(s);
    if (!p.ok) throw error(p.code);
    return p.value;
}

/// The day number (from 0) of the nth given weekday (iso_weekday 1 = Monday ... 7 = Sunday)
/// of a quarter (1-4). n is 1-13, or -1...-13 counting from the end: the last Friday of a
/// quarter is its 13th. The answer is the same in every week-year ("every third Monday of
/// the quarter" is days 014, 105, 196, 287). Throws error(errc::range).
constexpr int nth_weekday_of_quarter(std::int64_t week_year, int quarter_number, int n, int iso_weekday) {
    if (!detail::week_year_ok(week_year) || quarter_number < 1 || quarter_number > 4 || iso_weekday < 1 ||
        iso_weekday > 7 || n == 0 || n < -13 || n > 13)
        throw error(errc::range);
    const int week = n > 0 ? n - 1 : 13 + n;
    return (quarter_number - 1) * 91 + week * 7 + iso_weekday - 1;
}

/// The day number (from 0) of the nth given weekday of a week-year: n is 1-52 (1-53 in a
/// long year), or negative counting from the end. Throws error(errc::range).
constexpr int nth_weekday_of_year(std::int64_t week_year, int n, int iso_weekday) {
    if (!detail::week_year_ok(week_year)) throw error(errc::range);
    const int count = static_cast<int>(detail::year_length(week_year) / 7);  // 52 or 53 weeks
    if (iso_weekday < 1 || iso_weekday > 7 || n == 0 || n < -count || n > count) throw error(errc::range);
    const int week = n > 0 ? n - 1 : count + n;
    return week * 7 + iso_weekday - 1;
}

/// The start (00:00 UTC) of the next nth-weekday-of-the-quarter strictly after `after`:
/// next_quarterly(t, 3, 1) is the next "third Monday of the quarter". Throws
/// error(errc::range) for bad arguments or beyond the EMT range.
constexpr instant next_quarterly(const instant& after, int n, int iso_weekday) {
    const std::int64_t y = after.week_year();
    for (std::int64_t yy = y; yy <= y + 1; ++yy)
        for (int q = 1; q <= 4; ++q) {
            const instant t = instant::from_week_year_day(yy, nth_weekday_of_quarter(yy, q, n, iso_weekday));
            if (t > after) return t;
        }
    throw error(errc::range);  // unreachable: the first one of the next year is always later
}

// ---------- durations ----------

/// Units for writing durations. Decidays and centidays are always written as words.
enum class unit {
    d,   ///< days, "d"
    dd,  ///< decidays, "dd" (draft 7)
    cd,  ///< centidays, "cd" (draft 7)
    md,  ///< millidays, "md"
    ud,  ///< microdays, "ud" (the micro sign is never emitted)
};

/// One row of the unit table of SPEC section 3b.
struct unit_info {
    std::string_view name;            ///< "DAY", "DECIDAY", ...
    std::string_view symbol;          ///< "d", "dd", "cd", "md", "ud"
    std::chrono::nanoseconds size;    ///< DAY, DECIDAY, ...
    emt::unit unit;
    std::string_view formal_one;      ///< "day", "deciday", ...
    std::string_view formal_many;     ///< "days", "decidays", ...
    std::string_view everyday;        ///< "day"/"days", "deci", "centi", "milli", "micro" (no plural)
};

/// The five units, largest first.
inline constexpr unit_info units[5] = {
    {"DAY", "d", DAY, unit::d, "day", "days", "day"},
    {"DECIDAY", "dd", DECIDAY, unit::dd, "deciday", "decidays", "deci"},
    {"CENTIDAY", "cd", CENTIDAY, unit::cd, "centiday", "centidays", "centi"},
    {"MILLIDAY", "md", MILLIDAY, unit::md, "milliday", "millidays", "milli"},
    {"MICRODAY", "ud", MICRODAY, unit::ud, "microday", "microdays", "micro"},
};

/// The row of `units` for a unit.
constexpr const unit_info& info(unit u) noexcept { return units[static_cast<int>(u)]; }

namespace detail {

/// The number part of format_duration: truncated toward zero, `precision` decimals.
template <class Rep, class Period>
std::string duration_number(std::chrono::duration<Rep, Period> d, unit u, int precision) {
    check_precision(precision, 0);
    const split_t s = split(d);
    const std::uint64_t k = static_cast<std::uint64_t>(nanos_per_day / info(u).size.count());
    if (!s.ok || s.days > (UINT64_MAX - k) / k) throw error(errc::range);
    const std::int64_t per = info(u).size.count();
    const std::uint64_t whole = s.days * k + static_cast<std::uint64_t>(s.ns / per);
    std::string frac;
    const bool nonzero = append_frac(frac, s.ns % per, per, precision) || whole != 0;
    std::string out;
    if (s.neg && nonzero) out.push_back('-');
    append_uint(out, whole, 1);
    if (precision > 0) {
        out.push_back('.');
        out += frac;
    }
    return out;
}

}  // namespace detail

/// Writes a duration in decimal days ("0.062d"), decidays ("0.6dd"), centidays ("6.25cd"),
/// millidays ("62.5md") or microdays ("62500ud") with `precision` fraction digits (0-18),
/// truncated toward zero. Takes any integer <chrono> duration and is exact for all of them
/// (emt::days(200000) is "200000.000d"; nothing is first squeezed into int64 nanoseconds).
/// Throws error(errc::precision), or error(errc::range) for a magnitude beyond 2^62 days.
template <class Rep, class Period>
std::string format_duration(std::chrono::duration<Rep, Period> d, unit u = unit::d, int precision = 3) {
    std::string out = detail::duration_number(d, u, precision);
    out += info(u).symbol;
    return out;
}

/// The two styles of SPEC section 3b's durations in words.
enum class duration_style {
    everyday,  ///< the spec's "short" style: "2 centi", "1 deci", "3 days" (deci/centi/milli/micro have no plural)
    formal,    ///< "2 centidays", "1 deciday", "3 days"
};

/// The unit duration_words picks for `auto`: the largest one of which the duration holds at
/// least one whole (d, dd, cd, md), else microdays.
template <class Rep, class Period>
constexpr unit auto_unit(std::chrono::duration<Rep, Period> d) {
    const detail::split_t s = detail::split(d);
    if (!s.ok || s.days > 0) return unit::d;
    for (const unit_info& i : units)
        if (s.ns >= i.size.count()) return i.unit;
    return unit::ud;
}

/// A duration in words: the number exactly as format_duration writes it, a space, then the
/// unit's name, singular only when the number is exactly "1" or "-1": "2 centi",
/// "1 deciday", "0.5 days", "1.0 days". Throws as format_duration does.
template <class Rep, class Period>
std::string duration_words(std::chrono::duration<Rep, Period> d, unit u, duration_style style = duration_style::everyday,
                           int precision = 0) {
    std::string out = detail::duration_number(d, u, precision);
    const unit_info& i = info(u);
    const bool one = out == "1" || out == "-1";
    out.push_back(' ');
    if (style == duration_style::formal || u == unit::d)
        out += one ? i.formal_one : i.formal_many;
    else
        out += i.everyday;
    return out;
}

/// duration_words with the unit chosen automatically (auto_unit): 30 minutes is "2 centi",
/// 3 hours "1 deci", 36 hours "1 day".
template <class Rep, class Period>
std::string duration_words(std::chrono::duration<Rep, Period> d, duration_style style = duration_style::everyday,
                           int precision = 0) {
    return duration_words(d, auto_unit(d), style, precision);
}

namespace detail {

struct parsed_duration {
    bool ok;
    errc code;
    std::int64_t ns;
};

/// Nanoseconds per unit as 864 x 10^e, so that everything stays inside 64 bits.
constexpr int unit_exponent(unit u) noexcept {
    return u == unit::d ? 11 : u == unit::dd ? 10 : u == unit::cd ? 9 : u == unit::md ? 8 : 5;
}

constexpr parsed_duration parse_duration_number(std::string_view s, int e) noexcept;

constexpr parsed_duration parse_duration(std::string_view s) noexcept {
    int e = 0;
    if (ends_with(s, "dd")) {
        s.remove_suffix(2);
        e = 10;
    } else if (ends_with(s, "cd")) {
        s.remove_suffix(2);
        e = 9;
    } else if (ends_with(s, "md")) {
        s.remove_suffix(2);
        e = 8;
    } else if (ends_with(s, "ud")) {
        s.remove_suffix(2);
        e = 5;
    } else if (ends_with(s, "\xC2\xB5" "d")) {  // the micro sign, U+00B5, in UTF-8
        s.remove_suffix(3);
        e = 5;
    } else if (ends_with(s, "d")) {
        s.remove_suffix(1);
        e = 11;
    } else {
        return {false, errc::syntax, 0};
    }
    return parse_duration_number(s, e);
}

/// The number of a duration (everything but the unit), in a unit of 864 x 10^e ns.
constexpr parsed_duration parse_duration_number(std::string_view s, int e) noexcept {
    const bool neg = starts_with(s, "-");
    if (neg) s.remove_prefix(1);
    const std::size_t n = digit_run(s);
    std::string_view frac;
    if (n == 0 || (n > 1 && s[0] == '0') || !optional_fraction(s.substr(n), max_precision, frac))
        return {false, errc::syntax, 0};
    std::uint64_t per = 864;
    for (int k = 0; k < e; ++k) per *= 10;
    // |ns| = whole * per + (frac * per / 10^len), where the last term follows the same
    // rule as for instants: the digits name an interval per / 10^len ns wide and the
    // result is the smallest whole nanosecond inside it, or the floor of its start if
    // it holds none. (The reference's formula, split to stay inside 64 bits.)
    // The largest magnitude that fits: INT64_MAX, or one more for a negative value.
    const std::uint64_t limit = static_cast<std::uint64_t>(INT64_MAX) + (neg ? 1 : 0);
    std::uint64_t whole = 0;
    for (char c : s.substr(0, n)) {
        const std::uint64_t digit = static_cast<std::uint64_t>(c - '0');
        if (whole > (limit / per - digit) / 10) return {false, errc::range, 0};
        whole = whole * 10 + digit;
    }
    std::uint64_t part = small_int(frac);  // < 10^18
    const int len = static_cast<int>(frac.size());
    if (len <= e) {
        for (int k = len; k < e; ++k) part *= 10;
        part *= 864;
    } else {
        std::uint64_t p = 1;
        for (int k = e; k < len; ++k) p *= 10;  // at most 10^13
        const std::uint64_t lo = part % p * 864;  // below 8.64 x 10^15
        const std::uint64_t rem = lo % p;         // the start is ... + rem / p; the width is 864 / p
        part = part / p * 864 + lo / p + ((rem != 0 && p - rem < 864) ? 1 : 0);
    }
    const std::uint64_t total = whole * per;  // whole <= limit / per
    if (part > limit - total) return {false, errc::range, 0};
    const std::uint64_t mag = total + part;
    if (!neg) return {true, errc::syntax, static_cast<std::int64_t>(mag)};
    // Negate without overflowing when the magnitude is 2^63.
    return {true, errc::syntax, mag == limit ? INT64_MIN : -static_cast<std::int64_t>(mag)};
}

}  // namespace detail

/// Parses a duration written in decimal days ("0.0625d"), decidays ("1.5dd"), centidays
/// ("2cd"), millidays ("62.5md") or
/// microdays ("10ud"; the UTF-8 spelling with the micro sign is accepted too) into
/// nanoseconds. The magnitude is the smallest one inside the interval the digits name
/// (else it is truncated toward zero), so a formatted duration parses back to a value
/// that formats identically, and 14 fraction digits of a day carry a nanosecond
/// duration exactly. Returns nullopt on any error.
///
/// Parsing is strict: an optional '-', digits with no leading zeros beyond a single 0,
/// an optional '.' with 1 to 18 digits, then the unit; no white space. A value beyond
/// int64 nanoseconds (about 292 years, or 106751 days) is an error (errc::range).
constexpr std::optional<std::chrono::nanoseconds> try_parse_duration(std::string_view s) noexcept {
    const detail::parsed_duration p = detail::parse_duration(s);
    return p.ok ? std::optional<std::chrono::nanoseconds>(std::chrono::nanoseconds(p.ns)) : std::nullopt;
}

/// As try_parse_duration, but throws error(errc::syntax) or error(errc::range).
constexpr std::chrono::nanoseconds parse_duration(std::string_view s) {
    const detail::parsed_duration p = detail::parse_duration(s);
    if (!p.ok) throw error(p.code);
    return std::chrono::nanoseconds(p.ns);
}

namespace detail {

constexpr parsed_duration parse_duration_words(std::string_view s) noexcept {
    const std::size_t space = s.find(' ');
    if (space == std::string_view::npos) return {false, errc::syntax, 0};
    const std::string_view num = s.substr(0, space), word = s.substr(space + 1);
    const bool one = num == "1" || num == "-1";
    for (const unit_info& i : units) {
        // formal_one needs exactly 1; formal_many never 1; the everyday name (deci, centi,
        // milli, micro: one form) takes any number. For days the two styles coincide.
        const bool match = (word == i.formal_one && one) || (word == i.formal_many && !one) ||
                           (i.unit != unit::d && word == i.everyday);
        if (match) return parse_duration_number(num, unit_exponent(i.unit));
    }
    return {false, errc::syntax, 0};
}

}  // namespace detail

/// Reads a duration in words strictly, in either style: "2 centi", "1 deciday", "0.5 days",
/// "2 centidays". Exact spacing and lower case; a singular name only with the number 1 or
/// -1 and a plural one never with it; the number follows parse_duration's rules and the
/// result is its earliest nanosecond. Returns nullopt on any error.
constexpr std::optional<std::chrono::nanoseconds> try_parse_duration_words(std::string_view s) noexcept {
    const detail::parsed_duration p = detail::parse_duration_words(s);
    return p.ok ? std::optional<std::chrono::nanoseconds>(std::chrono::nanoseconds(p.ns)) : std::nullopt;
}

/// As try_parse_duration_words, but throws error(errc::syntax) or error(errc::range).
constexpr std::chrono::nanoseconds parse_duration_words(std::string_view s) {
    const detail::parsed_duration p = detail::parse_duration_words(s);
    if (!p.ok) throw error(p.code);
    return std::chrono::nanoseconds(p.ns);
}

}  // namespace emt

template <>
struct std::hash<emt::instant> {
    std::size_t operator()(const emt::instant& i) const noexcept {
        const std::size_t a = std::hash<std::int64_t>{}(i.unix_day());
        const std::size_t b = std::hash<std::int64_t>{}(i.ns_of_day());
        return a ^ (b + static_cast<std::size_t>(0x9e3779b97f4a7c15ULL) + (a << 6) + (a >> 2));
    }
};

#if defined(__cpp_lib_format) && EMT_CPLUSPLUS >= 202002L
/// std::format support. The format specification is  [.precision][form]  where form is
///   s stamp (default)   d date   r restricted   u URL   h short ("@346.534")
///   t time alone        c clock  m MJD
/// and precision is the number of fraction digits (default 5; 3 for h, t and c):
///   std::format("{}", i)      2026@346.53412
///   std::format("{:.3}", i)   2026@346.534
///   std::format("{:t}", i)    534emt
///   std::format("{:.5m}", i)  mjd61384.53412
template <>
struct std::formatter<emt::instant, char> {
    constexpr auto parse(std::format_parse_context& ctx) {
        auto it = ctx.begin();
        const auto end = ctx.end();
        if (it != end && *it == '.') {
            ++it;
            int p = 0, digits = 0;
            for (; it != end && *it >= '0' && *it <= '9'; ++it, ++digits) {
                p = p * 10 + (*it - '0');
                if (p > emt::max_precision) throw std::format_error("emt: precision out of range");
            }
            if (digits == 0) throw std::format_error("emt: missing precision");
            precision_ = p;
        }
        if (it != end && *it != '}') {
            switch (*it) {
            case 's': form_ = emt::form::stamp; break;
            case 'd': form_ = emt::form::date; break;
            case 'r': form_ = emt::form::restricted; break;
            case 'u': form_ = emt::form::url; break;
            case 'h': form_ = emt::form::short_stamp; break;
            case 't': form_ = emt::form::time; break;
            case 'c': form_ = emt::form::clock; break;
            case 'm': form_ = emt::form::mjd; break;
            default: throw std::format_error("emt: unknown form in format specification");
            }
            ++it;
        }
        if (it != end && *it != '}') throw std::format_error("emt: invalid format specification");
        const bool brief = form_ == emt::form::short_stamp || form_ == emt::form::time ||
                           form_ == emt::form::clock;
        if (precision_ < 0) precision_ = brief ? 3 : 5;
        const int min = form_ == emt::form::time ? 3 : form_ == emt::form::clock ? 1 : 0;
        if (precision_ < min) throw std::format_error("emt: precision too small for this form");
        return it;
    }

    template <class FormatContext>
    auto format(const emt::instant& i, FormatContext& ctx) const {
        const std::string s = i.format(form_, precision_);
        return std::copy(s.begin(), s.end(), ctx.out());
    }

private:
    emt::form form_ = emt::form::stamp;
    int precision_ = -1;
};
#endif

#endif  // EMT_EMT_HPP
