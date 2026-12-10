// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import EarthMetricTime
import SwiftUI

/// One labelled line of converter output. The value is selectable so it can be copied.
struct ConverterRowView: View {
    let row: EMTConverter.Row

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: row.label)
                .font(.caption)
                .foregroundStyle(Theme.secondary)
            Text(verbatim: row.value)
                .font(Theme.stamp(.body))
                .foregroundStyle(Theme.primary)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: row.label + ": " + row.spoken))
    }
}

/// Ordinary date and time in, Earth Metric Time out.
struct ToEMTConverter: View {
    @State private var date = Date()
    @State private var fine = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Date and time", selection: $date)
            HStack {
                Toggle("Finer (five digits)", isOn: $fine)
                Button("Now") { date = Date() }
            }
            ForEach(EMTConverter.emtRows(for: EMTInstant(date), precision: fine ? 5 : 3)) { row in
                ConverterRowView(row: row)
            }
        }
        // The Mac panel keeps this view alive between openings: start from the present each time.
        .onAppear { date = Date() }
    }
}

/// Earth Metric Time in, ordinary date and time out.
struct FromEMTConverter: View {
    @State private var text = ""

    private static let examples = ["2026@346.534", "534emt", "mjd61384.534"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field
            HStack {
                ForEach(Self.examples, id: \.self) { example in
                    Button {
                        text = example
                    } label: {
                        Text(verbatim: example).font(Theme.stamp(.caption))
                    }
                    .buttonStyle(.bordered)
                    .accessibilityLabel(Text(verbatim: "Try the example " + example))
                }
            }
            result
        }
    }

    private var field: some View {
        TextField("Earth Metric Time stamp", text: $text, prompt: Text(verbatim: "2026@346.534"))
        .font(Theme.stamp(.title3))
        .textFieldStyle(.roundedBorder)
        .autocorrectionDisabled()
        #if os(iOS)
        .textInputAutocapitalization(.never)
        .keyboardType(.numbersAndPunctuation)
        #endif
    }

    @ViewBuilder private var result: some View {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(verbatim: "Type a stamp, a time such as 534emt (taken as today), or a day count.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        } else if let parsed = try? EMTConverter.parse(text, now: EMTInstant.now) {
            Text(verbatim: "This names \(EMTConverter.describe(span: parsed.span)), starting at:")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
            ForEach(EMTConverter.ordinaryRows(for: parsed.instant, timeZone: .current, locale: .current)) { row in
                ConverterRowView(row: row)
            }
            ConverterRowView(row: EMTConverter.emtRows(for: parsed.instant, precision: 5)[0])
        } else {
            Text(verbatim: "That is not an Earth Metric Time stamp. A stamp looks like the first example above: four-digit year, @, three-digit day, then the fraction of the day.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        }
    }
}
