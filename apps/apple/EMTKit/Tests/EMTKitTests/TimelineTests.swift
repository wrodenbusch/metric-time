import EarthMetricTime
import Foundation
import XCTest

@testable import EMTKit

final class TimelineTests: XCTestCase {
    func now(_ stamp: String) throws -> EMTInstant { try EMTInstant(parsing: stamp) }

    /// The property the whole design rests on: whatever entry the system is showing at any
    /// moment, the digits on screen are the true reading for that moment.
    func assertEveryEntryIsTrueWhileShown(_ plan: EMTTimelinePlan, file: StaticString = #filePath, line: UInt = #line) throws {
        let entries = plan.entries
        for (i, entry) in entries.enumerated() where !entry.isExpired {
            let p = entry.reading.fractionDigits
            let shown = entry.reading.stamp
            // At the moment the system switches to this entry…
            XCTAssertEqual(EMTInstant(entry.date).stamp(precision: p), shown, "entry \(i) at its own date", file: file, line: line)
            // …and at the last representable moment before it switches to the next one.
            let next = entries[i + 1]
            XCTAssertLessThan(entry.date, next.date, "entry \(i) dates must increase", file: file, line: line)
            XCTAssertEqual(EMTInstant(Date(timeIntervalSinceReferenceDate: next.date.timeIntervalSinceReferenceDate.nextDown)).stamp(precision: p), shown, "entry \(i) just before entry \(i + 1)", file: file, line: line)
            XCTAssertEqual((next.reading.instant - EMTDuration(nanoseconds: 1)).stamp(precision: p), shown, file: file, line: line)
            // The next entry does not start later than the reading stops being true.
            XCTAssertNotEqual(next.reading.instant.stamp(precision: p), shown, "entry \(i) outlives its reading", file: file, line: line)
        }
    }

    func testStandardPlan() throws {
        let now = try now("2026@346.53412")
        let plan = EMTWidgetTimelinePlanner.standard.plan(now: now)
        let entries = plan.entries
        XCTAssertEqual(entries.first?.reading.stamp, "2026@346.534")
        XCTAssertLessThanOrEqual(entries[0].date, now.date(rounding: .up))
        XCTAssertEqual(entries.filter(\.isExpired).count, 1)
        XCTAssertTrue(entries.last!.isExpired)
        // The ladder: 240 millidays, then centidays to one day out, decidays to three, days to ten.
        XCTAssertEqual(entries.filter { $0.reading.fractionDigits == 3 }.count, 240)
        XCTAssertEqual(entries[239].reading.stamp, "2026@346.773")
        XCTAssertEqual(entries[240].reading.stamp, "2026@346.77")
        XCTAssertEqual(entries[241].reading.stamp, "2026@346.78")
        XCTAssertEqual(entries.filter { $0.reading.fractionDigits == 2 && !$0.isExpired }.count, 77)
        XCTAssertEqual(entries.filter { $0.reading.fractionDigits == 1 }.count, 21)
        XCTAssertEqual(entries.filter { $0.reading.fractionDigits == 0 && !$0.isExpired }.count, 8)
        XCTAssertEqual(entries.count, 347)
        XCTAssertEqual(entries.map(\.reading.fractionDigits).filter { $0 > 0 }, entries.map(\.reading.fractionDigits).filter { $0 > 0 }.sorted(by: >))
        XCTAssertEqual(entries.last?.reading.stamp, "2026@357")
        // The reload is asked for 160 millidays in, with 80 millidays of precise entries to spare.
        XCTAssertEqual(EMTInstant(plan.reloadAfter).stamp(precision: 3), "2026@346.694")
        try assertEveryEntryIsTrueWhileShown(plan)
    }

    func testWatchPlanIsLighter() throws {
        let plan = EMTWidgetTimelinePlanner.watch.plan(now: try now("2026@346.53412"))
        XCTAssertEqual(plan.entries.filter { $0.reading.fractionDigits == 3 }.count, 120)
        XCTAssertEqual(EMTInstant(plan.reloadAfter).stamp(precision: 3), "2026@346.614")
        XCTAssertLessThan(plan.entries.count, 250)
        try assertEveryEntryIsTrueWhileShown(plan)
    }

    func testPlansAreTrueFromAwkwardStartingPoints() throws {
        let starts = [
            "2026@370.9995",  // the last milliday of a long year: the ladder crosses into 2027
            "2027@363.999999999",  // the last instant of a short year
            "2026@346",  // exactly on a day boundary
            "2026@346.999",
            "2026@346.0995",
            "1970@003",
            "2262@100.5",  // beyond Int64 nanoseconds
            "-0044@100.25",
        ]
        for stamp in starts {
            let plan = EMTWidgetTimelinePlanner.standard.plan(now: try now(stamp))
            try assertEveryEntryIsTrueWhileShown(plan)
            XCTAssertGreaterThan(plan.reloadAfter, plan.entries[0].date, stamp)
            XCTAssertLessThan(plan.reloadAfter, plan.entries[240].date, stamp)
        }
        // A sweep through one day at an awkward stride, planning from a Date as a widget does.
        let base = try now("2026@346").date()
        var checked = 0
        for step in stride(from: 0.0, to: 86_400.0, by: 617.3) {
            let date = base.addingTimeInterval(step)
            let plan = EMTWidgetTimelinePlanner(preciseMillidays: 30, reloadAfterMillidays: 20).plan(now: date)
            XCTAssertLessThanOrEqual(plan.entries[0].date, date)
            XCTAssertGreaterThan(plan.entries[1].date, date)
            XCTAssertEqual(plan.entries[0].reading.stamp, EMTInstant(date).stamp(precision: 3))
            try assertEveryEntryIsTrueWhileShown(plan)
            checked += 1
        }
        XCTAssertEqual(checked, 140)
    }

    /// The calm plan stays inside Apple's stated guidance: entries at least about 5 minutes apart.
    func testCalmPlanKeepsEntriesAtLeastFiveMinutesApart() throws {
        for stamp in ["2026@346.53412", "2026@346.999", "2026@370.9995", "2026@346"] {
            let plan = EMTWidgetTimelinePlanner.calm.plan(now: try now(stamp))
            XCTAssertEqual(plan.entries.filter { $0.reading.fractionDigits == 3 }.count, 0, stamp)
            XCTAssertEqual(plan.entries.filter { $0.reading.fractionDigits == 2 && !$0.isExpired }.count, 100, stamp)
            XCTAssertLessThan(plan.entries.count, 135, stamp)
            for (a, b) in zip(plan.entries, plan.entries.dropFirst()) {
                XCTAssertGreaterThanOrEqual(b.date.timeIntervalSince(a.date), 863.9, stamp)
            }
            XCTAssertEqual(plan.reloadAfter.timeIntervalSince(plan.entries[0].date), 43_200, accuracy: 0.001, stamp)
            try assertEveryEntryIsTrueWhileShown(plan)
        }
        XCTAssertEqual(EMTWidgetTimelinePlanner.calm.plan(now: try now("2026@346.53412")).entries[0].reading.stamp, "2026@346.53")
        // The standard plan, by contrast, is 86.4 s apart on its top rung — stated, not hidden.
        let standard = EMTWidgetTimelinePlanner.standard.plan(now: try now("2026@346.53412"))
        XCTAssertEqual(standard.entries[1].date.timeIntervalSince(standard.entries[0].date), 86.4, accuracy: 0.001)
    }

    func testPlannerClampsSillyParameters() throws {
        let planner = EMTWidgetTimelinePlanner(preciseMillidays: 0, reloadAfterMillidays: 9999, decidayDays: 0, dateOnlyDays: 0)
        XCTAssertEqual(planner.preciseMillidays, 1)
        XCTAssertEqual(planner.reloadAfterMillidays, 1)
        let plan = planner.plan(now: try now("2026@346.534"))
        XCTAssertTrue(plan.entries.last!.isExpired)
        try assertEveryEntryIsTrueWhileShown(plan)
    }

    func testAtTheEndOfTheSupportedRangeThePlanStillEnds() {
        let plan = EMTWidgetTimelinePlanner.standard.plan(now: EMTInstant.distantFuture)
        XCTAssertEqual(plan.entries.count, 2)
        XCTAssertTrue(plan.entries.last!.isExpired)
    }

    func testSnapshotAndSample() throws {
        XCTAssertEqual(EMTWidgetTimelinePlanner.standard.sample.reading.stamp, "2026@346.534")
        XCTAssertEqual(EMTWidgetTimelinePlanner.calm.sample.reading.clockFace, ".53")
        let date = try now("2026@346.5349").date()
        XCTAssertEqual(EMTWidgetTimelinePlanner.calm.snapshot(at: date).reading.clockFace, ".53")
        let snapshot = EMTWidgetTimelinePlanner.standard.snapshot(at: date)
        XCTAssertEqual(snapshot.reading.clockFace, ".534")
        XCTAssertEqual(snapshot.date, date)
        XCTAssertFalse(snapshot.isExpired)
    }

    func testTickSequence() throws {
        let start = try now("2026@346.53412").date()
        let ticks = Array(EMTTickSequence(from: start).prefix(600))
        XCTAssertEqual(ticks[0], start)
        XCTAssertEqual(EMTInstant(ticks[1]).stamp(precision: 5), "2026@346.53500")
        for i in 1..<ticks.count - 1 {
            XCTAssertEqual(ticks[i + 1].timeIntervalSince(ticks[i]), 86.4, accuracy: 1e-5)
            XCTAssertNotEqual(EMTInstant(ticks[i]).clockFace(), EMTInstant(ticks[i].addingTimeInterval(-0.000_001)).clockFace())
        }
        XCTAssertEqual(EMTInstant(ticks[466]).stamp(precision: 3), "2026@347.000")
        XCTAssertEqual(EMTTickSequence.nextTick(after: start), ticks[1])
        XCTAssertEqual(EMTTickSequence.nextTick(after: ticks[1]), ticks[2], "a tick is never its own successor")
        // Five digits: the "seconds hand" precision, one tick per 0.864 s.
        let fine = Array(EMTTickSequence(from: start, fractionDigits: 5).prefix(4))
        XCTAssertEqual(fine[2].timeIntervalSince(fine[1]), 0.864, accuracy: 1e-5)
        // Zero digits: once a day.
        XCTAssertEqual(EMTInstant(EMTTickSequence.nextTick(after: start, fractionDigits: 0)).stamp(precision: 3), "2026@347.000")
    }

    func testReading() throws {
        let reading = EMTReading(try now("2026@346.53412"))
        XCTAssertEqual(reading.digits, "534")
        XCTAssertEqual(reading.clockFace, ".534")
        XCTAssertEqual(reading.stamp, "2026@346.534")
        XCTAssertEqual(reading.dateStamp, "2026@346")
        XCTAssertEqual(reading.shortStamp, "@346.534")
        XCTAssertEqual(reading.dayNumber, "346")
        XCTAssertEqual(reading.calendarLine, "Thursday · week 50 · Q4")
        XCTAssertEqual(reading.shortCalendarLine, "Thu · W50 · Q4")
        XCTAssertEqual(reading.weekLabel, "week 50")
        XCTAssertEqual(reading.quarterLabel, "Q4")
        XCTAssertEqual(reading.wordsLine, "the 11th Thursday of Q4 2026")
        XCTAssertEqual(reading.spokenWords, "the 11th Thursday of the fourth quarter of 2026")
        XCTAssertEqual(reading.dayFractionForDrawing, 0.53412, accuracy: 1e-9)
        XCTAssertEqual(reading.dayInterval.lowerBound, try now("2026@346").date())
        XCTAssertEqual(reading.dayInterval.upperBound.timeIntervalSince(reading.dayInterval.lowerBound), 86_400, accuracy: 1e-6)
        XCTAssertEqual(reading.spokenTime, "five thirty-four E M T")
        XCTAssertEqual(reading.spokenFace, "five thirty-four E M T. Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.")

        let coarse = EMTReading(try now("2026@346.53412"), fractionDigits: 0)
        XCTAssertEqual(coarse.digits, "")
        XCTAssertNil(coarse.clockFace)
        XCTAssertEqual(coarse.stamp, "2026@346")
        XCTAssertEqual(coarse.spokenFace, "Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.")

        let leap = EMTReading(try now("2026@368.25"))
        XCTAssertEqual(leap.calendarLine, "Friday · leap week")
        XCTAssertEqual(leap.shortCalendarLine, "Fri · W53 · LW")
        XCTAssertEqual(leap.quarterLabel, "leap week")
        XCTAssertEqual(leap.wordsLine, "leap Friday 2026")
        XCTAssertEqual(leap.spokenWords, "the Friday of the leap week, 2026")
        XCTAssertEqual(leap.spokenFace, "two fifty E M T. Friday, day 368 of 2026, week 53: the Friday of the leap week.")
        XCTAssertEqual(EMTReading(.unixEpoch, fractionDigits: 99).fractionDigits, 18)
        XCTAssertEqual(EMTReading(.unixEpoch, fractionDigits: -1).fractionDigits, 0)
    }

    func testWidgetText() throws {
        let plan = EMTWidgetTimelinePlanner.standard.plan(now: try now("2026@346.53412"))
        let milli = plan.entries[0]
        XCTAssertEqual(EMTWidgetText.headline(milli), "534")
        XCTAssertTrue(EMTWidgetText.showsPoint(milli))
        XCTAssertEqual(EMTWidgetText.dateLine(milli), "2026@346")
        XCTAssertEqual(EMTWidgetText.stampLine(milli), "2026@346.534")
        XCTAssertEqual(EMTWidgetText.dateAndWeekdayLine(milli), "2026@346 · Thu")
        XCTAssertEqual(EMTWidgetText.inline(milli), ".534 · 2026@346")
        XCTAssertEqual(EMTWidgetText.spoken(milli), "five thirty-four E M T. Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.")
        let centi = plan.entries[240]
        XCTAssertEqual(EMTWidgetText.headline(centi), "77")
        XCTAssertEqual(EMTWidgetText.inline(centi), ".77 · 2026@346")
        XCTAssertEqual(EMTWidgetText.spoken(centi), "point seven seven E M T. Thursday, day 346 of 2026, week 50: the 11th Thursday of the fourth quarter.")
        let deci = plan.entries.first { $0.reading.fractionDigits == 1 }!
        XCTAssertEqual(EMTWidgetText.headline(deci), "5")
        XCTAssertEqual(EMTWidgetText.stampLine(deci), "2026@347.5")
        let dateOnly = plan.entries.first { $0.reading.fractionDigits == 0 && !$0.isExpired }!
        XCTAssertEqual(EMTWidgetText.headline(dateOnly), "@349")
        XCTAssertFalse(EMTWidgetText.showsPoint(dateOnly))
        XCTAssertEqual(EMTWidgetText.inline(dateOnly), "2026@349")
        XCTAssertEqual(EMTWidgetText.spoken(dateOnly), "Sunday, day 349 of 2026, week 50: the 11th Sunday of the fourth quarter.")
        let expired = plan.entries.last!
        XCTAssertEqual(EMTWidgetText.headline(expired), "EMT")
        XCTAssertFalse(EMTWidgetText.showsPoint(expired))
        // An expired entry shows no digit at all, in any family.
        for text in EMTWidgetText.everything(expired) {
            XCTAssertNil(text.rangeOfCharacter(from: .decimalDigits), text)
        }
        // And no entry shows a fraction digit beyond what it claims.
        for entry in plan.entries where !entry.isExpired {
            let p = entry.reading.fractionDigits
            for text in [EMTWidgetText.stampLine(entry), EMTWidgetText.inline(entry)] {
                let fraction = text.split(separator: " ")[0].split(separator: ".", omittingEmptySubsequences: false).dropFirst().first ?? ""
                XCTAssertEqual(fraction.count, p, text)
            }
            XCTAssertEqual(EMTWidgetText.headline(entry).filter(\.isNumber).count, p == 0 ? 3 : p)
        }
    }
}
