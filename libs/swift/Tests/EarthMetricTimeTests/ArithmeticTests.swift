// SPDX-License-Identifier: MIT OR Apache-2.0
import XCTest

@testable import EarthMetricTime

final class ArithmeticTests: XCTestCase {
    func testFloorDivisionOnNegatives() {
        XCTAssertEqual(EMT.floorDiv(-1, 7), -1)
        XCTAssertEqual(EMT.floorMod(-1, 7), 6)
        XCTAssertEqual(EMT.floorDiv(-7, 7), -1)
        XCTAssertEqual(EMT.floorMod(-7, 7), 0)
        XCTAssertEqual(EMT.floorDiv(-8, 7), -2)
        let t = EMTInstant(unixNanoseconds: -1)
        XCTAssertEqual(t.unixDay, -1)
        XCTAssertEqual(t.nanosecondOfDay, EMT.nanosecondsPerDay - 1)
        XCTAssertEqual(t.stamp(precision: 9), "1970@002.999999999")
        XCTAssertEqual(t.weekday, 2)  // Wednesday 31 December 1969
    }

    func testTheSpecExamples() throws {
        let t = try EMTInstant(parsing: "2026@346.53412")
        XCTAssertEqual(t.timeAlone(precision: 5), "534.12emt")
        XCTAssertEqual(t.weekday, 3)  // Thursday 10 December 2026
        XCTAssertEqual(t.week, 49)
        XCTAssertEqual(t.quarter, 3)
        // 1 January 2027 is 2026@368: the week-year is not the Gregorian year.
        let newYear = EMTInstant(unixNanoseconds: 1_798_761_600_000_000_000)
        XCTAssertEqual(newYear.dateStamp, "2026@368")
        XCTAssertTrue(newYear.isLeapWeek)
        XCTAssertEqual(newYear.quarter, 4)
        // mjd-0.750 is 06:00 on 1858-11-16.
        XCTAssertEqual(try EMTInstant(parsing: "mjd-0.75").mjdStamp(precision: 3), "mjd-0.750")
        XCTAssertEqual(try EMTInstant(parsing: "mjd-0.75").nanosecondOfDay, EMT.nanosecondsPerDay / 4)
    }

    func testDayAndWeekArithmeticIsPlainAddition() throws {
        let t = try EMTInstant(parsing: "2026@346.534")
        XCTAssertEqual(try t.adding(days: 1).stamp(precision: 3), "2026@347.534")
        XCTAssertEqual(try t.adding(days: 25).stamp(precision: 3), "2027@000.534")
        XCTAssertEqual(try t.adding(weeks: -1).stamp(precision: 3), "2026@339.534")
        XCTAssertEqual((t + .days(1)).stamp(precision: 3), "2026@347.534")
        XCTAssertEqual((t + .millidays(466)).stamp(precision: 3), "2026@347.000")
        XCTAssertEqual((t - .millidays(535)).stamp(precision: 3), "2026@345.999")
        XCTAssertEqual((t + .microdays(1)).stamp(precision: 6), "2026@346.534001")
        XCTAssertEqual(t + .weeks(2) - t, .days(14))
        XCTAssertEqual(t.distance(to: t + .weeks(2)), .days(14))
        XCTAssertEqual(t.duration(to: t + .weeks(2)), Duration.seconds(14 * 86_400))
        XCTAssertEqual(t - (t + .weeks(2)), .days(-14))
        XCTAssertEqual(t.startOfDay.stamp(precision: 3), "2026@346.000")
        XCTAssertEqual(t.startOfWeek.dateStamp, "2026@343")
        XCTAssertEqual(t.startOfWeekYear.dateStamp, "2026@000")
        XCTAssertLessThan(t, t + EMTDuration(nanoseconds: 1))
        XCTAssertLessThan(t - EMTDuration(nanoseconds: 1), t)
    }

    func testReadingBoundaries() throws {
        let t = try EMTInstant(parsing: "2026@346.53412")
        XCTAssertEqual(t.truncated(toFractionDigits: 3), try EMTInstant(parsing: "2026@346.534"))
        XCTAssertEqual(try t.nextBoundary(fractionDigits: 3), try EMTInstant(parsing: "2026@346.535"))
        XCTAssertEqual(try t.nextBoundary(fractionDigits: 2), try EMTInstant(parsing: "2026@346.54"))
        XCTAssertEqual(try t.nextBoundary(fractionDigits: 1), try EMTInstant(parsing: "2026@346.6"))
        XCTAssertEqual(try t.nextBoundary(fractionDigits: 0), try EMTInstant(parsing: "2026@347"))
        XCTAssertEqual(t.truncated(toFractionDigits: 0), try EMTInstant(parsing: "2026@346"))
        let last = try EMTInstant(parsing: "2026@370.9995")
        XCTAssertEqual(try last.nextBoundary(fractionDigits: 3), try EMTInstant(parsing: "2027@000"))
        // A milliday is exactly 86.4 s.
        let a = try t.nextBoundary(fractionDigits: 3)
        XCTAssertEqual(try a.nextBoundary(fractionDigits: 3) - a, EMTDuration(nanoseconds: 86_400_000_000))
        // With more digits than a nanosecond resolves, the boundary is still strictly later.
        for p in 0...18 {
            XCTAssertGreaterThan(try t.nextBoundary(fractionDigits: p), t, "\(p)")
            XCTAssertLessThanOrEqual(t.truncated(toFractionDigits: p), t, "\(p)")
        }
    }

    func testSupportedRange() throws {
        XCTAssertEqual(EMTInstant.distantPast.weekYear, -1_000_000_000)
        XCTAssertEqual(EMTInstant.distantPast.day, 0)
        XCTAssertEqual(EMTInstant.distantFuture.weekYear, 1_000_000_000)
        XCTAssertEqual(EMTInstant.distantFuture.dateStamp, "1000000000@363")
        XCTAssertEqual(try EMTInstant(parsing: "-1000000000@000"), .distantPast)
        XCTAssertThrowsError(try EMTInstant(parsing: "1000000001@000")) {
            XCTAssertEqual($0 as? EMTError, .outOfSupportedRange)
        }
        XCTAssertThrowsError(try EMTInstant(parsing: "99999999999999999999999999@000")) {
            XCTAssertEqual($0 as? EMTError, .outOfSupportedRange)
        }
        XCTAssertThrowsError(try EMTInstant(parsing: "mjd99999999999999999999999999"))
        XCTAssertThrowsError(try EMTInstant.distantFuture.adding(EMTDuration(nanoseconds: 1)))
        XCTAssertThrowsError(try EMTInstant.distantFuture.nextBoundary(fractionDigits: 0))
        XCTAssertThrowsError(try EMTInstant.distantPast.adding(days: -1))
        XCTAssertThrowsError(try EMTInstant.distantPast.adding(weeks: .min))
        XCTAssertThrowsError(try EMT.length(ofWeekYear: 1_000_000_001))
        XCTAssertThrowsError(try EMT.plusYears(weekYear: 2026, day: 0, years: 1_000_000_000))
        XCTAssertThrowsError(try EMTInstant(unixDay: 0, nanosecondOfDay: EMT.nanosecondsPerDay))
        XCTAssertThrowsError(try EMTInstant(unixDay: 0, nanosecondOfDay: -1))
        XCTAssertThrowsError(try EMTInstant(weekYear: 2026, day: -1))
        // The widest difference between supported instants is a valid duration and round-trips.
        let span = EMTInstant.distantFuture - EMTInstant.distantPast
        XCTAssertEqual(EMTInstant.distantPast + span, .distantFuture)
        XCTAssertEqual(try EMTDuration(nanosecondsString: span.nanosecondsString), span)
        XCTAssertEqual(try EMTInstant(unixNanosecondsString: EMTInstant.distantPast.unixNanosecondsString), .distantPast)
        XCTAssertEqual(try EMTInstant(unixNanosecondsString: EMTInstant.distantFuture.unixNanosecondsString), .distantFuture)
        if #available(macOS 15.0, iOS 18.0, watchOS 11.0, tvOS 18.0, visionOS 2.0, *) {
            XCTAssertEqual(EMTInstant.distantFuture.unixNanoseconds128, Int128(EMTInstant.distantFuture.unixNanosecondsString))
        }
    }

    func testCanonicalIntegerStrings() {
        for bad in ["", "-", "+1", "01", "-0", "1.0", " 1", "1 ", "0x10", "१"] {
            XCTAssertThrowsError(try EMTInstant(unixNanosecondsString: bad), bad)
            XCTAssertThrowsError(try EMTDuration(nanosecondsString: bad), bad)
        }
        XCTAssertEqual(try EMTInstant(unixNanosecondsString: "0"), .unixEpoch)
        XCTAssertEqual(try EMTDuration(nanosecondsString: "0"), .zero)
    }

    func testDurations() throws {
        XCTAssertEqual(EMTDuration.millidays(62).formatted(.millidays, precision: 1), "62.0md")
        XCTAssertEqual(EMTDuration(nanoseconds: 5_400_000_000_000).formatted(.days, precision: 4), "0.0625d")
        XCTAssertEqual(EMTDuration(nanoseconds: 5_400_000_000_000).formatted(.millidays, precision: 1), "62.5md")
        XCTAssertEqual(EMTDuration.microdays(10).formatted(.microdays, precision: 0), "10ud")
        XCTAssertEqual(EMTDuration.microdays(10).description, "0.00001d")
        XCTAssertEqual(EMTDuration(nanoseconds: -1).formatted(), "0.000d", "truncates to zero: no sign")
        XCTAssertEqual(EMTDuration.days(-3).formatted(.days, precision: 0), "-3d")
        XCTAssertEqual(EMTDuration.days(1).formatted(.days, precision: 18), "1.000000000000000000d")
        XCTAssertEqual(EMTDuration.days(4_000_000_000_000).formatted(.microdays, precision: 12), "4000000000000000000.000000000000ud")
        // 18 fraction digits in every unit, like the reference (regression: md stopped at 15, ud at 12).
        XCTAssertEqual(EMTDuration.Unit.allCases.map(\.maxPrecision), [18, 18, 18, 18, 18])
        XCTAssertEqual(EMTDuration(nanoseconds: 1).formatted(.millidays, precision: 16), "0.0000000000115740md")
        XCTAssertEqual(EMTDuration(nanoseconds: 1).formatted(.microdays, precision: 18), "0.000000011574074074ud")
        XCTAssertEqual(EMTDuration(nanoseconds: -1).formatted(.millidays, precision: 18), "-0.000000000011574074md")
        XCTAssertEqual(EMTDuration(nanoseconds: Int64.max).formatted(.microdays, precision: 18), "106751991167.300645914351851851ud")
        XCTAssertEqual(EMTDuration(nanoseconds: Int64.min).formatted(.days, precision: 18), "-106751.991167300645925925d")
        XCTAssertEqual(EMTDuration.days(4_000_000_000_000).formatted(.microdays, precision: 18), "4000000000000000000.000000000000000000ud")
        XCTAssertEqual(EMTDuration.millidays(-1500), .days(-1) - .millidays(500))
        XCTAssertEqual(EMTDuration.millidays(-1500).magnitude, .millidays(1500))
        XCTAssertEqual(-EMTDuration.microdays(1), .microdays(-1))
        XCTAssertEqual(EMTDuration.weeks(1), .days(7))
        XCTAssertEqual(EMTDuration.millidays(1).nanoseconds, 86_400_000_000)
        XCTAssertNil(EMTDuration.days(200_000).nanoseconds)
        // Negative durations within a day of Int64.min still fit (regression: they gave nil).
        XCTAssertEqual(try EMTDuration(parsing: "-106751.991d").nanoseconds, -9_223_372_022_400_000_000)
        XCTAssertEqual(EMTDuration(nanoseconds: Int64.min).nanoseconds, Int64.min)
        XCTAssertEqual(EMTDuration(nanoseconds: Int64.min + 1).nanoseconds, Int64.min + 1)
        XCTAssertEqual(EMTDuration(nanoseconds: Int64.max).nanoseconds, Int64.max)
        XCTAssertNil((EMTDuration(nanoseconds: Int64.min) - EMTDuration(nanoseconds: 1)).nanoseconds)
        XCTAssertNil((EMTDuration(nanoseconds: Int64.max) + EMTDuration(nanoseconds: 1)).nanoseconds)
        XCTAssertEqual(EMTDuration.days(200_000).nanosecondsString, "17280000000000000000")
        XCTAssertTrue(EMTDuration.microdays(-1) < .zero && .zero < EMTDuration.microdays(1))
        XCTAssertEqual([EMTDuration.days(1), .millidays(1), .zero].sorted(), [.zero, .millidays(1), .days(1)])
        XCTAssertEqual(EMTDuration.Unit.allCases.map(\.rawValue), ["d", "dd", "cd", "md", "ud"])
        // "µd" is accepted as a name for microdays and always written back as "ud".
        XCTAssertEqual(EMTDuration.Unit(symbol: "\u{00B5}d"), .microdays)
        XCTAssertNil(EMTDuration.Unit(symbol: "\u{03BC}d"), "Greek mu is not the micro sign")
        XCTAssertEqual(EMTDuration.Unit(symbol: "md"), .millidays)
        XCTAssertEqual(EMTDuration.Unit(symbol: "cd"), .centidays)
        XCTAssertNil(EMTDuration.Unit(symbol: "kd"))
        XCTAssertEqual(EMTDuration.microdays(10).formatted(EMTDuration.Unit(symbol: "\u{00B5}d")!, precision: 0), "10ud")
    }

    /// SPEC §4.5 and the brief: nothing public is called plain `year`, and nothing public
    /// hands out a floating-point day count. Checked on the sources themselves.
    func testNoBareYearAndNoFloatDayCountInPublicAPI() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<3 { root.deleteLastPathComponent() }
        let sources = root.appendingPathComponent("Sources/EarthMetricTime")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
        XCTAssertGreaterThanOrEqual(files.count, 7)
        for file in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (number, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let code = line.split(separator: "//", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
                guard code.contains("public ") else { continue }
                let where_ = "\(file.lastPathComponent):\(number + 1): \(line)"
                XCTAssertNil(code.range(of: #"\b(var|let|func|case)\s+year\b"#, options: .regularExpression), where_)
                XCTAssertNil(code.range(of: #"\byear\s*:"#, options: .regularExpression), where_)
                XCTAssertNil(code.range(of: #"->\s*(Double|Float|CGFloat|TimeInterval)\b"#, options: .regularExpression), where_)
                XCTAssertNil(code.range(of: #":\s*(Double|Float|CGFloat|TimeInterval)\b"#, options: .regularExpression), where_)
            }
        }
    }
}
