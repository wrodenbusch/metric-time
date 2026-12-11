// SPDX-License-Identifier: MIT OR Apache-2.0
import XCTest

@testable import EarthMetricTime

/// SPEC draft 7: units of duration (§3b), durations in words, moons (§3a).
final class Draft7Tests: XCTestCase {
    let v = Vectors.shared

    func testDraft7SectionsAreComplete() {
        XCTAssertEqual(v.units.count, 5)
        XCTAssertEqual(v.duration_units.count, 52)
        XCTAssertEqual(v.duration_words.count, 50)
        XCTAssertEqual(v.duration_words_ok.count, 19)
        XCTAssertEqual(v.duration_words_bad.count, 24)
        XCTAssertEqual(v.moons.count, 377)
        XCTAssertEqual(v.moons_bad.count, 14)
    }

    func testUnitsVectors() throws {
        XCTAssertEqual(v.units.map(\.symbol), EMTDuration.Unit.allCases.map(\.symbol))
        let constants = [EMTDuration.day, .deciday, .centiday, .milliday, .microday]
        let raw = [EMT.nanosecondsPerDay, EMT.nanosecondsPerDeciday, EMT.nanosecondsPerCentiday,
            EMT.nanosecondsPerMilliday, EMT.nanosecondsPerMicroday]
        for (i, row) in v.units.enumerated() {
            let unit = try XCTUnwrap(EMTDuration.Unit(symbol: row.symbol), row.symbol)
            XCTAssertEqual(unit.specName, row.name)
            XCTAssertEqual(String(unit.nanoseconds), row.ns, row.name)
            XCTAssertEqual(String(raw[i]), row.ns, row.name)
            XCTAssertEqual(constants[i].nanosecondsString, row.ns, row.name)
            XCTAssertEqual(unit.duration, constants[i])
            XCTAssertEqual(try EMTDuration(parsing: "1" + row.symbol), constants[i])
        }
        XCTAssertEqual(EMTDuration.decidays(3), .deciday + .deciday + .deciday)
        XCTAssertEqual(EMTDuration.centidays(-150), try EMTDuration(parsing: "-1.5d"))
        print("EMT-VECTORS units: \(v.units.count) passed")
    }

    func testDurationUnitsVectors() throws {
        for row in v.duration_units {
            let d = try EMTDuration(nanosecondsString: row.ns)
            for (text, parsed, unit, p) in [
                (row.dd0, row.parsed_dd0, EMTDuration.Unit.decidays, 0), (row.dd3, row.parsed_dd3, .decidays, 3),
                (row.dd13, row.parsed_dd13, .decidays, 13), (row.cd0, row.parsed_cd0, .centidays, 0),
                (row.cd2, row.parsed_cd2, .centidays, 2), (row.cd12, row.parsed_cd12, .centidays, 12),
            ] {
                XCTAssertEqual(d.formatted(unit, precision: p), text, row.ns)
                let back = try EMTDuration(parsing: text)
                XCTAssertEqual(back.nanosecondsString, parsed, text)
                XCTAssertEqual(back.formatted(unit, precision: p), text, "format(parse(s)) == s")
            }
        }
        // The default output does not change.
        XCTAssertEqual(EMTDuration.centiday.formatted(), "0.010d")
        print("EMT-VECTORS duration_units: \(v.duration_units.count) passed")
    }

    func testDurationWordsVectors() throws {
        for row in v.duration_words {
            let d = try EMTDuration(nanosecondsString: row.ns)
            let cases: [(String, EMTDuration.Unit?, EMTDuration.WordsStyle, Int)] = [
                (row.auto_short, nil, .short, 0), (row.auto_formal, nil, .formal, 0),
                (row.short_cd0, .centidays, .short, 0), (row.formal_cd0, .centidays, .formal, 0),
                (row.short_cd2, .centidays, .short, 2), (row.formal_cd2, .centidays, .formal, 2),
                (row.short_dd1, .decidays, .short, 1), (row.formal_dd1, .decidays, .formal, 1),
                (row.short_d3, .days, .short, 3), (row.formal_d3, .days, .formal, 3),
                (row.short_md0, .millidays, .short, 0), (row.formal_md0, .millidays, .formal, 0),
                (row.short_ud0, .microdays, .short, 0), (row.formal_ud0, .microdays, .formal, 0),
            ]
            for (text, unit, style, p) in cases {
                XCTAssertEqual(d.words(unit, style: style, precision: p), text, "\(row.ns) \(String(describing: unit)) \(style) \(p)")
                // What is written reads back, to a value that writes the same text.
                let back = try EMTDuration(parsingWords: text)
                XCTAssertEqual(back.words(unit ?? d.automaticUnit, style: style, precision: p), text, text)
            }
        }
        // The specification's examples.
        XCTAssertEqual(EMTDuration(nanoseconds: 1_800_000_000_000).words(), "2 centi")
        XCTAssertEqual(EMTDuration(nanoseconds: 10_800_000_000_000).words(), "1 deci")
        XCTAssertEqual(EMTDuration(nanoseconds: 129_600_000_000_000).words(), "1 day")
        XCTAssertEqual(EMTDuration.centidays(2).words(style: .formal), "2 centidays")
        XCTAssertEqual(EMTDuration.days(1).words(.days, precision: 1), "1.0 days")
        XCTAssertEqual(EMTDuration.days(-1).words(), "-1 day")
        print("EMT-VECTORS duration_words: \(v.duration_words.count) passed")
    }

    func testDurationWordsOkAndBad() throws {
        for row in v.duration_words_ok {
            XCTAssertEqual(try EMTDuration(parsingWords: row.input).nanosecondsString, row.ns, row.input)
        }
        for s in v.duration_words_bad {
            XCTAssertThrowsError(try EMTDuration(parsingWords: s), String(reflecting: s))
        }
        for s in ["4000000000001 days", "1 µd", "2 centi\n", "2\u{00A0}centi", "２ centi", "1.1234567890123456789 days"] {
            XCTAssertThrowsError(try EMTDuration(parsingWords: s), String(reflecting: s))
        }
        print("EMT-VECTORS duration_words_ok: \(v.duration_words_ok.count) passed")
        print("EMT-VECTORS duration_words_bad: \(v.duration_words_bad.count) rejected")
    }

    func testMoonsVectors() throws {
        for row in v.moons {
            let l = try EMT.labels(weekYear: row.week_year, day: row.day)
            XCTAssertEqual(l.moon, row.moon, "\(row.week_year) \(row.day)")
            XCTAssertEqual(l.dayOfMoon, row.day_of_moon, "\(row.week_year) \(row.day)")
            let t = try EMTInstant(weekYear: row.week_year, day: row.day, nanosecondOfDay: 1)
            XCTAssertEqual(t.moon, row.moon)
            XCTAssertEqual(t.dayOfMoon, row.day_of_moon)
            XCTAssertEqual(t.fields.moon, row.moon)
            XCTAssertEqual(t.fields.dayOfMoon, row.day_of_moon)
            XCTAssertEqual(try EMT.words(weekYear: row.week_year, day: row.day, style: .moon), row.words)
            XCTAssertEqual(t.words(.moon), row.words)
            let back = try EMT.parseWords(row.words)
            XCTAssertEqual(back.weekYear, row.week_year, row.words)
            XCTAssertEqual(back.day, row.day, row.words)
        }
        XCTAssertEqual(try EMTInstant(parsing: "2026@094").words(.moon), "moon 4, day 11, 2026")
        XCTAssertEqual(try EMTInstant(parsingWords: "moon 13, day 11, 2026").day, 346)
        print("EMT-VECTORS moons: \(v.moons.count) passed")
    }

    func testMoonsBad() {
        for s in v.moons_bad {
            XCTAssertThrowsError(try EMT.parseWords(s), s)
        }
        XCTAssertThrowsError(try EMT.parseWords("moon 99, day 1, 2026"))
        XCTAssertThrowsError(try EMT.parseWords("moon 1, day 1, 1000000001"))
        print("EMT-VECTORS moons_bad: \(v.moons_bad.count) rejected")
    }
}
