// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
//
// Xcode previews. Everything here is inside #Preview macros, which could not be checked
// without Xcode: if this file will not compile, delete it — nothing else refers to it.
//
// Each preview plays a short timeline that walks down the ladder: three digits, two, one,
// the date alone, expired — so every state a widget can be in is visible in the canvas.
import EMTKit
import EarthMetricTime
import SwiftUI
import WidgetKit

/// One entry from each rung of the standard plan, starting at 2026@346.534.
private enum Ladder {
    static let plan = EMTWidgetTimelinePlanner.standard.plan(
        now: (try? EMTInstant(parsing: "2026@346.53412")) ?? .unixEpoch)

    static func rung(_ digits: Int) -> EMTWidgetEntry {
        let entry = plan.entries.first { $0.reading.fractionDigits == digits && !$0.isExpired } ?? plan.entries[0]
        return EMTWidgetEntry(entry)
    }

    static let expired = EMTWidgetEntry(plan.entries[plan.entries.count - 1])
}

#if os(watchOS)
#Preview("Circular", as: .accessoryCircular) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Corner", as: .accessoryCorner) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Rectangular / Smart Stack", as: .accessoryRectangular) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Inline", as: .accessoryInline) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}
#else
#Preview("Small", as: .systemSmall) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Medium", as: .systemMedium) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Small, calm", as: .systemSmall) {
    EMTCalmWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}
#endif

#if os(iOS)
#Preview("Lock Screen circular", as: .accessoryCircular) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Lock Screen rectangular", as: .accessoryRectangular) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}

#Preview("Lock Screen inline", as: .accessoryInline) {
    EMTClockWidget()
} timeline: {
    Ladder.rung(3)
    Ladder.rung(2)
    Ladder.rung(1)
    Ladder.rung(0)
    Ladder.expired
}
#endif
