// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time adapters for Boost.DateTime. Optional: include this header only if
// you use Boost (header-only use of Boost.DateTime is enough).
//
//     boost::posix_time::ptime     emt::from_ptime(p)    emt::to_ptime(t)
//     boost::gregorian::date       emt::from_boost_date(d, ns_of_day)   emt::to_boost_date(t)
//
// A ptime is taken as UTC. Its resolution is microseconds by default (nanoseconds when
// Boost is built with BOOST_DATE_TIME_POSIX_TIME_STD_CONFIG): to_ptime floors to that
// resolution, from_ptime is exact. Boost's calendar covers the years 1400 to 9999, so
// instants outside it, and the special values (not_a_date_time, infinities), throw
// emt::error(errc::range). Conversions go through the instant; date.year() can differ
// from week_year().
#ifndef EMT_BOOST_HPP
#define EMT_BOOST_HPP

#include <boost/date_time/gregorian/gregorian_types.hpp>
#include <boost/date_time/posix_time/posix_time_types.hpp>

#include "emt.hpp"

namespace emt {

namespace detail {
inline boost::gregorian::date boost_epoch() { return boost::gregorian::date(1970, 1, 1); }
// 1400-01-01 and 9999-12-31 in days since 1970-01-01.
inline constexpr std::int64_t boost_min_day = -208'188, boost_max_day = 2'932'896;
}  // namespace detail

/// From a boost::gregorian::date (a UTC calendar day) and the nanoseconds elapsed in it.
inline instant from_boost_date(const boost::gregorian::date& d, std::int64_t ns_of_day = 0) {
    if (d.is_special()) throw error(errc::range);
    return instant::from_unix_day((d - detail::boost_epoch()).days(), ns_of_day);
}

/// The UTC calendar day. Its year can differ from t.week_year().
inline boost::gregorian::date to_boost_date(const instant& t) {
    if (t.unix_day() < detail::boost_min_day || t.unix_day() > detail::boost_max_day) throw error(errc::range);
    return detail::boost_epoch() + boost::gregorian::date_duration(static_cast<long>(t.unix_day()));
}

/// From a ptime, taken as UTC. Exact.
inline instant from_ptime(const boost::posix_time::ptime& p) {
    if (p.is_special()) throw error(errc::range);
    const boost::posix_time::time_duration tod = p.time_of_day();
    // ticks_per_second is 10^6 or 10^9 depending on how Boost was configured.
    const std::int64_t per_tick = 1'000'000'000 / boost::posix_time::time_duration::ticks_per_second();
    return from_boost_date(p.date(), static_cast<std::int64_t>(tod.ticks()) * per_tick);
}

/// As a ptime in UTC, floored to Boost's resolution.
inline boost::posix_time::ptime to_ptime(const instant& t) {
    const std::int64_t per_tick = 1'000'000'000 / boost::posix_time::time_duration::ticks_per_second();
    return boost::posix_time::ptime(
        to_boost_date(t), boost::posix_time::time_duration(0, 0, 0, t.ns_of_day() / per_tick));
}

}  // namespace emt

#endif  // EMT_BOOST_HPP
