// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import EarthMetricTime
import SwiftUI

/// "My day in EMT": the fixed points of your own day, placed on the one world clock.
/// Change a time and its reading follows; everything is computed for today, so it tracks
/// daylight saving on its own.
struct MyDayScreen: View {
    @AppStorage(MyDaySettings.key) private var anchorsJSON = ""

    private var anchors: [DayAnchor] { MyDaySettings.anchors(from: anchorsJSON) }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                content(now: context.date)
            }
            .navigationTitle("My Day")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button("Reset") { anchorsJSON = "" }
                }
            }
        }
    }

    private func content(now: Date) -> some View {
        let rows = MyDay.rows(for: anchors, on: now, timeZone: .current)
        let bands = rows.count >= 2 ? MyDay.bands(from: rows[0], to: rows[rows.count - 1]) : []
        let change = MyDay.dateChange(on: now, timeZone: .current)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    DayLine(fraction: EMTReading(EMTInstant(now)).dayFractionForDrawing, bands: bands)
                    Text(verbatim: MyDay.dateChangeSentence(localTime: change?.formatted(date: .omitted, time: .shortened)))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.vertical, 4)
            }
            Section {
                ForEach(rows) { row in
                    MyDayRowView(row: row, time: binding(for: row.anchor, on: now))
                }
            } footer: {
                Text(verbatim: "The thin line under the day line is the stretch from your first time to your last.")
            }
        }
    }

    /// A `Date` binding for the time picker of one anchor: only its hour and minute matter.
    private func binding(for anchor: DayAnchor, on day: Date) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding(
            get: {
                calendar.date(bySettingHour: anchor.hour, minute: anchor.minute, second: 0, of: day) ?? day
            },
            set: { newValue in
                let parts = calendar.dateComponents([.hour, .minute], from: newValue)
                var updated = anchors
                guard let index = updated.firstIndex(where: { $0.id == anchor.id }) else { return }
                updated[index].minuteOfDay = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                anchorsJSON = DayAnchor.encode(updated)
            })
    }
}

struct MyDayRowView: View {
    let row: MyDay.Row
    @Binding var time: Date

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.anchor.title)
                    .foregroundStyle(Theme.primary)
                if row.dayOffset != 0 {
                    Text(verbatim: (row.dayOffset > 0 ? "next EMT day, " : "previous EMT day, ") + row.dateStamp)
                        .font(.caption)
                        .foregroundStyle(Theme.secondary)
                }
            }
            Spacer()
            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                .labelsHidden()
            Text(verbatim: row.clockFace)
                .font(Theme.stamp(.title3))
                .foregroundStyle(Theme.primary)
                .frame(minWidth: 64, alignment: .trailing)
                .accessibilityLabel(Text(verbatim: row.spoken))
        }
    }
}
