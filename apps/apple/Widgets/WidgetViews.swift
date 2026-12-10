// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI
import WidgetKit

/// Chooses the layout for the family the widget is shown in.
struct EMTWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: EMTWidgetEntry

    var body: some View {
        content
            .containerBackground(for: .widget) { Theme.background }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: spoken))
    }

    private var spoken: String { EMTWidgetText.spoken(entry.planned) }

    #if os(watchOS)
    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryCircular: CircularWidget(entry: entry)
        case .accessoryCorner: CornerWidget(entry: entry)
        case .accessoryInline: InlineWidget(entry: entry)
        default: RectangularWidget(entry: entry)
        }
    }
    #elseif os(macOS)
    @ViewBuilder private var content: some View {
        switch family {
        case .systemMedium: MediumWidget(entry: entry)
        default: SmallWidget(entry: entry)
        }
    }
    #else
    @ViewBuilder private var content: some View {
        switch family {
        case .systemMedium: MediumWidget(entry: entry)
        case .accessoryCircular: CircularWidget(entry: entry)
        case .accessoryRectangular: RectangularWidget(entry: entry)
        case .accessoryInline: InlineWidget(entry: entry)
        default: SmallWidget(entry: entry)
        }
    }
    #endif
}

// MARK: - Pieces

/// The point and the digits.
struct WidgetReading: View {
    let entry: EMTWidgetEntry
    var size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.05) {
            if EMTWidgetText.showsPoint(entry.planned) {
                Circle()
                    .fill(Theme.sun)
                    .frame(width: size * 0.15, height: size * 0.15)
                    .widgetAccentable()
            }
            Text(verbatim: EMTWidgetText.headline(entry.planned))
                .font(Theme.face(size))
                .foregroundStyle(Theme.primary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
    }
}

/// The day line, drawn and animated by the system.
///
/// `ProgressView(timerInterval:)` fills continuously from the first moment of the EMT day
/// to the last without the widget running, without timeline entries and without spending
/// refresh budget — so the line is true even when the digits have had to fall back to a
/// coarser rung. (Date-relative progress views do not accept custom styles, so the line is
/// the system's own bar, tinted; the deciday ticks of the in-app line are left out.)
struct WidgetDayLine: View {
    let entry: EMTWidgetEntry

    var body: some View {
        if entry.planned.isExpired {
            // Nothing time-dependent may be shown: an empty track.
            Capsule().fill(Theme.track).frame(height: 4)
        } else {
            ProgressView(timerInterval: entry.reading.dayInterval, countsDown: false) {
                EmptyView()
            } currentValueLabel: {
                EmptyView()
            }
            .progressViewStyle(.linear)
            .tint(Theme.sun)
            .widgetAccentable()
        }
    }
}

// MARK: - Home Screen, StandBy, Mac

#if !os(watchOS)
struct SmallWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CapsLabel(text: "EMT")
            Spacer(minLength: 0)
            WidgetReading(entry: entry, size: 50)
            WidgetDayLine(entry: entry)
            Spacer(minLength: 0)
            StampText(stamp: EMTWidgetText.dateLine(entry.planned), style: .footnote)
                .foregroundStyle(Theme.primary)
            if !entry.planned.isExpired {
                Text(verbatim: entry.reading.shortCalendarLine)
                    .font(.caption2)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct MediumWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                CapsLabel(text: "Earth Metric Time")
                WidgetReading(entry: entry, size: 58)
                WidgetDayLine(entry: entry)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                StampText(stamp: EMTWidgetText.stampLine(entry.planned), style: .subheadline)
                    .foregroundStyle(Theme.primary)
                if !entry.planned.isExpired {
                    Text(verbatim: entry.reading.weekdayName)
                    Text(verbatim: entry.reading.weekLabel)
                    Text(verbatim: entry.reading.quarterLabel)
                }
            }
            .font(.footnote)
            .foregroundStyle(Theme.secondary)
            .lineLimit(1)
        }
    }
}
#endif

// MARK: - Lock Screen and watch complications

#if !os(macOS)
/// A ring that the system fills through the day, with the digits in the middle.
struct CircularWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            if !entry.planned.isExpired {
                ProgressView(timerInterval: entry.reading.dayInterval, countsDown: false) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .progressViewStyle(.circular)
                .tint(Theme.sun)
                .widgetAccentable()
            }
            Text(verbatim: EMTWidgetText.headline(entry.planned))
                .font(.system(size: 17, weight: .medium, design: .default).monospacedDigit())
                .minimumScaleFactor(0.6)
                .lineLimit(1)
                .padding(.horizontal, 8)
        }
    }
}

/// Three lines: the reading, the date and weekday, the day line. Also the Smart Stack card.
struct RectangularWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: (EMTWidgetText.showsPoint(entry.planned) ? "." : "") + EMTWidgetText.headline(entry.planned))
                    .font(.system(.title3, design: .default).weight(.medium).monospacedDigit())
                    .widgetAccentable()
                if EMTWidgetText.showsPoint(entry.planned) {
                    Text(verbatim: "EMT")
                        .font(.caption2.weight(.semibold))
                }
            }
            Text(verbatim: EMTWidgetText.dateAndWeekdayLine(entry.planned))
                .font(.system(.caption, design: .monospaced))
            WidgetDayLine(entry: entry)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One line of text beside the date on the Lock Screen, or along the top of a watch face.
struct InlineWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        Text(verbatim: EMTWidgetText.inline(entry.planned))
    }
}
#endif

#if os(watchOS)
/// The corner of a watch face: the digits, with the date curved along the bezel.
struct CornerWidget: View {
    let entry: EMTWidgetEntry

    var body: some View {
        Text(verbatim: EMTWidgetText.headline(entry.planned))
            .font(.system(size: 20, weight: .medium, design: .default).monospacedDigit())
            .minimumScaleFactor(0.6)
            .widgetAccentable()
            .widgetLabel {
                Text(verbatim: EMTWidgetText.dateLine(entry.planned))
            }
    }
}
#endif
