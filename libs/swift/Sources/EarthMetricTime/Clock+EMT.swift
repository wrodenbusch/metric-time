// SPDX-License-Identifier: MIT OR Apache-2.0
// Adapters to the standard library's `Duration` and `Clock` (and so to `ContinuousClock`,
// which does the actual sleeping).

#if canImport(_Concurrency)
extension EMTDuration {
    /// A Swift `Duration`, **truncated toward zero** to the nanosecond (the same direction
    /// written durations truncate), or nil if it exceeds `EMTDuration.dayLimit`.
    public init?(exactly duration: Duration) {
        let (seconds, attoseconds) = duration.components  // same sign
        let days = seconds / 86_400  // toward zero; the remainder keeps the sign
        guard days.magnitude <= UInt64(EMTDuration.dayLimit) else { return nil }
        let nanoseconds = (seconds % 86_400) * 1_000_000_000 + attoseconds / 1_000_000_000
        // Same boundary as parsing: at most dayLimit days either way, checked before combining.
        let rest = EMTDuration(nanoseconds: nanoseconds)  // |rest| < 1 day
        let wholeDays = days + rest.wholeDays  // rest.wholeDays is 0 or -1
        guard EMTDuration.inRange(wholeDays: wholeDays, nanos: rest.nanos) else { return nil }
        self.init(uncheckedWholeDays: wholeDays, nanos: rest.nanos)
    }

    /// A Swift `Duration`, truncated toward zero to the nanosecond.
    /// Traps beyond `EMTDuration.dayLimit`, as integer overflow does.
    public init(_ duration: Duration) {
        guard let value = EMTDuration(exactly: duration) else {
            preconditionFailure("Duration exceeds EMTDuration.dayLimit")
        }
        self = value
    }
}

extension Duration {
    /// The Swift `Duration` equal to an Earth Metric Time duration. Exact.
    public init(_ duration: EMTDuration) {
        // wholeDays is a floor and nanos is non-negative, so this sums correctly for negatives.
        self = .seconds(duration.wholeDays * 86_400) + .nanoseconds(duration.nanos)
    }
}

/// `EMTInstant` works with the standard `Clock` machinery, measured in Swift `Duration`s.
/// A `Duration` finer than a nanosecond is truncated toward zero.
extension EMTInstant: InstantProtocol {
    public func advanced(by duration: Duration) -> EMTInstant {
        self + EMTDuration(duration)
    }

    public func duration(to other: EMTInstant) -> Duration {
        Duration(distance(to: other))
    }
}
#endif

#if canImport(_Concurrency) && canImport(Foundation)
import Foundation

/// The wall clock, read in Earth Metric Time.
///
///     let clock = EMTClock()
///     try await clock.sleep(until: clock.now.nextBoundary(fractionDigits: 3))   // the next milliday
///
/// Sleeping is delegated to `ContinuousClock`, which measures elapsed time. If someone
/// changes the system clock during the sleep, the wake-up will not coincide with the
/// deadline; code that must be exact re-reads `now` after waking.
public struct EMTClock: Clock, Sendable {
    public typealias Instant = EMTInstant

    public init() {}

    public var now: EMTInstant { EMTInstant(Date()) }

    public var minimumResolution: Duration { .nanoseconds(1) }

    public func sleep(until deadline: EMTInstant, tolerance: Duration? = nil) async throws {
        let remaining = now.duration(to: deadline)
        if remaining > .zero {
            try await ContinuousClock().sleep(for: remaining, tolerance: tolerance)
        } else {
            try Task.checkCancellation()
        }
    }
}

extension Clock where Self == EMTClock {
    /// The wall clock in Earth Metric Time: `try await Task.sleep(until: deadline, clock: .emt)`.
    public static var emt: EMTClock { EMTClock() }
}
#endif
