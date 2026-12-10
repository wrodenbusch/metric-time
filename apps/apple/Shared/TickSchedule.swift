// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI

/// A `TimelineView` schedule that fires exactly when the reading changes: every 86.4 s for
/// three digits, every 0.864 s for five. The dates come from `EMTTickSequence`, which is
/// tested on Linux; each is rounded up so the view drawn at that date shows the new digits.
struct EMTTickSchedule: TimelineSchedule {
    var fractionDigits: Int = 3

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> EMTTickSequence {
        // When the system asks for fewer updates (Always On, Low Power), never tick faster
        // than once a milliday.
        let digits = mode == .lowFrequency ? min(fractionDigits, 3) : fractionDigits
        return EMTTickSequence(from: startDate, fractionDigits: digits)
    }
}
