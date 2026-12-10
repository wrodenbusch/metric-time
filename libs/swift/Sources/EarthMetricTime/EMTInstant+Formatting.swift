// SPDX-License-Identifier: MIT OR Apache-2.0
// Written forms (SPEC §3). Fractions are TRUNCATED, never rounded: a reading names the
// interval that contains the instant. The decimal marker is a full stop and the digits are
// ASCII in every locale, so none of this consults `Locale`.

extension EMTInstant {
    static func formatWeekYear(_ weekYear: Int64) -> String {
        (weekYear < 0 ? "-" : "") + Wide.padded(weekYear.magnitude, width: 4)
    }

    private func stampBody(separator: String, precision: Int) -> String {
        precondition((0...EMT.maxFractionDigits).contains(precision), "0…18 fraction digits")
        let wy = weekYear64
        let day = unixDay - EMT.yearStart(wy)
        var s = EMTInstant.formatWeekYear(wy) + separator + Wide.padded(UInt64(day), width: 3)
        if precision > 0 { s += "." + Wide.fractionDigits(nanosecondOfDay, precision) }
        return s
    }

    /// The canonical stamp, `2026@346.53412`. Precision 0 gives the date alone, `2026@346`.
    /// - Precondition: `0 ≤ precision ≤ 18`.
    public func stamp(precision: Int = 5) -> String {
        stampBody(separator: "@", precision: precision)
    }

    /// The date alone, `2026@346`.
    public var dateStamp: String { stamp(precision: 0) }

    /// `2026emt346.53412` — the only fallback where `@` is not allowed (container tags,
    /// DNS labels, …).
    public func restrictedStamp(precision: Int = 5) -> String {
        stampBody(separator: "emt", precision: precision)
    }

    /// `2026%40346.53412` — for use inside a URL path or query. Never place a stamp directly
    /// after `//` in a URL: `http://2026@046.534/` is user 2026 at IP 38.0.2.22.
    public func urlStamp(precision: Int = 5) -> String {
        stampBody(separator: "%40", precision: precision)
    }

    /// `@346.534` — **display only** (the year is implied). Never stored, exchanged or parsed.
    public func shortStamp(precision: Int = 3) -> String {
        precondition((0...EMT.maxFractionDigits).contains(precision), "0…18 fraction digits")
        var s = "@" + Wide.padded(UInt64(day), width: 3)
        if precision > 0 { s += "." + Wide.fractionDigits(nanosecondOfDay, precision) }
        return s
    }

    /// The time alone, `534emt` or `534.12emt`: millidays, then decimals of a milliday.
    /// - Precondition: `3 ≤ precision ≤ 18` (a time alone has at least three digits).
    public func timeAlone(precision: Int = 3) -> String {
        EMTInstant.timeAlone(nanosecondOfDay: nanosecondOfDay, precision: precision)
    }

    /// The time alone for a nanosecond of the day.
    public static func timeAlone(nanosecondOfDay: Int64, precision: Int = 3) -> String {
        precondition((3...EMT.maxFractionDigits).contains(precision), "a time alone has 3…18 digits")
        precondition(nanosecondOfDay >= 0 && nanosecondOfDay < EMT.nanosecondsPerDay, "time of day out of range")
        let digits = Wide.fractionDigits(nanosecondOfDay, precision)
        let cut = digits.index(digits.startIndex, offsetBy: 3)
        return String(digits[..<cut]) + (precision > 3 ? "." + String(digits[cut...]) : "") + "emt"
    }

    /// The clock face, `.534` — **displays only**; never stored or exchanged.
    /// - Precondition: `1 ≤ precision ≤ 18`.
    public func clockFace(precision: Int = 3) -> String {
        precondition((1...EMT.maxFractionDigits).contains(precision), "a clock face has 1…18 digits")
        return "." + Wide.fractionDigits(nanosecondOfDay, precision)
    }

    /// The day count, `mjd61384.53412`: the true Modified Julian Date, a signed real number
    /// truncated toward minus infinity (`mjd-0.750` is 06:00 on 1858-11-16).
    public func mjdStamp(precision: Int = 5) -> String {
        precondition((0...EMT.maxFractionDigits).contains(precision), "0…18 fraction digits")
        // value = mjdDay + f / 10^p, with 0 ≤ f < 10^p the truncated fraction of the day
        let scale = Wide.pow10[precision]
        let f = precision == 0
            ? 0 : Wide.mulDiv(UInt64(nanosecondOfDay), scale, UInt64(EMT.nanosecondsPerDay)).quotient
        let mjd = mjdDay
        var whole: UInt64
        var fraction: UInt64
        if mjd >= 0 {
            (whole, fraction) = (UInt64(mjd), f)
        } else if f == 0 {
            (whole, fraction) = (mjd.magnitude, 0)
        } else {
            (whole, fraction) = (mjd.magnitude - 1, scale - f)
        }
        return "mjd" + (mjd < 0 ? "-" : "") + String(whole)
            + (precision > 0 ? "." + Wide.padded(fraction, width: precision) : "")
    }
}
