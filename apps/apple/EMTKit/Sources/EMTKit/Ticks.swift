// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime
import Foundation

/// The moments at which a reading with a given number of fraction digits changes, as `Date`s —
/// what a SwiftUI `TimelineView` schedule or a timer needs in order to redraw exactly when
/// the face changes and not otherwise.
///
/// The sequence starts with `start` itself (so a view draws immediately) and continues with
/// every later boundary: for three digits, one date every 86.4 s. Each date is rounded *up*
/// to the next representable `Date`, so a view drawn at that date already shows the new
/// digits. The sequence is unbounded; take a prefix.
public struct EMTTickSequence: Sequence, Sendable {
    public let start: Date
    public let fractionDigits: Int

    public init(from start: Date, fractionDigits: Int = 3) {
        self.start = start
        self.fractionDigits = Swift.min(Swift.max(fractionDigits, 0), EMT.maxFractionDigits)
    }

    public func makeIterator() -> Iterator {
        Iterator(cursor: EMTInstant(start), fractionDigits: fractionDigits, pendingStart: start)
    }

    public struct Iterator: IteratorProtocol, Sendable {
        var cursor: EMTInstant
        let fractionDigits: Int
        var pendingStart: Date?

        public mutating func next() -> Date? {
            if let first = pendingStart {
                pendingStart = nil
                return first
            }
            guard let boundary = try? cursor.nextBoundary(fractionDigits: fractionDigits) else { return nil }
            cursor = boundary
            return boundary.date(rounding: .up)
        }
    }

    /// The next date at which the reading changes: the fire date for a one-shot timer.
    public static func nextTick(after date: Date, fractionDigits: Int = 3) -> Date {
        let instant = EMTInstant(date)
        guard let boundary = try? instant.nextBoundary(fractionDigits: fractionDigits) else { return .distantFuture }
        return boundary.date(rounding: .up)
    }
}
