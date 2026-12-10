import XCTest

@testable import EarthMetricTime

/// SPEC §5.3: every case in `vectors/vectors.json`.
final class VectorTests: XCTestCase {
    let v = Vectors.shared

    func testVectorFileIsTheFullSuite() {
        XCTAssertEqual(v.spec_version, "1.0-draft")
        XCTAssertEqual(v.instants.count, 6576)
        XCTAssertEqual(v.parse_ok.count, 29)
        XCTAssertEqual(v.parse_bad.count, 41)
        XCTAssertEqual(v.parse_url_ok.count, 3)
        XCTAssertEqual(v.time_ok.count, 9)
        XCTAssertEqual(v.time_bad.count, 17)
        XCTAssertEqual(v.years.count, 863)
        XCTAssertEqual(v.plus_years.count, 9)
        XCTAssertEqual(v.durations.count, 9)
    }

    func testInstantsFieldForField() throws {
        var checked = 0
        var beyondInt64 = 0
        for row in v.instants {
            let t = try EMTInstant(unixNanosecondsString: row.unix_ns)
            let context = row.unix_ns
            // The canonical integer round-trips for the full range, no rows skipped.
            XCTAssertEqual(t.unixNanosecondsString, row.unix_ns, context)
            if let ns64 = Int64(row.unix_ns) {
                XCTAssertEqual(t.unixNanoseconds, ns64, context)
                XCTAssertEqual(EMTInstant(unixNanoseconds: ns64), t, context)
            } else {
                XCTAssertNil(t.unixNanoseconds, context)
                beyondInt64 += 1
            }
            if #available(macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0, *) {
                // An independent check of the hand-written wide arithmetic against the native Int128.
                XCTAssertEqual(t.unixNanoseconds128, Int128(row.unix_ns)!, context)
                XCTAssertEqual(try EMTInstant(unixNanoseconds128: Int128(row.unix_ns)!), t, context)
            }

            // Fields, one accessor at a time and all at once.
            XCTAssertEqual(t.weekYear, row.week_year, context)
            XCTAssertEqual(t.day, row.day, context)
            XCTAssertEqual(String(t.nanosecondOfDay), row.ns_of_day, context)
            XCTAssertEqual(t.weekday, row.weekday, context)
            XCTAssertEqual(t.week, row.week, context)
            XCTAssertEqual(t.quarter, row.quarter, context)
            XCTAssertEqual(t.isLeapWeek, row.leap_week, context)
            XCTAssertEqual(t.isLongYear, row.long_year, context)
            XCTAssertEqual(t.mjdDay, row.mjd_day, context)
            let f = t.fields
            XCTAssertEqual(
                f,
                EMTFields(
                    weekYear: row.week_year, day: row.day, nanosecondOfDay: Int64(row.ns_of_day)!,
                    weekday: row.weekday, week: row.week, quarter: row.quarter, isLeapWeek: row.leap_week,
                    isLongYear: row.long_year, mjdDay: row.mjd_day), context)
            XCTAssertEqual(
                try EMTInstant(weekYear: f.weekYear, day: f.day, nanosecondOfDay: f.nanosecondOfDay), t, context)
            XCTAssertEqual(EMT.weekday(ofUnixDay: t.unixDay), row.weekday, context)
            XCTAssertEqual(Int((t.mjdDay + 2) %% 7), row.weekday, context)

            // Every written form.
            XCTAssertEqual(t.dateStamp, row.date, context)
            XCTAssertEqual(t.stamp(precision: 0), row.date, context)
            XCTAssertEqual(t.stamp(precision: 3), row.stamp3, context)
            XCTAssertEqual(t.stamp(), row.stamp5, context)
            XCTAssertEqual(t.description, row.stamp5, context)
            XCTAssertEqual(t.stamp(precision: 9), row.stamp9, context)
            XCTAssertEqual(t.restrictedStamp(precision: 3), row.restricted3, context)
            XCTAssertEqual(t.urlStamp(precision: 3), row.url3, context)
            XCTAssertEqual(t.shortStamp(), row.short3, context)
            XCTAssertEqual(t.timeAlone(), row.time3, context)
            XCTAssertEqual(t.timeAlone(precision: 5), row.time5, context)
            XCTAssertEqual(t.clockFace(), row.clock3, context)
            XCTAssertEqual(t.clockFace(precision: 5), row.clock5, context)
            XCTAssertEqual(t.mjdStamp(precision: 0), row.mjd0, context)
            XCTAssertEqual(t.mjdStamp(precision: 3), row.mjd3, context)
            XCTAssertEqual(t.mjdStamp(), row.mjd5, context)

            // parse(format(t, p)) ≤ t < parse(format(t, p)) + 10^-p day, and it formats back identically.
            for (text, p, isDayCount) in [
                (row.stamp3, 3, false), (row.stamp5, 5, false), (row.stamp9, 9, false), (row.mjd3, 3, true),
                (row.mjd5, 5, true),
            ] {
                let back = try EMTInstant(parsing: text)
                XCTAssertLessThanOrEqual(back, t, text)
                let unit = EMTDuration(nanoseconds: EMT.nanosecondsPerDay / Int64(Wide.pow10[p]))
                XCTAssertLessThan(t, back + unit + EMTDuration(nanoseconds: 1), text)
                XCTAssertEqual(isDayCount ? back.mjdStamp(precision: p) : back.stamp(precision: p), text, text)
                if !isDayCount {
                    XCTAssertEqual(t.truncated(toFractionDigits: p), back, text)
                    let next = try t.nextBoundary(fractionDigits: p)
                    XCTAssertGreaterThan(next, t, text)
                    XCTAssertNotEqual(next.stamp(precision: p), text, text)
                    XCTAssertEqual((next - EMTDuration(nanoseconds: 1)).stamp(precision: p), text, text)
                }
            }
            XCTAssertEqual(try EMTInstant(parsing: row.restricted3), try EMTInstant(parsing: row.stamp3), context)
            XCTAssertEqual(try EMTInstant(parsingURLForm: row.url3), try EMTInstant(parsing: row.stamp3), context)
            XCTAssertEqual(try EMTInstant(parsing: row.date), t.startOfDay, context)
            XCTAssertEqual(try EMTInstant(parsing: row.mjd0), t.startOfDay, context)
            XCTAssertEqual(try EMTInstant.nanosecondOfDay(parsingTimeAlone: row.time3),
                t.truncated(toFractionDigits: 3).nanosecondOfDay, context)
            checked += 1
        }
        XCTAssertEqual(checked, 6576)
        print("EMT-VECTORS instants: \(checked) rows passed field-for-field, 0 skipped (\(beyondInt64) lie outside Int64 nanoseconds and were checked through the wide path)")
    }

    func testParseOK() throws {
        for row in v.parse_ok {
            XCTAssertEqual(try EMTInstant(parsing: row.input).unixNanosecondsString, row.unix_ns, row.input)
            XCTAssertEqual(try EMTInstant(parsingURLForm: row.input).unixNanosecondsString, row.unix_ns, row.input)
        }
        print("EMT-VECTORS parse_ok: \(v.parse_ok.count) passed")
    }

    func testParseBad() {
        for input in v.parse_bad {
            XCTAssertThrowsError(try EMTInstant(parsing: input), "accepted \(String(reflecting: input))") { error in
                XCTAssertTrue(error is EMTError)
            }
        }
        print("EMT-VECTORS parse_bad: \(v.parse_bad.count) rejected")
    }

    func testParseURLOK() throws {
        for row in v.parse_url_ok {
            XCTAssertEqual(try EMTInstant(parsingURLForm: row.input).unixNanosecondsString, row.unix_ns, row.input)
        }
        print("EMT-VECTORS parse_url_ok: \(v.parse_url_ok.count) passed")
    }

    func testTimeOK() throws {
        for row in v.time_ok {
            XCTAssertEqual(String(try EMTInstant.nanosecondOfDay(parsingTimeAlone: row.input)), row.ns_of_day, row.input)
        }
        print("EMT-VECTORS time_ok: \(v.time_ok.count) passed")
    }

    func testTimeBad() {
        for input in v.time_bad {
            XCTAssertThrowsError(
                try EMTInstant.nanosecondOfDay(parsingTimeAlone: input), "accepted \(String(reflecting: input))")
        }
        print("EMT-VECTORS time_bad: \(v.time_bad.count) rejected")
    }

    func testYears() throws {
        var long = 0
        for row in v.years {
            XCTAssertEqual(try EMT.startUnixDay(ofWeekYear: row.week_year), row.start_unix_day, "\(row.week_year)")
            XCTAssertEqual(try EMT.length(ofWeekYear: row.week_year), row.length, "\(row.week_year)")
            XCTAssertEqual(try EMT.isLongYear(row.week_year), row.length == 371, "\(row.week_year)")
            let start = try EMTInstant(weekYear: row.week_year, day: 0)
            XCTAssertEqual(start.unixDay, row.start_unix_day)
            XCTAssertEqual(start.weekday, 0, "a week-year starts on a Monday")
            XCTAssertEqual(start.startOfWeekYear, start)
            XCTAssertThrowsError(try EMTInstant(weekYear: row.week_year, day: row.length))
            XCTAssertNoThrow(try EMTInstant(weekYear: row.week_year, day: row.length - 1))
            if (2000..<2400).contains(row.week_year), row.length == 371 { long += 1 }
        }
        XCTAssertEqual(long, 71, "71 long years in every 400")
        print("EMT-VECTORS years: \(v.years.count) passed")
    }

    func testPlusYears() throws {
        for row in v.plus_years {
            let r = try EMT.plusYears(weekYear: row.week_year, day: row.day, years: row.years)
            XCTAssertEqual(r.weekYear, row.result_week_year)
            XCTAssertEqual(r.day, row.result_day)
            XCTAssertEqual(r.day != row.day, row.clamped)
            // The same through the instant, keeping the time of day.
            let t = try EMTInstant(weekYear: row.week_year, day: row.day, nanosecondOfDay: 46_137_600_000_000)
            let moved = try t.adding(weekYears: row.years)
            XCTAssertEqual(moved.weekYear, row.result_week_year)
            XCTAssertEqual(moved.day, row.result_day)
            XCTAssertEqual(moved.nanosecondOfDay, t.nanosecondOfDay)
            // The error mode raises exactly when the default mode clamps.
            if row.clamped {
                XCTAssertThrowsError(
                    try EMT.plusYears(weekYear: row.week_year, day: row.day, years: row.years, overflow: .reject)
                ) { XCTAssertEqual($0 as? EMTError, .noSuchDay(weekYear: row.result_week_year, day: row.day)) }
                XCTAssertThrowsError(try t.adding(weekYears: row.years, overflow: .reject))
            } else {
                XCTAssertNoThrow(
                    try EMT.plusYears(weekYear: row.week_year, day: row.day, years: row.years, overflow: .reject))
            }
        }
        print("EMT-VECTORS plus_years: \(v.plus_years.count) passed")
    }

    func testDurations() throws {
        for row in v.durations {
            let d = try EMTDuration(nanosecondsString: row.ns)
            XCTAssertEqual(d, EMTDuration(nanoseconds: Int64(row.ns)!))
            XCTAssertEqual(d.nanosecondsString, row.ns)
            XCTAssertEqual(d.formatted(.days, precision: 3), row.d3, row.ns)
            XCTAssertEqual(d.formatted(), row.d3, row.ns)
            XCTAssertEqual(d.formatted(.days, precision: 6), row.d6, row.ns)
            XCTAssertEqual(d.formatted(.millidays, precision: 1), row.md1, row.ns)
            XCTAssertEqual(d.formatted(.millidays, precision: 0), row.md0, row.ns)
            XCTAssertEqual(d.formatted(.microdays, precision: 0), row.ud0, row.ns)
        }
        print("EMT-VECTORS durations: \(v.durations.count) passed")
    }
}

infix operator %%: MultiplicationPrecedence
/// Floor modulo, for the tests' own cross-checks.
func %% (a: Int64, b: Int64) -> Int64 {
    let r = a % b
    return r < 0 ? r + b : r
}
