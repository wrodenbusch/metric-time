// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import SwiftUI
import WidgetKit

/// Earth Metric Time for iPhone and iPad. No network, no analytics, no accounts: the app
/// reads the device clock and does arithmetic.
@main
struct EMTApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    /// The tab shown first. Normally the clock; `-startTab 2` on the launch arguments (which
    /// `UserDefaults` reads) opens another, so that automated screenshots can reach every screen.
    @State private var tab = UserDefaults.standard.integer(forKey: "startTab")

    var body: some View {
        TabView(selection: $tab) {
            ClockScreen()
                .tabItem { Label("Clock", systemImage: "circle.fill") }
                .tag(0)
            ConverterScreen()
                .tabItem { Label("Convert", systemImage: "arrow.left.arrow.right") }
                .tag(1)
            MyDayScreen()
                .tabItem { Label("My Day", systemImage: "sun.horizon") }
                .tag(2)
            AboutScreen()
                .tabItem { Label("About", systemImage: "info.circle") }
                .tag(3)
        }
        .tint(Theme.sun)
        .onChange(of: scenePhase) { _, phase in
            // Opening the app is the one moment a fresh widget timeline is free: take it.
            if phase == .active {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}
