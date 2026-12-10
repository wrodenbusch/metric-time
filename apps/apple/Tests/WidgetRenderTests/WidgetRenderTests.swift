import EMTKit
import EarthMetricTime
import SwiftUI
import XCTest

/// Draws the widget views with `ImageRenderer`, outside WidgetKit, at the iPhone's widget
/// sizes, and writes PNGs to `EMT_SHOT_DIR`. This shows the layout, the type and the colours
/// of every rung of the ladder; it does not show what WidgetKit adds or changes (the
/// container margins and background, vibrant Lock Screen rendering, the system-animated day
/// line). Hosted in the iPhone app so that the asset catalog's colours resolve.
@MainActor
final class WidgetRenderTests: XCTestCase {
    private let plan = EMTWidgetTimelinePlanner.standard.plan(now: Date())

    private func entry(digits: Int) -> EMTWidgetEntry {
        EMTWidgetEntry(plan.entries.first { $0.reading.fractionDigits == digits && !$0.isExpired } ?? plan.entries[0])
    }

    private var expired: EMTWidgetEntry { EMTWidgetEntry(plan.entries[plan.entries.count - 1]) }

    private func render<V: View>(_ view: V, width: CGFloat, height: CGFloat, name: String,
                                 scheme: ColorScheme, backdrop: Color, corner: CGFloat) throws {
        let framed = view
            .frame(width: width, height: height)
            .background(backdrop, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
            .padding(12)
            .background(scheme == .dark ? Color.black : Color(white: 0.85))
            .environment(\.colorScheme, scheme)
        let renderer = ImageRenderer(content: framed)
        renderer.scale = 3
        let png = try XCTUnwrap(renderer.uiImage?.pngData(), "\(name) rendered")
        XCTAssertGreaterThan(png.count, 1000)
        add(XCTAttachment(data: png, uniformTypeIdentifier: "public.png"))
        if let dir = ProcessInfo.processInfo.environment["EMT_SHOT_DIR"], !dir.isEmpty {
            try png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("widget-\(name).png"))
        }
        print("EMT-WIDGET rendered \(name)")
    }

    func testHomeScreenWidgets() throws {
        for scheme in [ColorScheme.light, .dark] {
            let tag = scheme == .dark ? "dark" : "light"
            try render(SmallWidget(entry: entry(digits: 3)).padding(16), width: 170, height: 170,
                       name: "small-\(tag)", scheme: scheme, backdrop: Theme.background, corner: 22)
            try render(MediumWidget(entry: entry(digits: 3)).padding(16), width: 364, height: 170,
                       name: "medium-\(tag)", scheme: scheme, backdrop: Theme.background, corner: 22)
        }
    }

    /// Every state the small widget can be left in if the system stops reloading it.
    func testSmallWidgetLadder() throws {
        let rungs: [(String, EMTWidgetEntry)] = [
            ("2-digits", entry(digits: 2)), ("1-digit", entry(digits: 1)),
            ("date-only", entry(digits: 0)), ("expired", expired),
        ]
        for (name, e) in rungs {
            try render(SmallWidget(entry: e).padding(16), width: 170, height: 170,
                       name: "small-\(name)", scheme: .light, backdrop: Theme.background, corner: 22)
        }
    }

    /// Lock Screen sizes, in full colour on a dark backdrop (the real Lock Screen renders
    /// these in vibrant mode, which only the system does).
    func testLockScreenWidgets() throws {
        let e = entry(digits: 3)
        let backdrop = Color(red: 0.15, green: 0.2, blue: 0.3)
        try render(CircularWidget(entry: e), width: 76, height: 76,
                   name: "lock-circular", scheme: .dark, backdrop: backdrop, corner: 38)
        try render(RectangularWidget(entry: e), width: 172, height: 76,
                   name: "lock-rectangular", scheme: .dark, backdrop: backdrop, corner: 8)
        try render(InlineWidget(entry: e), width: 257, height: 26,
                   name: "lock-inline", scheme: .dark, backdrop: backdrop, corner: 4)
    }
}
