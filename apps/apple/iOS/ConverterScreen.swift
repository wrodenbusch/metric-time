// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import SwiftUI

/// The converter, both ways.
struct ConverterScreen: View {
    private enum Direction: String, CaseIterable, Identifiable {
        case toEMT = "To EMT"
        case fromEMT = "From EMT"
        var id: String { rawValue }
    }

    @State private var direction = Direction.toEMT

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Picker("Direction", selection: $direction) {
                        ForEach(Direction.allCases) { direction in
                            Text(verbatim: direction.rawValue).tag(direction)
                        }
                    }
                    .pickerStyle(.segmented)
                    switch direction {
                    case .toEMT: ToEMTConverter()
                    case .fromEMT: FromEMTConverter()
                    }
                }
                .padding(20)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Convert")
        }
    }
}
