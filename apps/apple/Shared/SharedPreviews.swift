// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
//
// Xcode previews. Everything here is inside #Preview macros, which could not be checked
// without Xcode: if this file will not compile, delete it — nothing else refers to it.
import EMTKit
import EarthMetricTime
import SwiftUI

private let previewInstant = (try? EMTInstant(parsing: "2026@346.53412")) ?? .unixEpoch

#Preview("Reading, three digits") {
    ReadingText(digits: EMTReading(previewInstant).digits, size: 96)
        .padding()
        .background(Theme.background)
}

#Preview("Reading, five digits") {
    ReadingText(digits: EMTReading(previewInstant, fractionDigits: 5).digits, size: 96)
        .padding()
        .background(Theme.background)
}

#Preview("Day line with a band") {
    DayLine(fraction: 0.534, bands: [MyDay.Band(start: 0.54, end: 1), MyDay.Band(start: 0, end: 0.21)])
        .padding()
        .background(Theme.background)
}

#Preview("Clock face") {
    ClockFace(reading: EMTReading(previewInstant))
        .padding()
        .background(Theme.background)
}

#Preview("Clock face, leap week, dark") {
    ClockFace(reading: EMTReading((try? EMTInstant(parsing: "2026@368.25")) ?? .unixEpoch))
        .padding()
        .background(Theme.background)
        .preferredColorScheme(.dark)
}

#Preview("Stamp and label") {
    VStack(alignment: .leading) {
        CapsLabel(text: "Earth Metric Time")
        StampText(stamp: "2026@346.534", spoken: "2026 at day 346, five thirty-four E M T")
    }
    .padding()
}

#Preview("Local time") {
    LocalTimeRow().padding()
}
