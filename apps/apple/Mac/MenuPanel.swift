// UNTESTED: written on Linux without an Apple SDK. See STATUS.md and BUILD-ON-MAC.md.
import AppKit
import EMTKit
import EarthMetricTime
import SwiftUI

/// The panel under the menu-bar reading: the face, the converter, and the app's few actions.
struct MenuPanel: View {
    @ObservedObject var clock: MenuClock
    @State private var showsFromEMT = false
    @State private var showsSetClock = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ClockFace(reading: clock.reading, size: 64)
            LocalTimeRow()
            Divider()
            // The panel cannot scroll, so the converter gives way while the clock-setting
            // section is open.
            if !showsSetClock {
                Picker("Direction", selection: $showsFromEMT) {
                    Text(verbatim: "To EMT").tag(false)
                    Text(verbatim: "From EMT").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                if showsFromEMT {
                    FromEMTConverter()
                } else {
                    ToEMTConverter()
                }
                Divider()
            }
            if showsSetClock {
                SetClockSection(clock: clock, isShown: $showsSetClock)
            } else {
                if let message = clock.clockSetMessage {
                    Text(verbatim: message)
                        .font(.footnote)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Button("Set this Mac\u{2019}s clock\u{2026}") { showsSetClock = true }
                    Spacer()
                    Button("Quit") { NSApplication.shared.terminate(nil) }
                }
            }
        }
        .padding(16)
        .frame(width: 360)
        .background(Theme.background)
    }
}

/// "Set this Mac's clock": type an Earth Metric Time stamp, read exactly what will happen,
/// and — only after pressing the button and giving macOS an administrator password — have
/// the system clock set to it.
///
/// The app itself has no special rights. It builds the documented command
/// (`/bin/date -u mmddHHMMccyy.ss`, see `ClockSetCommand` in EMTKit) and hands it to macOS
/// with `do shell script … with administrator privileges`, so the password prompt is the
/// system's own and the app never sees the password. This requires the app not to be
/// sandboxed. Nothing happens until the button is pressed.
///
/// It is drawn inside the panel rather than as a sheet or a window, and the outcome is
/// reported through `MenuClock`, because the panel closes when the password prompt appears.
struct SetClockSection: View {
    @ObservedObject var clock: MenuClock
    @Binding var isShown: Bool
    @State private var text = EMTInstant.now.stamp(precision: 5)

    private var command: ClockSetCommand? {
        guard let parsed = try? EMTConverter.parse(text, now: EMTInstant.now) else { return nil }
        return try? ClockSetCommand(settingClockTo: parsed.instant)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "Set this Mac\u{2019}s clock")
                .font(.headline)
            Text(verbatim: ClockSetCommand.explanation)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            TextField("New time", text: $text, prompt: Text(verbatim: "2026@346.534"))
                .font(Theme.stamp(.body))
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
            preview
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { isShown = false }
                Button("Set Clock\u{2026}") {
                    if let command {
                        clock.setClock(with: command)
                        isShown = false
                    }
                }
                .disabled(command == nil || clock.isSettingClock)
            }
        }
    }

    @ViewBuilder private var preview: some View {
        if let command {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: "The clock will be set to \(command.instant.stamp(precision: 5)), which is \(UTCCivilTime(command.instant).iso8601). macOS will ask for an administrator password and then run:")
                    .font(.footnote)
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: command.shellCommand)
                    .font(Theme.stamp(.footnote))
                    .textSelection(.enabled)
            }
        } else {
            Text(verbatim: "Type a stamp such as 2026@346.534. Years 1970 to 9999 only.")
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
        }
    }
}
