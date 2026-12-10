import EMTKit
import Foundation
import WidgetKit

// In its own file (not EMTWidgets.swift, which holds the extension's @main) so that the
// widget render tests can compile the views without the widget bundle.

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
