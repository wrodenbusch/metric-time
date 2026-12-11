// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import EMTKit
import SwiftUI

/// The explainer sections, one under another. Examples are shown verbatim in monospaced
/// type and never auto-linked (a stamp looks like an e-mail address).
struct ExplainerView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(EMTExplainer.sections) { section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: section.title)
                        .font(.headline)
                        .foregroundStyle(Theme.primary)
                    Text(verbatim: section.body)
                        .font(.body)
                        .foregroundStyle(Theme.secondary)
                    if let example = section.example {
                        StampText(stamp: example, spoken: section.spokenExample, style: .title3)
                            .foregroundStyle(Theme.primary)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 8))
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text(verbatim: "earthmetrictime.org")
                .font(.footnote)
                .foregroundStyle(Theme.tertiary)
        }
    }
}
