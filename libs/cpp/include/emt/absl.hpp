// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time adapters for Abseil's time library (absl/time/time.h). Optional:
// include this header only if you use Abseil; link absl::time.
//
//     absl::Time        emt::from_absl(time)       emt::to_absl(t)
//     absl::Duration    emt::from_absl(duration)   emt::to_absl(nanoseconds)
//
// absl::Time counts quarter-nanosecond ticks, so to EMT the value is floored to the
// nanosecond; from EMT the conversion is exact. absl::InfiniteFuture/InfinitePast and
// anything beyond the EMT range throw emt::error(errc::range). Everything goes through
// the instant: time zones play no part.
#ifndef EMT_ABSL_HPP
#define EMT_ABSL_HPP

#include <absl/time/time.h>

#include "emt.hpp"

namespace emt {

/// From an absl::Time, floored to the nanosecond.
inline instant from_absl(absl::Time time) {
    if (time == absl::InfiniteFuture() || time == absl::InfinitePast()) throw error(errc::range);
    const absl::Duration since = time - absl::UnixEpoch();
    absl::Duration rem;
    std::int64_t days = absl::IDivDuration(since, absl::Hours(24), &rem);  // truncates toward zero
    if (rem < absl::ZeroDuration()) {
        days -= 1;
        rem += absl::Hours(24);
    }
    absl::Duration sub;
    const std::int64_t ns = absl::IDivDuration(rem, absl::Nanoseconds(1), &sub);  // rem >= 0: this floors
    return instant::from_unix_day(days, ns);
}

/// As an absl::Time. Exact.
inline absl::Time to_absl(const instant& t) {
    return absl::UnixEpoch() + absl::Hours(24) * t.unix_day() + absl::Nanoseconds(t.ns_of_day());
}

/// An absl::Duration as nanoseconds, truncated toward zero. Throws emt::error(errc::range)
/// if it does not fit std::chrono::nanoseconds (about 292 years) or is infinite.
inline std::chrono::nanoseconds from_absl(absl::Duration d) {
    if (d == absl::InfiniteDuration() || d == -absl::InfiniteDuration() ||
        d > absl::Nanoseconds(INT64_MAX) || d < absl::Nanoseconds(INT64_MIN))
        throw error(errc::range);
    return std::chrono::nanoseconds(absl::ToInt64Nanoseconds(d));
}

/// Nanoseconds as an absl::Duration. Exact.
inline absl::Duration to_absl(std::chrono::nanoseconds d) { return absl::Nanoseconds(d.count()); }

}  // namespace emt

#endif  // EMT_ABSL_HPP
