// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI
import WidgetKit

/// The widget extension, shared by three targets: iPhone/iPad (Home Screen, Lock Screen,
/// StandBy), Mac (desktop and Notification Centre) and Apple Watch (complications and the
/// Smart Stack). Which families each offers is decided in `WidgetFamilies`.
@main
struct EMTWidgetBundle: WidgetBundle {
    var body: some Widget {
        EMTClockWidget()
        EMTCalmWidget()
    }
}

/// The three-digit clock: one timeline entry per milliday (86.4 s).
struct EMTClockWidget: Widget {
    let kind = "com.earthmetrictime.widget.clock"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EMTTimelineProvider(planner: WidgetFamilies.clockPlanner)) { entry in
            EMTWidgetView(entry: entry)
        }
        .configurationDisplayName("Earth Metric Time")
        .description("The time as thousandths of the day, with the day line and the date.")
        .supportedFamilies(WidgetFamilies.supported)
    }
}

/// The two-digit clock: one entry per centiday (14 min 24 s). Calmer to look at, and
/// entirely inside Apple's guidance on how often a widget's content should change.
struct EMTCalmWidget: Widget {
    let kind = "com.earthmetrictime.widget.calm"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: EMTTimelineProvider(planner: .calm)) { entry in
            EMTWidgetView(entry: entry)
        }
        .configurationDisplayName("Earth Metric Time, calm")
        .description("Hundredths of the day: changes about every quarter of an hour.")
        .supportedFamilies(WidgetFamilies.supported)
    }
}

enum WidgetFamilies {
    #if os(watchOS)
    static let supported: [WidgetFamily] = [.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline]
    static let clockPlanner = EMTWidgetTimelinePlanner.watch
    #elseif os(macOS)
    static let supported: [WidgetFamily] = [.systemSmall, .systemMedium]
    static let clockPlanner = EMTWidgetTimelinePlanner.standard
    #else
    static let supported: [WidgetFamily] = [
        .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline,
    ]
    static let clockPlanner = EMTWidgetTimelinePlanner.standard
    #endif
}

/// What WidgetKit shows at one moment: an entry of the plan made by `EMTWidgetTimelinePlanner`.
struct EMTWidgetEntry: TimelineEntry {
    let date: Date
    let planned: EMTTimelineEntry

    init(_ planned: EMTTimelineEntry) {
        self.date = planned.date
        self.planned = planned
    }

    var reading: EMTReading { planned.reading }
}

/// Turns the plan into a WidgetKit timeline. All the decisions — which entries, how precise,
/// when to reload — are made in `EMTWidgetTimelinePlanner` (EMTKit), where they are tested.
struct EMTTimelineProvider: TimelineProvider {
    let planner: EMTWidgetTimelinePlanner

    func placeholder(in context: Context) -> EMTWidgetEntry {
        EMTWidgetEntry(planner.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (EMTWidgetEntry) -> Void) {
        // The gallery shows a fixed, recognisable reading; anywhere else, the present one.
        completion(EMTWidgetEntry(context.isPreview ? planner.sample : planner.snapshot(at: Date())))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<EMTWidgetEntry>) -> Void) {
        let plan = planner.plan(now: Date())
        completion(Timeline(entries: plan.entries.map(EMTWidgetEntry.init), policy: .after(plan.reloadAfter)))
    }
}
