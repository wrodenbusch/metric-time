// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time adapters for the C++20 <chrono> calendar types. Optional; needs
// C++20. emt.hpp already converts std::chrono::sys_time (instant::from_sys_time,
// to_sys_time); this header adds the civil calendar:
//
//     std::chrono::year_month_day     emt::to_ymd(t)       emt::from_ymd(ymd, ns_of_day)
//     std::chrono::weekday            emt::to_weekday(t)
//
// Conversions go through the instant; the Gregorian year of a year_month_day can
// differ from week_year(). std::chrono::year holds -32767..32767 only; other instants
// throw emt::error(errc::range).
#ifndef EMT_CHRONO_CALENDAR_HPP
#define EMT_CHRONO_CALENDAR_HPP

#include "emt.hpp"

#if EMT_CPLUSPLUS < 202002L
#error "emt/chrono_calendar.hpp needs C++20"
#endif

namespace emt {

/// The UTC calendar day as std::chrono::sys_days.
constexpr std::chrono::sys_days to_sys_days(const instant& t) {
    // sys_days for years -32767 and 32767, in days since 1970-01-01.
    constexpr std::int64_t lo = -12'687'428, hi = 11'248'737;
    if (t.unix_day() < lo || t.unix_day() > hi) throw error(errc::range);
    return std::chrono::sys_days(std::chrono::days(static_cast<int>(t.unix_day())));
}

/// The UTC Gregorian date. Its year can differ from t.week_year().
constexpr std::chrono::year_month_day to_ymd(const instant& t) {
    return std::chrono::year_month_day(to_sys_days(t));
}

/// From a Gregorian date and the nanoseconds elapsed in that UTC day. Throws
/// emt::error(errc::range) for a date that does not exist (30 February).
constexpr instant from_ymd(const std::chrono::year_month_day& ymd, std::int64_t ns_of_day = 0) {
    if (!ymd.ok()) throw error(errc::range);
    return instant::from_unix_day(std::chrono::sys_days(ymd).time_since_epoch().count(), ns_of_day);
}

/// The day of the week as a std::chrono::weekday (EMT's own weekday() is 0 = Monday).
constexpr std::chrono::weekday to_weekday(const instant& t) {
    return std::chrono::weekday(static_cast<unsigned>((t.weekday() + 1) % 7));
}

}  // namespace emt

#endif  // EMT_CHRONO_CALENDAR_HPP
