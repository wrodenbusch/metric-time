// emt/qt.hpp against QtCore, including QDate::weekNumber (ISO week and week-year) as an
// independent check.
#include <emt/qt.hpp>

#include "common.hpp"

#include <QTimeZone>

int main(int argc, char** argv) {
    const auto rows = adapter_test::load(argc, argv);
    long converted = 0, skipped = 0, iso_checked = 0;
    for (const auto& r : rows) {
        const QDateTime dt = emt::to_qdatetime(r.t);
        const emt::instant back = emt::from_qdatetime(dt);
        const auto lost = r.t - back;  // floored to the millisecond
        CHECK_NOTE(dt.isValid() && lost.count() >= 0 && lost.count() < 1'000'000 && back.unix_day() == r.t.unix_day(), r.unix_ns);
        CHECK(emt::to_qdatetime(back) == dt);
        // Milliseconds since the epoch, floored. (QDateTime::toSecsSinceEpoch is not compared:
        // before 1970 it truncates toward zero instead of flooring.)
        CHECK(dt.toMSecsSinceEpoch() == r.t.unix_day() * 86'400'000 + r.f.ns_of_day / 1'000'000);
        CHECK(dt.timeSpec() == Qt::UTC);
        const QDate d = emt::to_qdate(r.t);
        CHECK(d == dt.date() && emt::from_qdate(d, r.f.ns_of_day) == r.t);
        CHECK_NOTE(d.dayOfWeek() - 1 == r.f.weekday, r.unix_ns);
        int iso_year = 0;
        const int week = d.weekNumber(&iso_year);
        // Qt has no year 0 (the year before 1 is -1), so compare its ISO year only from year 1 on.
        if (r.f.week_year >= 1) {
            CHECK_NOTE(week == r.f.week + 1 && iso_year == r.f.week_year, r.unix_ns);
            ++iso_checked;
        } else {
            CHECK_NOTE(week == r.f.week + 1, r.unix_ns);
        }
        CHECK(emt::from_qstring(emt::to_qstring(r.t, 18)) == r.t);
        ++converted;
    }
    const emt::instant t = emt::parse("2026@346.534");
    CHECK(emt::to_qdatetime(t).toString(Qt::ISODateWithMs) == QStringLiteral("2026-12-10T12:48:57.600Z"));
    CHECK(emt::to_qstring(t, 3) == QStringLiteral("2026@346.534"));
    // A QDateTime in another zone is the same instant.
    const QDateTime tokyo(QDate(2026, 12, 10), QTime(21, 48, 57, 600), QTimeZone(9 * 3600));
    CHECK(emt::from_qdatetime(tokyo) == t);
    CHECK(emt::from_qdate(QDate(2027, 1, 1)).date() == "2026@368");
    CHECK(adapter_test::throws_range([] { (void)emt::from_qdatetime(QDateTime()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::from_qdate(QDate()); }));
    CHECK(adapter_test::throws_range([] { (void)emt::to_qdatetime(emt::instant::max()); }));
    bool threw = false;
    try {
        (void)emt::from_qstring(QString::fromUtf8("\xe0\xa5\xa8\xe0\xa5\xa6\xe0\xa5\xa8\xe0\xa5\xac@346"));  // Devanagari digits
    } catch (const emt::error&) {
        threw = true;
    }
    CHECK(threw);
    std::printf("qt: %ld rows also agree with QDate::weekNumber's ISO year (years >= 1); Qt %s\n", iso_checked, qVersion());
    return adapter_test::finish("Qt QDateTime", converted, skipped, "none");
}
