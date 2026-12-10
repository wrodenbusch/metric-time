// SPDX-License-Identifier: MIT OR Apache-2.0
// Adapters to Foundation: `Date`, `FormatStyle` and `ParseableFormatStyle`.
//
// `Date` stores a binary floating-point count of seconds. That is the platform's native
// instant type, so the adapter has to touch a `Double` — but it does so exactly: the
// double is taken apart into its integer significand and exponent and floored to the
// nanosecond with integer arithmetic. No floating-point multiplication or rounding is
// involved, so `EMTInstant(date)` never lands on the wrong side of a boundary.

#if canImport(Foundation)
import Foundation

extension EMTInstant {
    /// Seconds from the Unix epoch to Foundation's reference date, 2001-01-01T00:00:00Z.
    private static let referenceDateUnixSeconds: Int64 = 978_307_200

    /// The instant a `Date` names, floored to the nanosecond, or nil if the date is not
    /// finite or is outside `EMT.supportedWeekYears`.
    public init?(exactly date: Date) {
        let t = date.timeIntervalSinceReferenceDate
        guard t.isFinite, abs(t) < 1e17 else { return nil }  // 1e17 s is about 3 billion years
        // |t| = whole seconds + fraction, both exact in binary floating point.
        let magnitude = abs(t)
        let whole = magnitude.rounded(.towardZero)
        let fraction = magnitude - whole  // exact: 0 ≤ fraction < 1
        // fraction = significand · 2^exponent with an integer significand; floor(fraction · 1e9) exactly.
        var nanos: UInt64 = 0
        var inexact = false
        if fraction > 0 {
            let significand = UInt64(fraction.significandBitPattern) | (fraction.isNormal ? 1 << 52 : 0)
            // value = significand · 2^(exponent − 52); for subnormals the exponent is fixed at −1022
            let shift = 52 - (fraction.isNormal ? Int(fraction.exponent) : -1022)  // ≥ 53 because fraction < 1
            let product = significand.multipliedFullWidth(by: 1_000_000_000)  // < 2^83
            if shift >= 128 {
                inexact = true
            } else if shift >= 64 {
                nanos = product.high >> UInt64(shift - 64)
                inexact = product.low != 0 || (product.high & ((1 << UInt64(shift - 64)) - 1)) != 0
            } else {
                nanos = (product.high << UInt64(64 - shift)) | (product.low >> UInt64(shift))
                inexact = (product.low & ((1 << UInt64(shift)) - 1)) != 0
            }
        }
        // Signed whole seconds and nanoseconds since the reference date, floored.
        var seconds = Int64(whole)
        var nanosecond = Int64(nanos)
        if t < 0 {
            seconds = -seconds
            if nanosecond != 0 || inexact {
                // −(s + n/1e9 + ε) floors to −s − 1 second + (1e9 − n − [ε > 0]) nanoseconds
                seconds -= 1
                nanosecond = 1_000_000_000 - nanosecond - (inexact ? 1 : 0)
            }
        }
        let unixSeconds = seconds + EMTInstant.referenceDateUnixSeconds
        let day = EMT.floorDiv(unixSeconds, 86_400)
        let secondOfDay = EMT.floorMod(unixSeconds, 86_400)
        guard day >= EMT.minUnixDay && day <= EMT.maxUnixDay else { return nil }
        self.init(uncheckedUnixDay: day, nanosecondOfDay: secondOfDay * 1_000_000_000 + nanosecond)
    }

    /// The instant a `Date` names, floored to the nanosecond.
    ///
    /// Dates outside the supported range (about a billion years either side of now) clamp to
    /// `distantPast` / `distantFuture`; a NaN date becomes `distantPast`. Use
    /// `init(exactly:)` to detect those cases.
    public init(_ date: Date) {
        if let exact = EMTInstant(exactly: date) {
            self = exact
        } else {
            self = date.timeIntervalSinceReferenceDate > 0 ? .distantFuture : .distantPast
        }
    }

    /// The current instant, from the system clock.
    public static var now: EMTInstant { EMTInstant(Date()) }

    /// How to pick a `Date` when the instant falls between two representable dates.
    public enum DateRounding: Sendable, Hashable {
        /// The closest `Date`. It may be a fraction of a microsecond *before* the instant.
        case nearest
        /// The first `Date` that is not before the instant, so that
        /// `EMTInstant(date) >= instant`. Use this to schedule something "at" a boundary:
        /// a view refreshed at such a date is guaranteed to show the new reading.
        case up
    }

    /// The `Date` for this instant. A `Date` near the present resolves about 0.1–0.2 µs, so
    /// nanoseconds do not survive the round trip.
    public func date(rounding: DateRounding = .nearest) -> Date {
        let secondOfDay = nanosecondOfDay / 1_000_000_000
        let nanosecond = nanosecondOfDay % 1_000_000_000
        let seconds = unixDay * 86_400 + secondOfDay - EMTInstant.referenceDateUnixSeconds
        var t = Double(seconds) + Double(nanosecond) / 1e9
        if rounding == .up {
            // Step to the next representable value until the date is no longer before the instant.
            var guardCount = 0
            while let back = EMTInstant(exactly: Date(timeIntervalSinceReferenceDate: t)), back < self, guardCount < 4 {
                t = t.nextUp
                guardCount += 1
            }
        }
        return Date(timeIntervalSinceReferenceDate: t)
    }
}

extension Date {
    /// The `Date` closest to an Earth Metric Time instant.
    ///
    /// A `Date` near the present resolves about 0.2 µs, so the nearest one may be slightly
    /// *before* the instant, and `EMTInstant(Date(t))` may then read one reading earlier than
    /// `t` (for example `.000` instead of `.001` at a milliday boundary). To get a `Date`
    /// that reads the same as the instant, use `instant.date(rounding: .up)`.
    public init(_ instant: EMTInstant) {
        self = instant.date()
    }

    /// This date as an Earth Metric Time instant, floored to the nanosecond.
    public var emtInstant: EMTInstant { EMTInstant(self) }
}

// MARK: - FormatStyle

/// A Foundation format style for Earth Metric Time, so that `date.formatted(.emt)` works.
///
///     Date.now.formatted(.emt)                          // "2026@346.53412"
///     Date.now.formatted(.emt.precision(3))             // "2026@346.534"
///     Date.now.formatted(.emt.form(.clockFace))         // ".534"
///     try Date("2026@346.534", strategy: .emt)          // the start of that milliday
///
/// The output never depends on the locale, calendar or time zone: Earth Metric Time is the
/// same string everywhere.
public struct EMTFormatStyle: Codable, Hashable, Sendable {
    /// The written forms of SPEC §3.
    public enum Form: String, Codable, Hashable, Sendable, CaseIterable {
        /// `2026@346.53412` — the canonical date and time.
        case stamp
        /// `2026@346` — a whole day.
        case date
        /// `2026emt346.53412` — where `@` is not allowed.
        case restricted
        /// `2026%40346.53412` — inside a URL path or query.
        case url
        /// `mjd61384.53412` — the Modified Julian Date.
        case dayCount
        /// `534emt` — the time alone. Display and prose; it carries no date.
        case timeAlone
        /// `.534` — clock faces only.
        case clockFace
        /// `@346.534` — display only, year implied.
        case shortStamp
    }

    public var form: Form
    /// Fraction digits; nil means the form's default (5 for stamps and day counts, 3 for
    /// the time alone, the clock face and the short stamp).
    public var precision: Int?

    public init(form: Form = .stamp, precision: Int? = nil) {
        self.form = form
        self.precision = precision
    }

    /// The same style in another written form.
    public func form(_ form: Form) -> EMTFormatStyle {
        var copy = self
        copy.form = form
        return copy
    }

    /// The same style with a number of fraction digits. Out-of-range values are clamped to
    /// what the form allows (for example at least 3 for a time alone).
    public func precision(_ digits: Int) -> EMTFormatStyle {
        var copy = self
        copy.precision = digits
        return copy
    }

    /// Formats an instant exactly (no trip through `Date`).
    public func format(_ instant: EMTInstant) -> String {
        func clamped(_ fallback: Int, _ minimum: Int) -> Int {
            min(max(precision ?? fallback, minimum), EMT.maxFractionDigits)
        }
        switch form {
        case .stamp: return instant.stamp(precision: clamped(5, 0))
        case .date: return instant.dateStamp
        case .restricted: return instant.restrictedStamp(precision: clamped(5, 0))
        case .url: return instant.urlStamp(precision: clamped(5, 0))
        case .dayCount: return instant.mjdStamp(precision: clamped(5, 0))
        case .timeAlone: return instant.timeAlone(precision: clamped(3, 3))
        case .clockFace: return instant.clockFace(precision: clamped(3, 1))
        case .shortStamp: return instant.shortStamp(precision: clamped(3, 0))
        }
    }
}

extension EMTInstant {
    /// Formats the instant with a style: `instant.formatted(.emt.precision(3))`.
    public func formatted(_ style: EMTFormatStyle = EMTFormatStyle()) -> String {
        style.format(self)
    }
}

extension EMTFormatStyle: FormatStyle {
    public typealias FormatInput = Date
    public typealias FormatOutput = String

    public func format(_ value: Date) -> String {
        format(EMTInstant(value))
    }
}

/// Parses the storable forms — stamp, restricted, URL and day count — into a `Date`.
/// Strict, as SPEC §3 requires; the display-only forms are rejected.
public struct EMTParseStrategy: ParseStrategy, Codable, Hashable, Sendable {
    public init() {}

    /// The first `Date` at or after the start of the interval the text names (rounding up),
    /// so that formatting the result at the same precision gives back the same text. The
    /// nearest `Date` is often a fraction of a microsecond *before* the boundary, which
    /// would read as the previous milliday.
    public func parse(_ value: String) throws -> Date {
        try EMTInstant(parsingURLForm: value).date(rounding: .up)
    }
}

extension EMTFormatStyle: ParseableFormatStyle {
    public var parseStrategy: EMTParseStrategy { EMTParseStrategy() }
}

extension FormatStyle where Self == EMTFormatStyle {
    /// Earth Metric Time: `date.formatted(.emt)` is `2026@346.53412`.
    public static var emt: EMTFormatStyle { EMTFormatStyle() }
}

extension ParseStrategy where Self == EMTParseStrategy {
    /// Earth Metric Time: `try Date("2026@346.534", strategy: .emt)`.
    public static var emt: EMTParseStrategy { EMTParseStrategy() }
}
#endif
