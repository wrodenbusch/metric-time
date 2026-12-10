// SPDX-License-Identifier: MIT OR Apache-2.0
// Earth Metric Time adapters for Qt (QtCore). Optional: include this header only in a
// Qt project (Qt 6; Qt 5.15 should also work, untested).
//
//     QDateTime    emt::from_qdatetime(dt)    emt::to_qdatetime(t)     (UTC)
//     QDate        emt::from_qdate(d, ns_of_day)   emt::to_qdate(t)
//     QString      emt::to_qstring(t, precision)   emt::from_qstring(s)
//
// A QDateTime has millisecond resolution: to_qdatetime floors to the millisecond,
// from_qdatetime is exact and ignores the QDateTime's time zone (only the instant is
// used). Invalid values throw emt::error(errc::range). Conversions go through the
// instant; QDate::year() can differ from week_year() (QDate::weekNumber gives the ISO
// week and week-year).
#ifndef EMT_QT_HPP
#define EMT_QT_HPP

#include <QDate>
#include <QDateTime>
#include <QString>
#include <QTimeZone>

#include "emt.hpp"

namespace emt {

/// From a QDateTime in any time zone. Exact (milliseconds).
inline instant from_qdatetime(const QDateTime& dt) {
    if (!dt.isValid()) throw error(errc::range);
    const qint64 ms = dt.toMSecsSinceEpoch();
    const std::int64_t day = detail::floor_div(ms, 86'400'000);
    return instant::from_unix_day(day, detail::floor_mod(ms, 86'400'000) * 1'000'000);
}

/// As a QDateTime in UTC, floored to the millisecond.
inline QDateTime to_qdatetime(const instant& t) {
    // A QDateTime counts milliseconds in a qint64; stay well inside it.
    if (t.unix_day() > 100'000'000'000 || t.unix_day() < -100'000'000'000) throw error(errc::range);
    const qint64 ms = t.unix_day() * 86'400'000 + t.ns_of_day() / 1'000'000;
#if QT_VERSION >= QT_VERSION_CHECK(6, 5, 0)
    const QDateTime dt = QDateTime::fromMSecsSinceEpoch(ms, QTimeZone::UTC);
#else
    const QDateTime dt = QDateTime::fromMSecsSinceEpoch(ms, Qt::UTC);
#endif
    if (!dt.isValid()) throw error(errc::range);
    return dt;
}

/// From a QDate (a UTC calendar day) and the nanoseconds elapsed in it.
inline instant from_qdate(const QDate& d, std::int64_t ns_of_day = 0) {
    if (!d.isValid()) throw error(errc::range);
    // Julian Day 2440588 is 1970-01-01.
    return instant::from_unix_day(d.toJulianDay() - 2'440'588, ns_of_day);
}

/// The UTC calendar day. Its year can differ from t.week_year().
inline QDate to_qdate(const instant& t) {
    const QDate d = QDate::fromJulianDay(t.unix_day() + 2'440'588);
    if (!d.isValid()) throw error(errc::range);
    return d;
}

/// The stamp as a QString, "2026@346.53412" for precision 5.
inline QString to_qstring(const instant& t, int precision = 5) {
    return QString::fromLatin1(t.stamp(precision).c_str());
}

/// Parses a stamp, restricted form or MJD day count held in a QString (strict; see
/// emt::parse). Non-ASCII digits are rejected like any other invalid character.
inline instant from_qstring(const QString& s) {
    const QByteArray utf8 = s.toUtf8();
    return parse(std::string_view(utf8.constData(), static_cast<std::size_t>(utf8.size())));
}

}  // namespace emt

#endif  // EMT_QT_HPP
