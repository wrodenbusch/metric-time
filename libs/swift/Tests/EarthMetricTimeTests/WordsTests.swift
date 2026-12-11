// SPDX-License-Identifier: MIT OR Apache-2.0
import XCTest

@testable import EarthMetricTime

/// SPEC §3a (draft 6): 1-based labels, dates in words, strict reading, recurrences.
final class WordsTests: XCTestCase {
    let v = Vectors.shared

    func testDraft6SectionsAreComplete() {
        XCTAssertEqual(v.spec_version, "1.0-draft7")
        XCTAssertEqual(v.words.count, 377)
        XCTAssertEqual(v.words_bad.count, 17)
        XCTAssertEqual(v.recur_quarter.count, 60)
        XCTAssertEqual(v.recur_year.count, 25)
        XCTAssertEqual(v.next_quarterly.count, 60)
    }

    func testWordsVectors() throws {
        for row in v.words {
            let y = row.week_year
            let (_, day) = try EMT.parseWords(row.day)  // the "day" form carries the day number
            let l = try EMT.labels(weekYear: y, day: day)
            XCTAssertEqual(l.isoWeek, row.iso_week, row.day)
            XCTAssertEqual(l.isoWeekday, row.iso_weekday, row.day)
            XCTAssertEqual(l.quarterNumber, row.quarter_number, row.day)
            XCTAssertEqual(l.weekOfQuarter, row.week_of_quarter, row.day)
            XCTAssertEqual(l.weekdayName, row.weekday_name, row.day)
            XCTAssertEqual(l.isLeapWeek, row.leap_week, row.day)

            // The same labels through the instant and through its fields.
            let t = try EMTInstant(weekYear: y, day: day, nanosecondOfDay: 12_345)
            XCTAssertEqual(t.labels, l)
            XCTAssertEqual(t.isoWeek, row.iso_week)
            XCTAssertEqual(t.isoWeekday, row.iso_weekday)
            XCTAssertEqual(t.quarterNumber, row.quarter_number)
            XCTAssertEqual(t.weekOfQuarter, row.week_of_quarter)
            XCTAssertEqual(t.weekdayName, row.weekday_name)
            let f = t.fields
            XCTAssertEqual(f.labels, l)
            XCTAssertEqual(
                [f.isoWeek, f.isoWeekday, f.quarterNumber ?? -1, f.weekOfQuarter ?? -1],
                [row.iso_week, row.iso_weekday, row.quarter_number ?? -1, row.week_of_quarter ?? -1])
            XCTAssertEqual(f.weekdayName, row.weekday_name)

            let expected: [(EMT.WordsStyle, String)] = [
                (.day, row.day), (.quarter, row.quarter), (.season, row.season), (.ofYear, row.year),
                (.week, row.week), (.display, row.display),
            ]
            for (style, text) in expected {
                XCTAssertEqual(try EMT.words(weekYear: y, day: day, style: style), text, "\(y) \(day) \(style)")
                XCTAssertEqual(t.words(style), text)
                if style != .display {
                    let back = try EMT.parseWords(text)
                    XCTAssertEqual(back.weekYear, y, text)
                    XCTAssertEqual(back.day, day, text)
                    XCTAssertEqual(try EMTInstant(parsingWords: text), t.startOfDay, text)
                }
            }
            // "Autumn" reads the same as "Fall".
            if row.season.contains(" of Fall ") {
                let autumn = row.season.replacingOccurrences(of: " of Fall ", with: " of Autumn ")
                XCTAssertEqual(try EMT.parseWords(autumn).day, day, autumn)
            }
        }
        print("EMT-VECTORS words: \(v.words.count) passed")
    }

    func testWordsBadVectors() {
        for s in v.words_bad {
            XCTAssertThrowsError(try EMT.parseWords(s), s)
            XCTAssertThrowsError(try EMTInstant(parsingWords: s), s)
        }
        print("EMT-VECTORS words_bad: \(v.words_bad.count) rejected")
    }

    func testRecurQuarterVectors() throws {
        for row in v.recur_quarter {
            XCTAssertEqual(
                try EMT.nthWeekdayOfQuarter(
                    weekYear: row.week_year, quarterNumber: row.quarter_number, n: row.n, isoWeekday: row.iso_weekday),
                row.day, "\(row)")
        }
        print("EMT-VECTORS recur_quarter: \(v.recur_quarter.count) passed")
    }

    func testRecurYearVectors() throws {
        for row in v.recur_year {
            XCTAssertEqual(
                try EMT.nthWeekdayOfYear(weekYear: row.week_year, n: row.n, isoWeekday: row.iso_weekday), row.day, "\(row)")
        }
        print("EMT-VECTORS recur_year: \(v.recur_year.count) passed")
    }

    func testNextQuarterlyVectors() throws {
        for row in v.next_quarterly {
            let after = try EMTInstant(unixNanosecondsString: row.after_unix_ns)
            XCTAssertEqual(
                try EMT.nextQuarterly(after: after, n: row.n, isoWeekday: row.iso_weekday).unixNanosecondsString,
                row.next_unix_ns, row.after_unix_ns)
            XCTAssertEqual(try after.nextQuarterly(n: row.n, isoWeekday: row.iso_weekday).unixNanosecondsString, row.next_unix_ns)
        }
        print("EMT-VECTORS next_quarterly: \(v.next_quarterly.count) passed")
    }

    func testSpecExamples() throws {
        let t = try EMTInstant(parsing: "2026@346.534")
        XCTAssertEqual(t.words(.day), "2026 day 346")
        XCTAssertEqual(t.words(), "the 11th Thursday of Q4 2026")
        XCTAssertEqual(t.words(.ofYear), "the 50th Thursday of 2026")
        XCTAssertEqual(t.words(.week), "Thursday of week 50, 2026")
        XCTAssertEqual(t.words(.display), "Thursday · week 50 · Q4")
        XCTAssertEqual(try EMT.parseWords("the first Thursday of Spring 2026".replacingOccurrences(of: "first", with: "1st")).day, 94)
        XCTAssertEqual(try EMT.words(weekYear: 2026, day: 367, style: .quarter), "leap Thursday 2026")
        XCTAssertEqual(try EMT.words(weekYear: 2026, day: 367, style: .display), "Thursday · leap week")
        // "every third Monday of the quarter" falls on the same day numbers every year.
        for y in [2025, 2026, 2027] {
            XCTAssertEqual(
                try (1...4).map { try EMT.nthWeekdayOfQuarter(weekYear: y, quarterNumber: $0, n: 3, isoWeekday: 1) },
                [14, 105, 196, 287])
        }
        // The last Friday of a quarter is its 13th.
        XCTAssertEqual(
            try EMT.nthWeekdayOfQuarter(weekYear: 2026, quarterNumber: 2, n: -1, isoWeekday: 5),
            try EMT.nthWeekdayOfQuarter(weekYear: 2026, quarterNumber: 2, n: 13, isoWeekday: 5))
    }

    func testOrdinals() {
        let cases = [(1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (10, "10th"), (11, "11th"), (12, "12th"),
            (13, "13th"), (20, "20th"), (21, "21st"), (22, "22nd"), (23, "23rd"), (52, "52nd"), (53, "53rd"),
            (101, "101st"), (111, "111th"), (112, "112th")]
        for (n, s) in cases { XCTAssertEqual(EMT.ordinal(n), s) }
    }

    func testOutOfRangeArgumentsThrowRatherThanTrap() {
        XCTAssertThrowsError(try EMT.labels(weekYear: 2025, day: 364))
        XCTAssertThrowsError(try EMT.words(weekYear: 2026, day: -1))
        XCTAssertThrowsError(try EMT.words(weekYear: Int(Int32.max) * 4, day: 0))
        for (q, n, wd) in [(0, 1, 1), (5, 1, 1), (1, 0, 1), (1, 14, 1), (1, -14, 1), (1, 1, 0), (1, 1, 8), (1, Int.min, 1)] {
            XCTAssertThrowsError(try EMT.nthWeekdayOfQuarter(weekYear: 2026, quarterNumber: q, n: n, isoWeekday: wd))
        }
        XCTAssertThrowsError(try EMT.nthWeekdayOfYear(weekYear: 2025, n: 53, isoWeekday: 1))
        XCTAssertThrowsError(try EMT.nthWeekdayOfYear(weekYear: 2025, n: -53, isoWeekday: 1))
        XCTAssertThrowsError(try EMT.nthWeekdayOfYear(weekYear: 2026, n: Int.max, isoWeekday: 1))
        XCTAssertEqual(try EMT.nthWeekdayOfYear(weekYear: 2026, n: -53, isoWeekday: 1), 0)
        XCTAssertThrowsError(try EMTInstant.distantFuture.nextQuarterly(n: 13, isoWeekday: 7))
        for s in ["99999999999999999999 day 000", "1000000001 day 000", "-1000000001 day 000",
            "leap Thursday 99999999999999999999999", "Thursday of week 99, 2026", "the 99th Thursday of 2026",
            "2026 day 999", "the 1st Thursday of Q4 2026\n", "\u{FF12}026 day 000", "2026 day ０００"] {
            XCTAssertThrowsError(try EMT.parseWords(s), s)
        }
        // Negative and long years are read when canonical.
        XCTAssertEqual(try EMT.parseWords("-0001 day 000").weekYear, -1)
        XCTAssertEqual(try EMT.parseWords("leap Monday 10004").weekYear, 10004)
        XCTAssertThrowsError(try EMT.parseWords("leap Monday 010004"))
    }
}
