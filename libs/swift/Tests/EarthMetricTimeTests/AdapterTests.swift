// SPDX-License-Identifier: MIT OR Apache-2.0
import Foundation
import XCTest

@testable import EarthMetricTime

final class AdapterTests: XCTestCase {
    // MARK: Date

    func testDateToInstantIsAnExactFloor() throws {
        for (t, expected) in dateFixtures {
            let instant = EMTInstant(exactly: Date(timeIntervalSinceReferenceDate: t))
            XCTAssertEqual(instant?.unixNanosecondsString, expected, "t = \(t)")
        }
    }

    func testDateOutOfRangeAndNonFinite() {
        XCTAssertNil(EMTInstant(exactly: Date(timeIntervalSinceReferenceDate: .nan)))
        XCTAssertNil(EMTInstant(exactly: Date(timeIntervalSinceReferenceDate: .infinity)))
        XCTAssertNil(EMTInstant(exactly: Date(timeIntervalSinceReferenceDate: 1e18)))
        XCTAssertEqual(EMTInstant(Date(timeIntervalSinceReferenceDate: .infinity)), .distantFuture)
        XCTAssertEqual(EMTInstant(Date(timeIntervalSinceReferenceDate: -.infinity)), .distantPast)
        XCTAssertEqual(EMTInstant(Date(timeIntervalSinceReferenceDate: .nan)), .distantPast)
        XCTAssertEqual(EMTInstant(Date.distantPast).weekYear, 0)  // Foundation's distantPast is 0001-01-01
        XCTAssertEqual(EMTInstant(Date.distantFuture).weekYear, 4001)
    }

    func testEveryVectorInstantThroughDate() throws {
        var checked = 0
        for row in Vectors.shared.instants {
            let t = try EMTInstant(unixNanosecondsString: row.unix_ns)
            let nearest = EMTInstant(t.date())
            let up = EMTInstant(t.date(rounding: .up))
            // A Date cannot hold nanoseconds this far from 2001; what matters is that the
            // conversion is close and that `.up` never lands before the instant.
            XCTAssertGreaterThanOrEqual(up, t, row.unix_ns)
            let tolerance = EMTDuration(nanoseconds: Int64(max(1, abs(t.date().timeIntervalSinceReferenceDate).ulp * 2e9)))
            XCTAssertLessThanOrEqual((nearest - t).magnitude, tolerance, row.unix_ns)
            XCTAssertLessThanOrEqual(up - t, tolerance, row.unix_ns)
            XCTAssertEqual(up.date(rounding: .up), t.date(rounding: .up), row.unix_ns)
            checked += 1
        }
        XCTAssertEqual(checked, 6576)
    }

    /// The reason `DateRounding.up` exists: a widget entry scheduled "at" a milliday boundary
    /// must show the new reading when it is converted back.
    func testSchedulingAtMillidayBoundariesShowsTheNewReading() throws {
        let midnight = try EMTInstant(parsing: "2026@346")
        var nearestFellShort = 0
        for k in 0..<1000 {
            let boundary = midnight + .millidays(Int64(k))
            let expected = boundary.clockFace()
            XCTAssertEqual(EMTInstant(boundary.date(rounding: .up)).clockFace(), expected)
            if EMTInstant(boundary.date(rounding: .nearest)).clockFace() != expected { nearestFellShort += 1 }
        }
        // Documented hazard, not a bug: the nearest double is sometimes just before the boundary.
        XCTAssertGreaterThan(nearestFellShort, 0)
        print("EMT-NOTE nearest-rounded Date fell before \(nearestFellShort) of 1000 milliday boundaries; .up never did")
    }

    func testDateInitialiserAndProperty() throws {
        let t = try EMTInstant(parsing: "2026@346.5")
        XCTAssertEqual(Date(t), Date(timeIntervalSince1970: 1_796_904_000))
        XCTAssertEqual(Date(timeIntervalSince1970: 1_796_904_000).emtInstant, t)
        XCTAssertEqual(Date(timeIntervalSince1970: 0).emtInstant, .unixEpoch)
        XCTAssertEqual(EMTInstant.unixEpoch.stamp(precision: 3), "1970@003.000")
        XCTAssertLessThan(abs(Date(EMTInstant.now).timeIntervalSinceNow), 5)
    }

    func testAgreesWithFoundationISOCalendar() throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var checked = 0
        for row in Vectors.shared.instants where (1600...2500).contains(row.week_year) {
            let t = try EMTInstant(unixNanosecondsString: row.unix_ns)
            let date = Date(timeIntervalSince1970: Double(t.unixDay) * 86_400 + 43_200)  // noon of that day
            let c = calendar.dateComponents([.yearForWeekOfYear, .weekOfYear, .weekday], from: date)
            XCTAssertEqual(c.yearForWeekOfYear, t.weekYear, row.unix_ns)
            XCTAssertEqual(c.weekOfYear, t.week + 1, row.unix_ns)
            XCTAssertEqual(((c.weekday ?? 0) + 5) % 7, t.weekday, row.unix_ns)  // Foundation: 1 = Sunday
            checked += 1
        }
        XCTAssertGreaterThan(checked, 5000)
        print("EMT-NOTE cross-checked \(checked) vector instants against Foundation's ISO 8601 calendar")
    }

    // MARK: FormatStyle

    func testFormatStyle() throws {
        let date = try EMTInstant(parsing: "2026@346.53412").date(rounding: .up)
        XCTAssertEqual(date.formatted(.emt), "2026@346.53412")
        XCTAssertEqual(date.formatted(.emt.precision(3)), "2026@346.534")
        XCTAssertEqual(date.formatted(.emt.form(.date)), "2026@346")
        XCTAssertEqual(date.formatted(.emt.form(.restricted).precision(3)), "2026emt346.534")
        XCTAssertEqual(date.formatted(.emt.form(.url).precision(3)), "2026%40346.534")
        XCTAssertEqual(date.formatted(.emt.form(.dayCount).precision(3)), "mjd61384.534")
        XCTAssertEqual(date.formatted(.emt.form(.timeAlone)), "534emt")
        XCTAssertEqual(date.formatted(.emt.form(.timeAlone).precision(5)), "534.12emt")
        XCTAssertEqual(date.formatted(.emt.form(.timeAlone).precision(0)), "534emt", "clamped to three digits")
        XCTAssertEqual(date.formatted(.emt.form(.clockFace)), ".534")
        XCTAssertEqual(date.formatted(.emt.form(.clockFace).precision(0)), ".5", "clamped to one digit")
        XCTAssertEqual(date.formatted(.emt.form(.shortStamp)), "@346.534")
        XCTAssertEqual(date.formatted(.emt.precision(99)).count, "2026@346.".count + 18)
        let instant = try EMTInstant(parsing: "2026@346.53412")
        XCTAssertEqual(instant.formatted(), "2026@346.53412")
        XCTAssertEqual(instant.formatted(.emt.precision(9)), "2026@346.534120000")
    }

    func testParseStrategy() throws {
        let expected = try EMTInstant(parsing: "2026@346.534").date()
        XCTAssertEqual(try Date("2026@346.534", strategy: .emt), expected)
        XCTAssertEqual(try Date("2026emt346.534", strategy: .emt), expected)
        XCTAssertEqual(try Date("2026%40346.534", strategy: .emt), expected)
        XCTAssertEqual(try Date("mjd61384.534", strategy: .emt), expected)
        XCTAssertEqual(try Date("2026@346.534", strategy: EMTFormatStyle().parseStrategy), expected)
        XCTAssertEqual(try EMTFormatStyle.emt.parseStrategy.parse("2026@346.534"), expected)
        for bad in ["@346.534", ".534", "534emt", " 2026@346.534", "2025@364", ""] {
            XCTAssertThrowsError(try Date(bad, strategy: .emt), bad)
        }
    }

    func testFormatStyleIsCodableAndHashable() throws {
        let style = EMTFormatStyle.emt.form(.clockFace).precision(4)
        let data = try JSONEncoder().encode(style)
        XCTAssertEqual(try JSONDecoder().decode(EMTFormatStyle.self, from: data), style)
        XCTAssertNotEqual(style, .emt)
    }

    // MARK: Codable

    func testInstantAndDurationCodable() throws {
        struct Box: Codable, Equatable {
            var at: EMTInstant
            var span: EMTDuration
        }
        let far = try EMTInstant(parsing: "20000@100.123456789")
        let box = Box(at: far, span: far - .unixEpoch)
        let json = String(decoding: try JSONEncoder().encode(box), as: UTF8.self)
        // The instant is written as a lossless 14-digit stamp.
        XCTAssertTrue(json.contains("\"at\":\"20000@100.12345678900000\""), json)
        XCTAssertTrue(json.contains("\"span\":\"\(box.span.formatted(.days, precision: 14))\""), json)
        XCTAssertEqual(String(decoding: try JSONEncoder().encode([EMTDuration.millidays(-62)]), as: UTF8.self), #"["-0.06200000000000d"]"#)
        XCTAssertEqual(try JSONDecoder().decode(Box.self, from: Data(json.utf8)), box)
        // Shorter stamps, day counts, and the nanosecond conventions are accepted on decode.
        for text in [
            #"{"at":"2026@346.534","span":"-62.5md"}"#, #"{"at":"2026@346.534","span":"-5400000000000"}"#, #"{"at":"mjd61384.534","span":-5400000000000}"#,
            #"{"at":"1796906937600000000","span":"-5400000000000"}"#, #"{"at":1796906937600000000,"span":-5400000000000}"#,
        ] {
            let decoded = try JSONDecoder().decode(Box.self, from: Data(text.utf8))
            XCTAssertEqual(decoded.at.stamp(precision: 3), "2026@346.534", text)
            XCTAssertEqual(decoded.span.formatted(.millidays, precision: 1), "-62.5md", text)
        }
        for bad in [#"{"at":"@346.534","span":"0"}"#, #"{"at":"01","span":"0"}"#, #"{"at":"-0","span":"0"}"#, #"{"at":1.5,"span":"0"}"#, #"{"at":"2025@364","span":"0"}"#] {
            XCTAssertThrowsError(try JSONDecoder().decode(Box.self, from: Data(bad.utf8)), bad)
        }
    }

    /// Lossless on every vector instant, to the nanosecond, including the ones beyond Int64.
    func testCodableIsLosslessOnEveryVectorInstant() throws {
        let all = try Vectors.shared.instants.map { try EMTInstant(unixNanosecondsString: $0.unix_ns) }
        let data = try JSONEncoder().encode(all)
        XCTAssertEqual(try JSONDecoder().decode([EMTInstant].self, from: data), all)
        for t in all { XCTAssertEqual(try EMTInstant(parsing: t.losslessStamp), t) }
        XCTAssertEqual(all.count, 6576)
    }

    // MARK: Duration and Clock

    func testSwiftDuration() {
        XCTAssertEqual(EMTDuration(Duration.seconds(86_400)), .days(1))
        XCTAssertEqual(EMTDuration(Duration.milliseconds(86_400)), .millidays(1))
        XCTAssertEqual(Duration(EMTDuration.millidays(1)), .milliseconds(86_400))
        XCTAssertEqual(Duration(EMTDuration.microdays(-3)), .microseconds(-259_200))
        XCTAssertEqual(Duration(EMTDuration(nanoseconds: -1)), .nanoseconds(-1))
        // Finer than a nanosecond truncates toward zero, in both directions.
        let sliver = Duration(secondsComponent: 0, attosecondsComponent: 1_999_999_999)
        XCTAssertEqual(EMTDuration(sliver), EMTDuration(nanoseconds: 1))
        XCTAssertEqual(EMTDuration(.zero - sliver), EMTDuration(nanoseconds: -1))
        XCTAssertNil(EMTDuration(exactly: .seconds(Int64.max)))
        for ns: Int64 in [0, 1, -1, 86_399_999_999_999, -86_400_000_000_001, 123_456_789_012_345, .max, .min] {
            XCTAssertEqual(EMTDuration(Duration(EMTDuration(nanoseconds: ns))), EMTDuration(nanoseconds: ns))
            XCTAssertEqual(Duration(EMTDuration(nanoseconds: ns)), .nanoseconds(ns))
        }
    }

    func testInstantProtocol() throws {
        let t = try EMTInstant(parsing: "2026@346.534")
        XCTAssertEqual(t.advanced(by: .seconds(86.4)).stamp(precision: 3), "2026@346.535")
        XCTAssertEqual(t.advanced(by: .seconds(-86_400)).stamp(precision: 3), "2026@345.534")
        let span = t.duration(to: t.advanced(by: .milliseconds(1500)))  // unambiguous: a Swift Duration
        XCTAssertEqual(span, .milliseconds(1500))
    }

    func testClockSleepsUntilAnInstant() async throws {
        let clock = EMTClock()
        let start = clock.now
        let deadline = start.advanced(by: .milliseconds(50))
        try await clock.sleep(until: deadline)
        XCTAssertGreaterThanOrEqual(clock.now, deadline)
        XCTAssertLessThan(clock.now - start, EMTDuration(nanoseconds: 5_000_000_000))
        try await Task.sleep(until: clock.now, clock: .emt)  // a deadline in the past returns at once
        XCTAssertEqual(clock.minimumResolution, .nanoseconds(1))
    }

    // MARK: README and SPEC §4

    func testTheReadmeExample() throws {
        XCTAssertEqual(Date.now.formatted(.emt).count, "2026@346.53412".count)
        let t = try EMTInstant(parsing: "2026@346.534")
        XCTAssertEqual(t.timeAlone(), "534emt")
        XCTAssertTrue((t.weekYear, t.day, t.weekday, t.week, t.quarter) == (2026, 346, 3, 49, 3))
        XCTAssertEqual((t + .millidays(466)).stamp(precision: 3), "2026@347.000")
    }

    /// SPEC §4.2: in a URL a stamp goes in the path or query with %40, never after "//".
    func testURLFormIsNotMistakenForUserAtHost() throws {
        for text in ["2026@346.534", "2026@046.534", "2026@100.5"] {
            let t = try EMTInstant(parsing: text)
            let precision = text.split(separator: ".")[1].count
            let escaped = t.urlStamp(precision: precision)
            XCTAssertFalse(escaped.contains("@"))
            for string in ["https://earthmetrictime.com/at/\(escaped)", "https://earthmetrictime.com/?t=\(escaped)"] {
                let components = try XCTUnwrap(URLComponents(string: string), string)
                XCTAssertEqual(components.host, "earthmetrictime.com", string)
                XCTAssertNil(components.user, string)
                XCTAssertTrue((components.path + (components.query ?? "")).contains(text), string)
                // And what comes back out of the URL parses to the same instant.
                let carried = components.queryItems?.first?.value ?? String(components.path.dropFirst(4))
                XCTAssertEqual(try EMTInstant(parsing: carried), t, string)
            }
            // The hazard itself: directly after "//", the same characters are a user name and a host.
            let hazard = URLComponents(string: "http://\(text)/")
            XCTAssertEqual(hazard?.user, String(text.prefix(4)), "a stamp after // is read as user@host")
        }
    }

    // MARK: Compile-time shape

    func testConformances() {
        func requireValueSemantics<T: Sendable & Codable & Hashable & Comparable>(_: T.Type) {}
        requireValueSemantics(EMTInstant.self)
        requireValueSemantics(EMTDuration.self)
        func requireSendable<T: Sendable>(_: T.Type) {}
        requireSendable(EMTFields.self)
        requireSendable(EMTError.self)
        requireSendable(EMTFormatStyle.self)
        requireSendable(EMTClock.self)
    }
}
