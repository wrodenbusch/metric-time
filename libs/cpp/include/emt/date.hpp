// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time adapters for Howard Hinnant's date library (date/date.h and
// date/iso_week.h), https://github.com/HowardHinnant/date. Optional: include this
// header only if you use that library; emt.hpp itself does not need it.
//
// date::sys_time<D> is std::chrono::time_point<system_clock, D>, so
// emt::instant::from_time_point and to_time_point already convert instants. This header
// adds the calendar types:
//
//     date::year_month_day        emt::to_date_ymd(t)        emt::from_date_ymd(ymd, ns_of_day)
//     iso_week::year_weeknum_weekday   emt::to_iso_week(t)   emt::from_iso_week(yww, ns_of_day)
//
// The ISO week date is the same calendar as EMT's: week-year == iso_week year,
// week + 1 == weeknum, weekday + 1 == ISO weekday. Conversions go through the instant;
// the Gregorian year of a year_month_day can differ from week_year().
//
// The library's year type is a 16-bit int, so only years -32767..32767 can be
// converted; anything else throws emt::error(errc::range).
#ifndef EMT_DATE_HPP
#define EMT_DATE_HPP

#include <date/date.h>
#include <date/iso_week.h>

#include "emt.hpp"

namespace emt {

namespace detail {
inline void check_date_library_day(const instant& t) {
    // sys_days for years -32767 and 32767, in days since 1970-01-01.
    constexpr std::int64_t lo = -12'687'428, hi = 11'248'737;
    if (t.unix_day() < lo || t.unix_day() > hi) throw error(errc::range);
}
}  // namespace detail

/// The UTC calendar date as date::sys_days.
inline date::sys_days to_date_sys_days(const instant& t) {
    detail::check_date_library_day(t);
    return date::sys_days(date::days(static_cast<int>(t.unix_day())));
}

/// The UTC Gregorian date. Its year can differ from t.week_year().
inline date::year_month_day to_date_ymd(const instant& t) { return date::year_month_day(to_date_sys_days(t)); }

/// From a Gregorian date and the nanoseconds elapsed in that UTC day. Throws
/// emt::error(errc::range) for a date that does not exist (30 February).
inline instant from_date_ymd(const date::year_month_day& ymd, std::int64_t ns_of_day = 0) {
    if (!ymd.ok()) throw error(errc::range);
    return instant::from_unix_day(date::sys_days(ymd).time_since_epoch().count(), ns_of_day);
}

/// The ISO week date: year == week_year(), weeknum == week() + 1, weekday as in ISO 8601.
inline iso_week::year_weeknum_weekday to_iso_week(const instant& t) {
    return iso_week::year_weeknum_weekday(to_date_sys_days(t));
}

/// From an ISO week date and the nanoseconds elapsed in that UTC day.
inline instant from_iso_week(const iso_week::year_weeknum_weekday& yww, std::int64_t ns_of_day = 0) {
    if (!yww.ok()) throw error(errc::range);
    return instant::from_unix_day(date::sys_days(yww).time_since_epoch().count(), ns_of_day);
}

}  // namespace emt

#endif  // EMT_DATE_HPP
