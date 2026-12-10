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

    var body: some View {
        TabView {
            ClockScreen()
                .tabItem { Label("Clock", systemImage: "circle.fill") }
            ConverterScreen()
                .tabItem { Label("Convert", systemImage: "arrow.left.arrow.right") }
            MyDayScreen()
                .tabItem { Label("My Day", systemImage: "sun.horizon") }
            AboutScreen()
                .tabItem { Label("About", systemImage: "info.circle") }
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
