// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import EarthMetricTime
import SwiftUI
import WidgetKit

/// Earth Metric Time for Apple Watch: the clock, and "my day" on a second page.
/// The complications and the Smart Stack widget are in the EMTWatchWidgets extension.
@main
struct EMTWatchApp: App {
    var body: some Scene {
        WindowGroup {
            WatchRootView()
        }
    }
}

struct WatchRootView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// The page shown first: the clock, or `-startPage 1` on the launch arguments (used to
    /// screenshot the second page in CI).
    @State private var page = UserDefaults.standard.integer(forKey: "startPage")

    var body: some View {
        TabView(selection: $page) {
            WatchClockView().tag(0)
            WatchMyDayView().tag(1)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

/// The face. `TimelineView` keeps it current on wrist raise and in Always On, where the
/// schedule's low-frequency mode still ticks once a milliday.
struct WatchClockView: View {
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        TimelineView(EMTTickSchedule(fractionDigits: 3)) { context in
            let reading = EMTReading(EMTInstant(context.date), fractionDigits: 3)
            VStack(alignment: .leading, spacing: 6) {
                ReadingText(digits: reading.digits, size: 58)
                DayLine(fraction: reading.dayFractionForDrawing, showsPoint: !isLuminanceReduced)
                StampText(stamp: reading.stamp, spoken: nil, style: .footnote)
                    .foregroundStyle(Theme.primary)
                Text(verbatim: reading.shortCalendarLine)
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .opacity(isLuminanceReduced ? 0.8 : 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: reading.spokenFace))
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("emt.face")  // read by the UI tests
        }
    }
}

/// The default anchors of a day, read-only on the watch.
struct WatchMyDayView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            List(MyDay.rows(for: DayAnchor.defaults, on: context.date, timeZone: .current)) { row in
                HStack {
                    VStack(alignment: .leading) {
                        Text(verbatim: row.anchor.title)
                            .font(.footnote)
                        Text(row.date, format: .dateTime.hour().minute())
                            .font(.caption2)
                            .foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Text(verbatim: row.clockFace)
                        .font(Theme.stamp(.body))
                        .accessibilityLabel(Text(verbatim: row.spoken))
                }
            }
        }
    }
}
