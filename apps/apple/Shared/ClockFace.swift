// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI

/// The reading itself: the point, then the digits. `.534`
///
/// The point is drawn as a disc in the sun colour, sitting on the baseline where a full
/// stop would; it is the mark of the whole design. Digits beyond the third (the "seconds
/// hand" precision) are set smaller and quieter.
struct ReadingText: View {
    let digits: String
    var size: CGFloat
    var pointColor: Color = Theme.sun

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.05) {
            Circle()
                .fill(pointColor)
                .frame(width: size * 0.15, height: size * 0.15)
            Text(verbatim: String(digits.prefix(3)))
                .font(Theme.face(size))
                .foregroundStyle(Theme.primary)
                .contentTransition(.numericText())
            if digits.count > 3 {
                Text(verbatim: String(digits.dropFirst(3)))
                    .font(Theme.face(size * 0.5))
                    .foregroundStyle(Theme.secondary)
                    .contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.3)
        .animation(reduceMotion ? nil : Theme.digitChange, value: digits)
    }
}

/// The day, drawn as a line from `.000` on the left to the next `.000` on the right.
///
/// The elapsed part is in the sun colour; the point rides above the line at the present
/// moment; nine small ticks mark the decidays. `bands` (a person's waking hours, say) are
/// drawn as a thin secondary line beneath. Decorative: the reading carries the information,
/// so the line is hidden from VoiceOver.
struct DayLine: View {
    /// 0 ..< 1. For drawing only.
    var fraction: Double
    var bands: [MyDay.Band] = []
    var showsPoint = true

    private let lineHeight: CGFloat = 4
    private let pointSize: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            let width: CGFloat = geometry.size.width
            let x: CGFloat = width * CGFloat(min(max(fraction, 0), 1))
            ZStack(alignment: .topLeading) {
                // the track and the elapsed part
                Capsule()
                    .fill(Theme.track)
                    .frame(width: width, height: lineHeight)
                    .offset(y: 18)
                Capsule()
                    .fill(Theme.sun)
                    .frame(width: max(x, lineHeight), height: lineHeight)
                    .offset(y: 18)
                // deciday ticks
                ForEach(1..<10, id: \.self) { index in
                    Rectangle()
                        .fill(Theme.tertiary.opacity(0.6))
                        .frame(width: 1, height: 5)
                        .offset(x: width * CGFloat(index) / 10, y: 25)
                }
                // bands
                ForEach(bands, id: \.self) { band in
                    Capsule()
                        .fill(Theme.secondary)
                        .frame(width: max(width * CGFloat(band.end - band.start), 2), height: 2)
                        .offset(x: width * CGFloat(band.start), y: 33)
                }
                if showsPoint {
                    Circle()
                        .fill(Theme.sun)
                        .frame(width: pointSize, height: pointSize)
                        .offset(x: x - pointSize / 2, y: 2)
                }
            }
        }
        .frame(height: 38)
        .accessibilityHidden(true)
    }
}

/// The whole face, as the iPhone app, the watch app and the Mac popover show it:
/// label, reading, day line, stamp, calendar line, the day in words.
struct ClockFace: View {
    let reading: EMTReading
    var size: CGFloat = 96
    var bands: [MyDay.Band] = []
    var showsLabel = true

    var body: some View {
        VStack(alignment: .leading, spacing: size * 0.12) {
            if showsLabel {
                CapsLabel(text: "Earth Metric Time")
            }
            ReadingText(digits: reading.digits, size: size)
            DayLine(fraction: reading.dayFractionForDrawing, bands: bands)
            VStack(alignment: .leading, spacing: 4) {
                StampText(stamp: reading.stamp, style: .title3)
                    .foregroundStyle(Theme.primary)
                Text(verbatim: reading.calendarLine)
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                // The day written out (SPEC §3a): "the 11th Thursday of Q4 2026".
                Text(verbatim: reading.wordsLine)
                    .font(.footnote)
                    .foregroundStyle(Theme.tertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: reading.spokenFace))
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// "Your time": the ordinary local date and time, refreshed on the minute.
struct LocalTimeRow: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 4) {
                CapsLabel(text: "Your time")
                Text(context.date, format: .dateTime.hour().minute())
                    .font(.title2.weight(.regular).monospacedDigit())
                    .foregroundStyle(Theme.primary)
                Text(context.date, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondary)
                Text(verbatim: TimeZone.current.identifier)
                    .font(.footnote)
                    .foregroundStyle(Theme.tertiary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
