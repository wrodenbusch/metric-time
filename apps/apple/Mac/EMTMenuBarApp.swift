// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import AppKit
import EMTKit
import EarthMetricTime
import SwiftUI

/// Earth Metric Time in the Mac menu bar. The app has no Dock icon and no main window
/// (`LSUIElement` is set in the target's Info.plist): it is the reading in the menu bar,
/// and a panel that opens from it.
@main
struct EMTMenuBarApp: App {
    @StateObject private var clock = MenuClock()

    var body: some Scene {
        MenuBarExtra {
            MenuPanel(clock: clock)
        } label: {
            // The clock face form, ".534": the menu bar is a display.
            Text(verbatim: clock.reading.clockFace ?? clock.reading.dateStamp)
                .monospacedDigit()
                .accessibilityLabel(Text(verbatim: clock.reading.spokenTime))
        }
        .menuBarExtraStyle(.window)
    }
}

/// Publishes the current reading and re-arms a one-shot timer for the next milliday.
///
/// A repeating 86.4 s timer would drift against the boundaries after sleep; instead each
/// tick asks `EMTTickSequence` (tested on Linux) for the next boundary and schedules exactly
/// that. Waking from sleep and any change to the system clock trigger an immediate refresh.
/// The timer and both notifications are delivered on the main run loop, hence `assumeIsolated`.
@MainActor
final class MenuClock: ObservableObject {
    @Published private(set) var reading = EMTReading(EMTInstant.now, fractionDigits: 3)

    /// What happened the last time the user asked to set the clock, in words. Kept here, not
    /// in the panel, because the panel closes when macOS shows its password prompt.
    @Published private(set) var clockSetMessage: String?
    @Published private(set) var isSettingClock = false

    private var timer: Timer?
    private var observers: [NSObjectProtocol] = []
    private var activity: NSObjectProtocol?

    init() {
        // A menu-bar app has no window, so macOS would otherwise let it nap and deliver the
        // milliday timer late, leaving a stale reading on screen.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Keeping the menu bar clock on time")
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(forName: .NSSystemClockDidChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        observers.append(
            NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            })
        refresh()
    }

    func refresh() {
        let now = Date()
        reading = EMTReading(EMTInstant(now), fractionDigits: 3)
        timer?.invalidate()
        let next = Timer(fire: EMTTickSequence.nextTick(after: now), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        next.tolerance = 0.05
        RunLoop.main.add(next, forMode: .common)
        timer = next
    }

    /// Runs the clock-setting command after macOS has asked for an administrator password.
    /// Only ever called from the "Set Clock…" button.
    func setClock(with command: ClockSetCommand) {
        guard !isSettingClock else { return }
        isSettingClock = true
        clockSetMessage = nil
        Task {
            // Blocking (the password prompt can stay open for a long time): off the main actor.
            let outcome = await Task.detached(priority: .userInitiated) {
                try? ClockSetRunner.run(command, elevation: .administratorPrompt)
            }.value
            isSettingClock = false
            if let outcome, outcome.succeeded {
                clockSetMessage = "Done. The clock was set to \(command.instant.stamp(precision: 5))."
            } else if let outcome, outcome.cancelled {
                clockSetMessage = "Cancelled. The clock was not changed."
            } else if let outcome, outcome.permissionDenied {
                clockSetMessage = "macOS refused: this account is not allowed to set the clock. The clock was not changed."
            } else {
                let detail = outcome?.output.trimmingCharacters(in: .whitespacesAndNewlines) ?? "the command could not be started"
                clockSetMessage = "The clock was not changed. macOS said: \(detail)"
            }
            refresh()
        }
    }
}
