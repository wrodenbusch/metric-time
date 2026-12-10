// Batch driver for libs/swift (EarthMetricTime + EMTKit for the spoken form) -- see PROTOCOL.md.
//
// Instants go through EMTInstant(unixNanosecondsString:) / unixNanosecondsString, the library's
// widest entry point. The library documents some argument ranges as preconditions (a trap, not
// a thrown error): precision 0...18 for instant forms (3...18 time, 1...18 clock), and 0...18 /
// 0...15 / 0...12 for durations in d / md / ud. A request outside 0...18 is answered ERR (the
// library rejects it); md precision 16-18 and ud precision 13-18 are answered UNSUPPORTED (the
// library cannot write those forms at all).
//
// native: EMTInstant -> Foundation Date via date() (documented: rounds to the NEAREST Date, which
// is a binary double) -> EMTInstant(exactly:) (documented: floors the double exactly to the
// nanosecond) -> stamp(precision: 18). A Date has no fixed resolution, so the harness's
// --native RES:MIN:MAX model does not apply; check_swift_native.py models the double exactly.
import EarthMetricTime
import EMTKit
import Foundation
#if canImport(Glibc)
import Glibc
#endif

let viaString = getenv("EMT_SWIFT_DURATION_VIA_STRING") != nil

func answer(_ a: [String]) -> String {
    func instant(_ s: String) -> EMTInstant? { try? EMTInstant(unixNanosecondsString: s) }
    switch (a[0], a.count) {
    case ("format", 4):
        guard let p = Int(a[2]) else { return "ERR" }
        guard let t = instant(a[3]) else { return "ERR" }
        if a[1] == "date" { return t.dateStamp }
        guard (0...18).contains(p) else { return "ERR" }
        switch a[1] {
        case "stamp": return t.stamp(precision: p)
        case "restricted": return t.restrictedStamp(precision: p)
        case "url": return t.urlStamp(precision: p)
        case "short": return t.shortStamp(precision: p)
        case "time": return p < 3 ? "ERR" : t.timeAlone(precision: p)
        case "clock": return p < 1 ? "ERR" : t.clockFace(precision: p)
        case "mjd": return t.mjdStamp(precision: p)
        default: return "ERR"
        }
    case ("parse", 2):
        return (try? EMTInstant(parsing: a[1]))?.unixNanosecondsString ?? "ERR"
    case ("parseurl", 2):
        return (try? EMTInstant(parsingURLForm: a[1]))?.unixNanosecondsString ?? "ERR"
    case ("time", 2):
        return (try? EMTInstant.nanosecondOfDay(parsingTimeAlone: a[1])).map { String($0) } ?? "ERR"
    case ("fields", 2):
        guard let t = instant(a[1]) else { return "ERR" }
        let f = [String(t.weekYear), String(t.day), String(t.nanosecondOfDay), String(t.weekday),
                 String(t.week), String(t.quarter), t.isLeapWeek ? "1" : "0", t.isLongYear ? "1" : "0",
                 String(t.mjdDay)]
        return f.joined(separator: " ")
    case ("duration", 4):
        guard let unit = EMTDuration.Unit(symbol: a[1]), let p = Int(a[2]) else { return "ERR" }
        guard let d = try? EMTDuration(nanosecondsString: a[3]) else { return "ERR" }
        guard (0...18).contains(p) else { return "ERR" }
        guard p <= unit.maxPrecision else { return "UNSUPPORTED" }
        return d.formatted(unit, precision: p)
    case ("parseduration", 2):
        guard let d = try? EMTDuration(parsing: a[1]) else { return "ERR" }
        // Diagnostic switch: the decimal-string accessor instead of the Int64? one.
        if viaString { return Int64(d.nanosecondsString).map { String($0) } ?? "ERR" }
        guard let ns = d.nanoseconds else { return "ERR" }
        return String(ns)
    case ("spoken", 2):
        // EMTKit speaks a time of day; the request's millidays are given as that time.
        guard let md = Int64(a[1]) else { return "ERR" }
        let (ns, overflow) = md.multipliedReportingOverflow(by: EMT.nanosecondsPerMilliday)
        if overflow { return "UNSUPPORTED" }
        let s = EMTSpoken.time(nanosecondOfDay: ns, fractionDigits: 3)
        return s.isEmpty ? "ERR" : s
    case ("plusyears", 4):
        guard let t = instant(a[1]) else { return "ERR" }
        guard let n = Int(a[2]) else { return "UNSUPPORTED" }
        let mode: EMT.YearOverflow
        switch a[3] {
        case "clamp": mode = .clamp
        case "error": mode = .reject
        default: return "ERR"
        }
        return (try? t.adding(weekYears: n, overflow: mode))?.unixNanosecondsString ?? "ERR"
    case ("yearinfo", 2):
        guard let y = Int(a[1]) else { return "UNSUPPORTED" }
        guard let start = try? EMT.startUnixDay(ofWeekYear: y), let len = try? EMT.length(ofWeekYear: y) else {
            return "ERR"
        }
        return "\(start) \(len)"
    case ("fromfields", 4):
        guard let y = Int(a[1]), let d = Int(a[2]), let ns = Int64(a[3]) else { return "UNSUPPORTED" }
        return (try? EMTInstant(weekYear: y, day: d, nanosecondOfDay: ns))?.unixNanosecondsString ?? "ERR"
    case ("native", 2):
        guard let t = instant(a[1]) else { return "ERR" }
        guard let back = EMTInstant(exactly: t.date()) else { return "ERR" }
        return back.stamp(precision: 18)
    default:
        return "ERR"
    }
}

var out = ""
out.reserveCapacity(1 << 20)
while let line = readLine(strippingNewline: true) {
    let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
    out += answer(fields)
    out += "\n"
    if out.utf8.count > 1 << 20 {
        print(out, terminator: "")
        out = ""
    }
}
print(out, terminator: "")
