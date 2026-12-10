// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import EarthMetricTime
import SwiftUI

/// "My day in EMT": the fixed points of your own day, placed on the one world clock.
/// Change a time and its reading follows; add, rename or remove times as you like.
/// Everything is computed for today, so it tracks daylight saving on its own.
///
/// The list logic (adding with a fresh id, removing, renaming, the cap of twelve) is in
/// `DayAnchor` in EMTKit, where it is tested; this view only draws and forwards.
struct MyDayScreen: View {
    @AppStorage(MyDaySettings.key) private var anchorsJSON = ""

    private var anchors: [DayAnchor] { MyDaySettings.anchors(from: anchorsJSON) }

    private func save(_ updated: [DayAnchor]) {
        anchorsJSON = DayAnchor.encode(updated)
    }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                content(now: context.date)
            }
            .navigationTitle("My Day")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") { anchorsJSON = "" }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    EditButton()
                }
            }
        }
    }

    private func content(now: Date) -> some View {
        let rows = MyDay.rows(for: anchors, on: now, timeZone: .current)
        let change = MyDay.dateChange(on: now, timeZone: .current)
        return List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    DayLine(fraction: EMTReading(EMTInstant(now)).dayFractionForDrawing, bands: MyDay.span(of: rows))
                    Text(verbatim: MyDay.dateChangeSentence(localTime: change?.formatted(date: .omitted, time: .shortened)))
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                }
                .padding(.vertical, 4)
                .listRowBackground(Theme.surface)
            }
            Section {
                ForEach(rows) { row in
                    MyDayRowView(
                        row: row, title: titleBinding(for: row.anchor), time: timeBinding(for: row.anchor, on: now))
                }
                .onDelete { offsets in
                    let ids = offsets.map { rows[$0].anchor.id }
                    save(ids.reduce(anchors) { DayAnchor.removing(id: $1, from: $0) })
                }
                .listRowBackground(Theme.surface)
                if anchors.count < DayAnchor.maximumCount {
                    Button {
                        save(DayAnchor.adding(to: anchors))
                    } label: {
                        Label("Add a time", systemImage: "plus")
                    }
                    .listRowBackground(Theme.surface)
                }
            } footer: {
                Text(verbatim: "The thin line under the day line runs from your earliest time to your latest. Swipe a row to remove it.")
            }
        }
        // Paper, like the other tabs (the first CI screenshot showed the system's grey).
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
    }

    private func titleBinding(for anchor: DayAnchor) -> Binding<String> {
        Binding(
            get: { anchor.title },
            set: { save(DayAnchor.updating(id: anchor.id, in: anchors, title: $0)) })
    }

    /// A `Date` binding for the time picker of one anchor: only its hour and minute matter.
    private func timeBinding(for anchor: DayAnchor, on day: Date) -> Binding<Date> {
        let calendar = Calendar.current
        return Binding(
            get: {
                calendar.date(bySettingHour: anchor.hour, minute: anchor.minute, second: 0, of: day) ?? day
            },
            set: { newValue in
                let parts = calendar.dateComponents([.hour, .minute], from: newValue)
                let minuteOfDay = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
                save(DayAnchor.updating(id: anchor.id, in: anchors, minuteOfDay: minuteOfDay))
            })
    }
}

struct MyDayRowView: View {
    let row: MyDay.Row
    @Binding var title: String
    @Binding var time: Date

    var body: some View {
        // Centred, not baseline-aligned: with `.firstTextBaseline` the first CI screenshot
        // showed the time picker pushed below the name and the separator starting at the
        // reading.
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: $title)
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
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
    }
}
