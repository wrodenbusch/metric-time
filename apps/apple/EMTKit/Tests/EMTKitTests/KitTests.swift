import Foundation
import XCTest

@testable import EMTKit
@testable import EarthMetricTime

final class SpokenTests: XCTestCase {
    func testTheSpecExample() throws {
        XCTAssertEqual(EMTSpoken.time(try EMTInstant(parsing: "2026@346.534")), "five thirty-four E M T")
    }

    /// SPEC §3 (draft 4): applications that speak a time must match the `spoken` vectors.
    func testEverySpokenVector() throws {
        let url = repositoryRoot
        struct File: Decodable {
            struct Row: Decodable {
                let millidays: Int
                let text: String
            }
            let spoken: [Row]
        }
        let file = try JSONDecoder().decode(File.self, from: Data(contentsOf: url.appendingPathComponent("vectors/vectors.json")))
        XCTAssertEqual(file.spoken.count, 1000)
        for row in file.spoken {
            let nanos = Int64(row.millidays) * EMT.nanosecondsPerMilliday
            XCTAssertEqual(EMTSpoken.time(nanosecondOfDay: nanos), row.text, "\(row.millidays)")
            XCTAssertEqual(EMTSpoken.time(nanosecondOfDay: nanos + EMT.nanosecondsPerMilliday - 1), row.text, "truncated, not rounded")
        }
        print("EMT-VECTORS spoken: \(file.spoken.count) passed")
    }

    func testMillidays() {
        let expected: [(Int, String)] = [
            (534, "five thirty-four"), (500, "five hundred"), (505, "five oh five"), (41, "zero forty-one"),
            (5, "zero oh five"), (0, "zero hundred"), (999, "nine ninety-nine"), (110, "one ten"),
            (212, "two twelve"), (620, "six twenty"), (100, "one hundred"), (19, "zero nineteen"),
        ]
        for (value, words) in expected { XCTAssertEqual(EMTSpoken.millidays(value), words) }
        for value in 0...999 {  // every reading is speakable and distinct
            XCTAssertFalse(EMTSpoken.millidays(value).isEmpty)
        }
        XCTAssertEqual(Set((0...999).map(EMTSpoken.millidays)).count, 1000)
    }

    func testOtherPrecisions() throws {
        let t = try EMTInstant(parsing: "2026@346.53412")
        XCTAssertEqual(EMTSpoken.time(t, fractionDigits: 5), "five thirty-four point one two E M T")
        XCTAssertEqual(EMTSpoken.time(t, fractionDigits: 2), "point five three E M T")
        XCTAssertEqual(EMTSpoken.time(t, fractionDigits: 1), "point five E M T")
        XCTAssertEqual(EMTSpoken.time(t, fractionDigits: 0), "")
        XCTAssertEqual(EMTSpoken.time(nanosecondOfDay: 46_137_600_000_000), "five thirty-four E M T")
        XCTAssertEqual(EMTSpoken.time(nanosecondOfDay: -1), "")
        XCTAssertEqual(EMTSpoken.stamp(t), "2026 at day 346, five thirty-four E M T")
        XCTAssertEqual(EMTSpoken.stamp(t, fractionDigits: 0), "2026 at day 346")
        XCTAssertEqual(EMTSpoken.date(t), "day 346 of 2026")
    }

    func testDurations() {
        XCTAssertEqual(EMTSpoken.duration(EMTDuration(nanoseconds: 5_400_000_000_000)), "62.5 millidays")
        XCTAssertEqual(EMTSpoken.duration(.millidays(1)), "1 milliday")
        XCTAssertEqual(EMTSpoken.duration(.millidays(62)), "62 millidays")
        XCTAssertEqual(EMTSpoken.duration(.days(1), unit: .days, precision: 2), "1 day")
        XCTAssertEqual(EMTSpoken.duration(.millidays(250), unit: .days, precision: 2), "0.25 days")
        XCTAssertEqual(EMTSpoken.duration(.millidays(-100), unit: .days, precision: 1), "minus 0.1 days")
        XCTAssertEqual(EMTSpoken.duration(.microdays(10), unit: .microdays, precision: 0), "10 microdays")
        XCTAssertEqual(EMTSpoken.duration(.centidays(2), unit: .centidays, precision: 0), "2 centidays")
        XCTAssertEqual(EMTSpoken.duration(.deciday, unit: .decidays, precision: 1), "1 deciday")
    }

    func testNames() {
        XCTAssertEqual(EMTNames.weekday(0), "Monday")
        XCTAssertEqual(EMTNames.weekday(6), "Sunday")
        XCTAssertEqual(EMTNames.shortWeekday(-1), "Sun")
        let q1 = try! EMT.labels(weekYear: 2026, day: 0), q4 = try! EMT.labels(weekYear: 2026, day: 346)
        let leap = try! EMT.labels(weekYear: 2026, day: 368)
        XCTAssertEqual([q1, q4, leap].map(EMTNames.quarter), ["Q1", "Q4", "leap week"])
        XCTAssertEqual([q1, q4, leap].map(EMTNames.shortQuarter), ["Q1", "Q4", "LW"])
        XCTAssertEqual([q1, q4, leap].map(EMTNames.spokenQuarter), ["the first quarter", "the fourth quarter", "the leap week"])
    }
}

final class ConverterTests: XCTestCase {
    let now = try! EMTInstant(parsing: "2026@346.53412")

    func testParsesEveryStorableFormAndTrimsOnlyWhiteSpace() throws {
        let cases: [(String, EMTConverter.InputKind, String, EMTDuration)] = [
            ("2026@346.534", .stamp, "2026@346.534000000", .millidays(1)),
            ("  2026@346.534\n", .stamp, "2026@346.534000000", .millidays(1)),
            ("2026@346", .stamp, "2026@346.000000000", .days(1)),
            ("2026@346.5", .stamp, "2026@346.500000000", .millidays(100)),
            ("2026@346.53412", .stamp, "2026@346.534120000", .microdays(10)),
            ("2026emt346.53", .restricted, "2026@346.530000000", .millidays(10)),
            ("2026%40346.534", .url, "2026@346.534000000", .millidays(1)),
            ("mjd61384.534", .dayCount, "2026@346.534000000", .millidays(1)),
            ("MJD 61384", .dayCount, "2026@346.000000000", .days(1)),
            ("625emt", .timeToday, "2026@346.625000000", .millidays(1)),
            ("625 EMT", .timeToday, "2026@346.625000000", .millidays(1)),
            ("041.6emt", .timeToday, "2026@346.041600000", .microdays(100)),
            ("the 11th Thursday of Q4 2026", .words, "2026@346.000000000", .days(1)),
            (" Thursday of week 50, 2026\n", .words, "2026@346.000000000", .days(1)),
            ("leap Friday 2026", .words, "2026@368.000000000", .days(1)),
            ("2026 day 346", .words, "2026@346.000000000", .days(1)),
        ]
        for (text, kind, stamp, span) in cases {
            let parsed = try EMTConverter.parse(text, now: now)
            XCTAssertEqual(parsed.kind, kind, text)
            XCTAssertEqual(parsed.instant.stamp(precision: 9), stamp, text)
            XCTAssertEqual(parsed.span, span, text)
        }
    }

    func testStaysStrict() {
        for bad in ["", "534", ".534", "@346.534", "2026@346.534Z", "2026 @ 346", "2025@364", "12:48", "2026-12-10", "534 emt", "the 11st Thursday of Q4 2026", "thursday of week 50, 2026", "leap Thursday 2025"] {
            XCTAssertThrowsError(try EMTConverter.parse(bad, now: now), bad)
        }
        // And every string the specification says a parser must reject stays rejected
        // (apart from the two that differ only by the white space the UI trims, and the
        // forms the converter deliberately adds: the URL spelling and a time alone).
        let url = repositoryRoot
        struct Bad: Decodable { let parse_bad: [String] }
        let bad = try! JSONDecoder().decode(Bad.self, from: Data(contentsOf: url.appendingPathComponent("vectors/vectors.json")))
        XCTAssertEqual(bad.parse_bad.count, 41)
        let allowed: Set<String> = ["2026@346.534 ", " 2026@346.534", "2026@346.534\n", "2026%40346.534", "534emt"]
        var rejected = 0
        for text in bad.parse_bad where !allowed.contains(text) {
            XCTAssertThrowsError(try EMTConverter.parse(text, now: now), String(reflecting: text))
            rejected += 1
        }
        XCTAssertEqual(rejected, 36)
    }

    func testDescribesSpans() {
        XCTAssertEqual(EMTConverter.describe(span: .millidays(1)), "one milliday (86.4 s)")
        XCTAssertEqual(EMTConverter.describe(span: .days(1)), "one whole day")
        XCTAssertEqual(EMTConverter.describe(span: EMTDuration(nanoseconds: 1)), "less than a microday")
        XCTAssertEqual(EMTConverter.span(fractionDigits: 18), EMTDuration(nanoseconds: 1))
    }

    func testEMTRows() {
        let rows = EMTConverter.emtRows(for: now, precision: 3)
        XCTAssertEqual(rows.map(\.id), ["stamp", "time", "date", "calendar", "words", "mjd", "restricted"])
        XCTAssertEqual(rows.map(\.value), [
            "2026@346.534", "534emt", "2026@346", "Thursday · week 50 · Q4", "the 11th Thursday of Q4 2026",
            "mjd61384.534", "2026emt346.534",
        ])
        XCTAssertEqual(rows[0].spoken, "2026 at day 346, five thirty-four E M T")
        XCTAssertEqual(rows[3].spoken, "Thursday, week 50, the fourth quarter")
        XCTAssertEqual(rows[4].spoken, "the 11th Thursday of the fourth quarter of 2026")
        XCTAssertEqual(rows[5].spoken, "Modified Julian Date 61384.534")
        XCTAssertEqual(EMTConverter.emtRows(for: now, precision: 5).map(\.value).prefix(2), ["2026@346.53412", "534.12emt"])
        XCTAssertEqual(EMTConverter.emtRows(for: now, precision: 0).map(\.value).prefix(2), ["2026@346", "534emt"])
    }

    func testOrdinaryRows() throws {
        let rows = EMTConverter.ordinaryRows(
            for: try EMTInstant(parsing: "2026@346.534"), timeZone: TimeZone(identifier: "America/Chicago")!,
            locale: Locale(identifier: "en_US"))
        XCTAssertEqual(rows.map(\.id), ["local", "utc", "unix"])
        XCTAssertTrue(rows[0].value.contains("December 10, 2026"), rows[0].value)
        XCTAssertTrue(rows[0].value.contains("6:48:57"), rows[0].value)
        XCTAssertEqual(rows[0].label, "Your time (America/Chicago)")
        XCTAssertEqual(rows[1].value, "2026-12-10T12:48:57Z")
        XCTAssertEqual(rows[2].value, "1796906937")
    }
}

final class CivilTests: XCTestCase {
    func testCivilDateIsTheInverseOfTheReferenceAlgorithm() throws {
        let url = repositoryRoot
        struct Rows: Decodable {
            struct Row: Decodable { let unix_ns: String }
            let instants: [Row]
        }
        let rows = try JSONDecoder().decode(Rows.self, from: Data(contentsOf: url.appendingPathComponent("vectors/vectors.json")))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var againstFoundation = 0
        for row in rows.instants {
            let t = try EMTInstant(unixNanosecondsString: row.unix_ns)
            let c = UTCCivilTime(t)
            XCTAssertEqual(EMT.daysFromCivil(Int64(c.gregorianYear), Int64(c.month), Int64(c.dayOfMonth)), t.unixDay, row.unix_ns)
            XCTAssertEqual(
                Int64(c.hour) * 3_600_000_000_000 + Int64(c.minute) * 60_000_000_000 + Int64(c.second) * 1_000_000_000
                    + Int64(c.nanosecond), t.nanosecondOfDay, row.unix_ns)
            XCTAssertTrue((1...12).contains(c.month) && (1...31).contains(c.dayOfMonth))
            if (1600...9999).contains(c.gregorianYear) {  // Foundation's "Gregorian" calendar is Julian before 1582
                let noon = Date(timeIntervalSince1970: Double(t.unixDay) * 86_400 + 43_200)
                let f = calendar.dateComponents([.year, .month, .day], from: noon)
                XCTAssertEqual([f.year, f.month, f.day], [c.gregorianYear, c.month, c.dayOfMonth], row.unix_ns)
                againstFoundation += 1
            }
        }
        XCTAssertEqual(rows.instants.count, 6576)
        XCTAssertGreaterThan(againstFoundation, 6000)
    }

    func testISO8601() throws {
        XCTAssertEqual(UTCCivilTime(.unixEpoch).iso8601, "1970-01-01T00:00:00Z")
        XCTAssertEqual(UTCCivilTime(EMTInstant(unixNanoseconds: -1)).iso8601, "1969-12-31T23:59:59Z")
        XCTAssertEqual(UTCCivilTime(try EMTInstant(parsing: "2026@368")).iso8601, "2027-01-01T00:00:00Z")
        XCTAssertEqual(UTCCivilTime(try EMTInstant(parsing: "mjd0")).iso8601, "1858-11-17T00:00:00Z")
        XCTAssertEqual(UTCCivilTime(try EMTInstant(parsing: "12345@000")).iso8601, "+012345-01-01T00:00:00Z")
        XCTAssertEqual(UTCCivilTime(try EMTInstant(parsing: "-0044@100.25")).iso8601.prefix(8), "-000044-")
    }
}

final class MyDayTests: XCTestCase {
    let chicago = TimeZone(identifier: "America/Chicago")!
    let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    let london = TimeZone(identifier: "Europe/London")!

    func date(_ iso: String) -> Date { try! Date(iso, strategy: .iso8601) }

    func testChicagoInWinter() {
        let rows = MyDay.rows(for: DayAnchor.defaults, on: date("2026-12-10T18:00:00Z"), timeZone: chicago)
        XCTAssertEqual(rows.map(\.anchor.id), ["wake", "start", "lunch", "finish", "dinner", "sleep"])
        // UTC−6: 07:00 is 13:00 UTC, 13/24 of the day.
        XCTAssertEqual(rows.map(\.clockFace), [".541", ".625", ".770", ".979", ".041", ".208"])
        XCTAssertEqual(rows.map(\.dayOffset), [0, 0, 0, 0, 1, 1])
        XCTAssertEqual(rows.map(\.dateStamp), ["2026@346", "2026@346", "2026@346", "2026@346", "2026@347", "2026@347"])
        XCTAssertEqual(rows[0].timeAlone, "541emt")
        XCTAssertEqual(rows[0].date, date("2026-12-10T13:00:00Z"))
        XCTAssertEqual(rows[0].spoken, "five forty-one E M T")
        XCTAssertEqual(rows[4].spoken, "zero forty-one E M T, the next E M T day")
        XCTAssertEqual(MyDay.dateChange(on: date("2026-12-10T18:00:00Z"), timeZone: chicago), date("2026-12-11T00:00:00Z"))
    }

    func testChicagoInSummerFollowsDaylightSaving() {
        let rows = MyDay.rows(for: DayAnchor.defaults, on: date("2026-07-01T18:00:00Z"), timeZone: chicago)
        XCTAssertEqual(rows[0].clockFace, ".500")  // UTC−5: 07:00 is 12:00 UTC
        XCTAssertEqual(rows[1].clockFace, ".583")
    }

    func testTokyoStartsItsDayOnThePreviousEMTDay() {
        let rows = MyDay.rows(for: DayAnchor.defaults, on: date("2026-12-10T03:00:00Z"), timeZone: tokyo)
        XCTAssertEqual(rows[0].clockFace, ".916")  // 07:00 JST is 22:00 UTC the day before
        XCTAssertEqual(rows.map(\.dayOffset), [-1, 0, 0, 0, 0, 0])
        XCTAssertEqual(rows[0].spoken, "nine sixteen E M T, the previous E M T day")
        XCTAssertEqual(MyDay.dateChange(on: date("2026-12-10T03:00:00Z"), timeZone: tokyo), date("2026-12-10T00:00:00Z"))
    }

    func testLondonInWinterIsTheWorldDay() {
        let rows = MyDay.rows(for: [DayAnchor(id: "noon", title: "Noon", hour: 12)], on: date("2026-12-10T12:00:00Z"), timeZone: london)
        XCTAssertEqual(rows[0].clockFace, ".500")
        XCTAssertEqual(MyDay.dateChange(on: date("2026-12-10T12:00:00Z"), timeZone: london), date("2026-12-10T00:00:00Z"))
    }

    func testBands() {
        let rows = MyDay.rows(for: DayAnchor.defaults, on: date("2026-12-10T18:00:00Z"), timeZone: chicago)
        let awake = MyDay.bands(from: rows[0], to: rows[5])  // 13:00 UTC to 05:00 UTC: wraps past .000
        XCTAssertEqual(awake.count, 2)
        XCTAssertEqual(awake[0].start, 13.0 / 24, accuracy: 1e-9)
        XCTAssertEqual(awake[0].end, 1)
        XCTAssertEqual(awake[1].start, 0)
        XCTAssertEqual(awake[1].end, 5.0 / 24, accuracy: 1e-9)
        let work = MyDay.bands(from: rows[1], to: rows[3])
        XCTAssertEqual(work.count, 1)
        XCTAssertEqual(work[0].start, 0.625, accuracy: 1e-9)
        XCTAssertEqual(MyDay.bands(from: rows[5], to: rows[0]), [])
    }

    func testAddingRemovingAndRenamingAnchors() {
        var anchors = DayAnchor.defaults
        anchors = DayAnchor.adding(to: anchors)
        anchors = DayAnchor.adding(to: anchors, title: "  School run \n", hour: 8, minute: 15)
        XCTAssertEqual(anchors.count, 8)
        XCTAssertEqual(anchors.suffix(2).map(\.id), ["custom-1", "custom-2"])
        XCTAssertEqual(anchors.suffix(2).map(\.title), ["New time", "School run"])
        XCTAssertEqual(anchors[7].minuteOfDay, 495)
        // Removing one and adding again never reuses a live id.
        anchors = DayAnchor.removing(id: "custom-1", from: anchors)
        anchors = DayAnchor.adding(to: anchors)
        XCTAssertEqual(Set(anchors.map(\.id)).count, anchors.count)
        XCTAssertEqual(anchors.last?.id, "custom-1")
        anchors = DayAnchor.updating(id: "custom-2", in: anchors, title: String(repeating: "x", count: 99), minuteOfDay: 5000)
        let changed = anchors.first { $0.id == "custom-2" }!
        XCTAssertEqual(changed.title.count, DayAnchor.maximumTitleLength)
        XCTAssertEqual(changed.minuteOfDay, 1439)
        XCTAssertEqual(DayAnchor.updating(id: "nobody", in: anchors, title: "x"), anchors)
        XCTAssertEqual(DayAnchor.removing(id: "nobody", from: anchors), anchors)
        // The list is capped.
        for _ in 0..<20 { anchors = DayAnchor.adding(to: anchors) }
        XCTAssertEqual(anchors.count, DayAnchor.maximumCount)
        XCTAssertEqual(DayAnchor.decode(DayAnchor.encode(anchors)), anchors)
        // Everything can be removed; the screens then show no rows and no band.
        XCTAssertEqual(MyDay.rows(for: [], on: date("2026-12-10T18:00:00Z"), timeZone: chicago), [])
        XCTAssertEqual(MyDay.span(of: []), [])
    }

    func testSpanIgnoresListOrder() {
        let rows = MyDay.rows(for: DayAnchor.defaults, on: date("2026-12-10T18:00:00Z"), timeZone: chicago)
        let expected = MyDay.bands(from: rows[0], to: rows[5])
        XCTAssertEqual(MyDay.span(of: rows), expected)
        XCTAssertEqual(MyDay.span(of: rows.reversed()), expected)
        XCTAssertEqual(MyDay.span(of: [rows[3], rows[5], rows[0], rows[2]]), expected)
        XCTAssertEqual(MyDay.span(of: [rows[0]]), [])
    }

    func testAnchorsSurviveStorage() {
        let json = DayAnchor.encode(DayAnchor.defaults)
        XCTAssertEqual(DayAnchor.decode(json), DayAnchor.defaults)
        XCTAssertNil(DayAnchor.decode("not json"))
        XCTAssertEqual(DayAnchor(id: "x", title: "x", hour: 99).minuteOfDay, 1439)
        XCTAssertEqual(DayAnchor.defaults[2].hour, 12)
        XCTAssertEqual(DayAnchor.defaults[2].minute, 30)
        XCTAssertEqual(MyDay.dateChangeSentence(localTime: "6:00 PM"), "Where you are, the EMT date changes at 6:00 PM.")
    }

    func testExplainerShowsItsOwnExamplesCorrectly() throws {
        XCTAssertEqual(EMTExplainer.sections.count, 7)
        XCTAssertEqual(Set(EMTExplainer.sections.map(\.id)).count, 7)
        // The examples in the text are real: 1 January 2027 is 2026@368, and .534 is 534emt.
        XCTAssertEqual(UTCCivilTime(try EMTInstant(parsing: "2026@368")).iso8601, "2027-01-01T00:00:00Z")
        XCTAssertEqual(try EMTInstant(parsing: "2026@346.534").timeAlone(), "534emt")
        // "day 346 of 2026 is a Thursday in week 50, the 11th Thursday of Q4"
        let day346 = try EMTInstant(parsing: "2026@346")
        XCTAssertEqual(day346.words(.display), "Thursday · week 50 · Q4")
        XCTAssertEqual(day346.words(.quarter), "the 11th Thursday of Q4 2026")
        XCTAssertTrue(EMTExplainer.sections[3].body.contains("week 50, the 11th Thursday of Q4"))
        for section in EMTExplainer.sections { XCTAssertFalse(section.body.contains("@"), "stamps belong in `example`, shown verbatim") }
    }
}

final class ClockSettingTests: XCTestCase {
    func testBuildsTheDocumentedDateCommand() throws {
        let command = try ClockSetCommand(settingClockTo: try EMTInstant(parsing: "2026@346.534"))
        // 2026@346.534 is 2026-12-10T12:48:57.6Z; `date` takes whole seconds as mmddHHMMccyy.ss
        XCTAssertEqual(command.executable, "/bin/date")
        XCTAssertEqual(command.arguments, ["-u", "121012482026.57"])
        XCTAssertEqual(command.shellCommand, "/bin/date -u 121012482026.57")
        XCTAssertEqual(command.sudoCommand, "sudo /bin/date -u 121012482026.57")
        XCTAssertEqual(command.appleScript, "do shell script \"/bin/date -u 121012482026.57\" with administrator privileges")
        XCTAssertEqual(command.instant.stamp(precision: 9), "2026@346.533993055")
        XCTAssertEqual(UTCCivilTime(command.instant).iso8601, "2026-12-10T12:48:57Z")
    }

    func testArgumentsCanNeverCarryShellSyntax() throws {
        for stamp in ["1970@003", "2026@368.99999", "9999@300.999999999", "2000@000.000000001", "2038@018.134"] {
            let command = try ClockSetCommand(settingClockTo: try EMTInstant(parsing: stamp))
            XCTAssertEqual(command.arguments.count, 2)
            XCTAssertNotNil(command.arguments[1].range(of: #"^[0-9]{12}\.[0-9]{2}$"#, options: .regularExpression), stamp)
        }
    }

    func testRefusesYearsDateCannotExpress() throws {
        XCTAssertThrowsError(try ClockSetCommand(settingClockTo: try EMTInstant(parsing: "1969@200"))) {
            XCTAssertEqual($0 as? ClockSetCommand.Failure, .unsupportedYear(gregorianYear: 1969))
        }
        XCTAssertThrowsError(try ClockSetCommand(settingClockTo: try EMTInstant(parsing: "10000@100")))
        XCTAssertFalse(ClockSetCommand.explanation.isEmpty)
    }

    #if os(macOS) || os(Linux)
    func testDryRunAndInvocation() throws {
        let command = try ClockSetCommand(settingClockTo: try EMTInstant(parsing: "2026@346.534"))
        XCTAssertEqual(
            ClockSetRunner.dryRun(command, elevation: .none),
            "would run `/bin/date -u 121012482026.57` to set the system clock to 2026@346.53399 (2026-12-10T12:48:57Z)")
        XCTAssertTrue(ClockSetRunner.dryRun(command, elevation: .administratorPrompt).contains("administrator password"))
        let elevated = ClockSetRunner.invocation(for: command, elevation: .administratorPrompt)
        XCTAssertEqual(elevated.executable, "/usr/bin/osascript")
        XCTAssertEqual(elevated.arguments, ["-e", command.appleScript])
    }

    func testOutcomeClassification() {
        XCTAssertTrue(ClockSetRunner.Outcome(exitCode: 0, output: "").succeeded)
        XCTAssertTrue(ClockSetRunner.Outcome(exitCode: 1, output: "date: cannot set date: Operation not permitted").permissionDenied)
        XCTAssertTrue(ClockSetRunner.Outcome(exitCode: 1, output: "execution error: User canceled. (-128)").cancelled)
        XCTAssertFalse(ClockSetRunner.Outcome(exitCode: 0, output: "not permitted").permissionDenied)
    }

    /// The one real execution: as an unprivileged user, without elevation, the operating
    /// system must refuse — and the clock must not move. Never run with privileges: the test
    /// skips itself if it finds it has any.
    func testWithoutPrivilegesTheSystemRefusesAndTheClockDoesNotMove() throws {
        try XCTSkipIf(geteuid() == 0, "running as root: refusing to go anywhere near the system clock")
        // An instant an hour in the past, so that success would be unmistakable.
        let before = Date()
        let target = try EMTInstant(before).adding(.millidays(-42))
        let outcome = try ClockSetRunner.run(try ClockSetCommand(settingClockTo: target), elevation: .none)
        XCTAssertFalse(outcome.succeeded, outcome.output)
        XCTAssertTrue(outcome.permissionDenied, outcome.output)
        XCTAssertFalse(outcome.cancelled)
        XCTAssertLessThan(abs(Date().timeIntervalSince(before)), 60, "the clock moved")
        print("EMT-NOTE unprivileged clock set was refused: \(outcome.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }
    #endif
}

/// The repository root: the first directory above this file holding `vectors/vectors.json`.
let repositoryRoot: URL = {
    var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    for _ in 0..<10 {
        if FileManager.default.fileExists(atPath: dir.appendingPathComponent("vectors/vectors.json").path) { return dir }
        dir.deleteLastPathComponent()
    }
    fatalError("vectors/vectors.json not found above \(#filePath)")
}()
