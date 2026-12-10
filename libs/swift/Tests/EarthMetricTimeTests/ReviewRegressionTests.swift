// SPDX-License-Identifier: MIT OR Apache-2.0
import XCTest

@testable import EarthMetricTime

#if canImport(Foundation)
import Foundation
#endif

/// One test per real bug found by the pre-release review (research/reviews/swift.md).
final class ReviewRegressionTests: XCTestCase {
    // MARK: B2 — untrusted input must throw, never trap

    func testDurationJustBeyondTheLimitThrowsInsteadOfTrapping() throws {
        for text in ["-4000000000000.5d", "4000000000000.5d", "4000000000000.00000000000001d",
            "4000000000001d", "-4000000000001d", "4000000000000001md", "4000000000000000001ud"] {
            XCTAssertThrowsError(try EMTDuration(parsing: text), text) { error in
                XCTAssertEqual(error as? EMTError, .outOfSupportedRange, text)
            }
        }
        // The limit itself is inside the range, in both directions, and negates cleanly.
        let top = try EMTDuration(parsing: "4000000000000d")
        let bottom = try EMTDuration(parsing: "-4000000000000d")
        XCTAssertEqual(-top, bottom)
        XCTAssertEqual(-bottom, top)
        XCTAssertEqual(bottom.magnitude, top)
        XCTAssertEqual(top, .days(EMTDuration.dayLimit))
        // 18 digits name an interval narrower than a nanosecond: it parses to its floor, the limit.
        XCTAssertEqual(try EMTDuration(parsing: "4000000000000.000000000000000001d"), top)
        // The largest value just under the limit also negates.
        let under = try EMTDuration(parsing: "3999999999999.99999999999999d")
        XCTAssertEqual(-(-under), under)
        // Decimal nanosecond strings obey the same boundary.
        XCTAssertNoThrow(try EMTDuration(nanosecondsString: "345600000000000000000000000"))
        XCTAssertThrowsError(try EMTDuration(nanosecondsString: "345600000000000000000000001"))
        XCTAssertNoThrow(try EMTDuration(nanosecondsString: "-345600000000000000000000000"))
        XCTAssertThrowsError(try EMTDuration(nanosecondsString: "-345600000000000000000000001"))
    }

    #if canImport(Foundation)
    func testDecodingAnOutOfRangeDurationThrowsInsteadOfTrapping() {
        for json in [#"["-4000000000000.5d"]"#, #"["4000000000000.5d"]"#, #"["345600000000000000000000001"]"#] {
            XCTAssertThrowsError(try JSONDecoder().decode([EMTDuration].self, from: Data(json.utf8)), json)
        }
        XCTAssertEqual(
            try JSONDecoder().decode([EMTDuration].self, from: Data(#"["-4000000000000d"]"#.utf8)),
            [EMTDuration.days(-EMTDuration.dayLimit)])
    }
    #endif

    #if canImport(_Concurrency)
    func testSwiftDurationUsesTheSameBoundaryAsParsing() {
        let limitSeconds = EMTDuration.dayLimit * 86_400
        XCTAssertEqual(EMTDuration(exactly: .seconds(limitSeconds)), .days(EMTDuration.dayLimit))
        XCTAssertEqual(EMTDuration(exactly: .seconds(-limitSeconds)), .days(-EMTDuration.dayLimit))
        XCTAssertNil(EMTDuration(exactly: .seconds(limitSeconds) + .nanoseconds(1)))
        XCTAssertNil(EMTDuration(exactly: .seconds(-limitSeconds) - .nanoseconds(1)))
        XCTAssertEqual(
            EMTDuration(exactly: .seconds(-limitSeconds) + .nanoseconds(1)).map { -$0 },
            EMTDuration(exactly: .seconds(limitSeconds) - .nanoseconds(1)))
    }
    #endif

    // MARK: Should-fix 1 — year arithmetic must throw on overflow

    func testYearArithmeticOverflowThrows() {
        XCTAssertThrowsError(try EMTInstant.unixEpoch.adding(weekYears: Int.max))
        XCTAssertThrowsError(try EMTInstant.unixEpoch.adding(weekYears: Int.min))
        XCTAssertThrowsError(try EMT.plusYears(weekYear: 1_000_000_000, day: 0, years: Int.max))
        XCTAssertThrowsError(try EMT.plusYears(weekYear: -1_000_000_000, day: 0, years: Int.min))
        XCTAssertEqual(try EMT.plusYears(weekYear: 2026, day: 0, years: 1).weekYear, 2027)
    }

    // MARK: B3 — parsing into a Date must read back as the same text

    #if canImport(Foundation)
    func testParsingIntoADateRoundTripsEveryMillidayOfADay() throws {
        var failures3 = 0, failures5 = 0
        for m in 0..<1000 {
            let text3 = "2026@346." + String(repeating: "0", count: 3 - String(m).count) + String(m)
            let date3 = try Date(text3, strategy: .emt)
            if date3.formatted(.emt.precision(3)) != text3 { failures3 += 1 }
            XCTAssertEqual(date3.formatted(.emt.precision(3)), text3)
            // Five digits: the same sweep, offset into each milliday.
            let text5 = text3 + String(format: "%02d", (m * 37) % 100)
            let date5 = try Date(text5, strategy: .emt)
            if date5.formatted(.emt.precision(5)) != text5 { failures5 += 1 }
            XCTAssertEqual(date5.formatted(.emt.precision(5)), text5)
        }
        XCTAssertEqual(failures3, 0, "was 400 of 1000 before the fix")
        XCTAssertEqual(failures5, 0)
    }
    #endif

    // MARK: Should-fix 6 — SPEC §4.1 on Apple platforms: no auto-linking of a stamp

    #if canImport(Darwin)
    func testDataDetectorFindsNoLinkInAStamp() throws {
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        for text in ["2026@346.534", "2026@046.534", "2026@100.5"] {
            let range = NSRange(text.startIndex..., in: text)
            XCTAssertEqual(detector.numberOfMatches(in: text, options: [], range: range), 0, text)
        }
    }
    #endif
}
