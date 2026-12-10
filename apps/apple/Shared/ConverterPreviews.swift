// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
//
// Xcode previews. Everything here is inside #Preview macros, which could not be checked
// without Xcode: if this file will not compile, delete it — nothing else refers to it.
import EMTKit
import EarthMetricTime
import SwiftUI

#Preview("To EMT") {
    ToEMTConverter().padding()
}

#Preview("From EMT") {
    FromEMTConverter().padding()
}

#Preview("Converter row") {
    ConverterRowView(row: EMTConverter.emtRows(for: (try? EMTInstant(parsing: "2026@346.534")) ?? .unixEpoch)[0])
        .padding()
}

#Preview("Explainer") {
    ScrollView { ExplainerView().padding() }
}
