// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI

/// The short explainer. The words live in `EMTExplainer` so every platform says the same.
struct AboutScreen: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                ExplainerView()
                    .padding(20)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("About")
        }
    }
}
