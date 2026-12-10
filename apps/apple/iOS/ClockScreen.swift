// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import EarthMetricTime
import SwiftUI

/// The clock: the reading large, the day line, the full stamp, the calendar line, and the
/// ordinary local time beside it for comparison. Tap the reading for two more digits.
struct ClockScreen: View {
    @AppStorage("clock.fine") private var fine = false
    @AppStorage(MyDaySettings.key) private var anchorsJSON = ""
    @ScaledMetric(relativeTo: .largeTitle) private var faceSize: CGFloat = 104

    private var digits: Int { fine ? 5 : 3 }

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Spacer(minLength: 0)
                    TimelineView(EMTTickSchedule(fractionDigits: digits)) { context in
                        face(at: context.date)
                    }
                    .id(digits)  // a new schedule when the precision changes
                    Divider()
                    LocalTimeRow()
                    Spacer(minLength: 0)
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity, minHeight: geometry.size.height)
            }
        }
        .background(Theme.background.ignoresSafeArea())
    }

    private func face(at date: Date) -> some View {
        let reading = EMTReading(EMTInstant(date), fractionDigits: digits)
        return Button {
            fine.toggle()
        } label: {
            ClockFace(reading: reading, size: min(faceSize, 150), bands: awakeBands(on: date))
        }
        .buttonStyle(.plain)
        .accessibilityHint(fine ? "Shows three digits" : "Shows five digits")
    }

    /// The stretch of today between the first and last "my day" anchors, on the day line.
    private func awakeBands(on date: Date) -> [MyDay.Band] {
        let rows = MyDay.rows(for: MyDaySettings.anchors(from: anchorsJSON), on: date, timeZone: .current)
        guard let first = rows.first, let last = rows.last else { return [] }
        return MyDay.bands(from: first, to: last)
    }
}

/// Where the "my day" anchors are kept (plain `UserDefaults`, on the device only).
enum MyDaySettings {
    static let key = "myday.anchors"

    static func anchors(from json: String) -> [DayAnchor] {
        DayAnchor.decode(json) ?? DayAnchor.defaults
    }
}
