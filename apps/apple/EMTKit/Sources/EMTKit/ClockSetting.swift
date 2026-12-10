// SPDX-License-Identifier: MIT OR Apache-2.0
import EarthMetricTime

/// Builds — but never runs — the command that sets a Mac's system clock to an instant.
///
/// The mechanism is the one documented in `man date` on macOS: the superuser may set the
/// clock by passing `date` a new time in the form `[[[mm]dd]HH]MM[[cc]yy][.ss]`; with `-u`
/// the fields are read as UTC. Earth Metric Time is an exact function of UTC, so "set the
/// clock to `2026@346.534`" is "set UTC to the instant that stamp names".
///
/// This type is pure string construction so that it can be tested anywhere. Running the
/// command needs administrator rights, and is the menu-bar app's job (it asks macOS to
/// prompt for an administrator password). Nothing in this package changes any clock.
public struct ClockSetCommand: Sendable, Hashable {
    /// The instant the clock will be set to: the requested instant truncated to the whole
    /// second, which is the finest step `date` accepts.
    public let instant: EMTInstant
    /// `/bin/date`
    public let executable: String
    /// `["-u", "121012492026.30"]`
    public let arguments: [String]

    public enum Failure: Error, Hashable, Sendable {
        /// `date` takes a four-digit Gregorian year; this command is limited to 1970–9999.
        case unsupportedYear(gregorianYear: Int)
    }

    public init(settingClockTo requested: EMTInstant) throws {
        let whole = requested.nanosecondOfDay - requested.nanosecondOfDay % 1_000_000_000
        // Same day, earlier or equal time of day: always a valid instant.
        let instant = (try? EMTInstant(unixDay: requested.unixDay, nanosecondOfDay: whole)) ?? requested
        let civil = UTCCivilTime(instant)
        guard (1970...9999).contains(civil.gregorianYear) else {
            throw Failure.unsupportedYear(gregorianYear: civil.gregorianYear)
        }
        let p = UTCCivilTime.pad
        let argument =
            p(civil.month, 2) + p(civil.dayOfMonth, 2) + p(civil.hour, 2) + p(civil.minute, 2)
            + p(civil.gregorianYear, 4) + "." + p(civil.second, 2)
        self.instant = instant
        executable = "/bin/date"
        arguments = ["-u", argument]
    }

    /// The command as a person would type it: `/bin/date -u 121012492026.30`.
    /// The arguments are digits and one full stop by construction, so no quoting is needed.
    public var shellCommand: String {
        ([executable] + arguments).joined(separator: " ")
    }

    /// The same, with `sudo`, for showing to the user: `sudo /bin/date -u 121012492026.30`.
    public var sudoCommand: String { "sudo " + shellCommand }

    /// AppleScript that runs the command after macOS has asked for an administrator password
    /// (`do shell script … with administrator privileges`).
    public var appleScript: String {
        "do shell script \"\(shellCommand)\" with administrator privileges"
    }

    /// What the app must tell the user before running the command.
    public static let explanation = """
        Setting the clock changes the time for every app on this Mac. It needs an administrator \
        password, which macOS will ask for; this app never sees it. The clock is set to the whole \
        second. If \u{201C}Set time and date automatically\u{201D} is switched on in System Settings, \
        macOS will soon correct the clock back to network time.
        """
}

#if os(macOS) || os(Linux)
import Foundation

/// Runs a `ClockSetCommand`. Blocking: call it off the main thread.
///
/// On a Mac the app uses `.administratorPrompt`, which hands the command to
/// `/usr/bin/osascript` so that macOS itself asks for an administrator password. With
/// `.none` the command is run directly and, for anyone but the superuser, fails with
/// "Operation not permitted" — which is the only path the automated tests exercise.
public enum ClockSetRunner {
    public enum Elevation: Sendable, Hashable {
        /// Run `date` directly as the current user.
        case none
        /// Ask macOS to prompt for an administrator password and run `date` as root.
        case administratorPrompt
    }

    public struct Outcome: Sendable, Hashable {
        public let exitCode: Int32
        /// Standard output and standard error together.
        public let output: String

        public var succeeded: Bool { exitCode == 0 }
        /// The operating system refused: the caller is not allowed to set the clock.
        public var permissionDenied: Bool {
            !succeeded && (output.contains("not permitted") || output.contains("Permission denied"))
        }
        /// The person dismissed the password prompt (AppleScript error −128).
        public var cancelled: Bool {
            !succeeded && (output.contains("-128") || output.contains("User canceled"))
        }
    }

    /// The process that `run` would launch, without launching it.
    public static func invocation(for command: ClockSetCommand, elevation: Elevation) -> (executable: String, arguments: [String]) {
        switch elevation {
        case .none: return (command.executable, command.arguments)
        case .administratorPrompt: return ("/usr/bin/osascript", ["-e", command.appleScript])
        }
    }

    /// A one-line description of what `run` would do, for a dry run.
    public static func dryRun(_ command: ClockSetCommand, elevation: Elevation) -> String {
        let target = "set the system clock to \(command.instant.stamp(precision: 5)) (\(UTCCivilTime(command.instant).iso8601))"
        switch elevation {
        case .none: return "would run `\(command.shellCommand)` to \(target)"
        case .administratorPrompt:
            return "would ask for an administrator password, then run `\(command.shellCommand)` as root to \(target)"
        }
    }

    public static func run(_ command: ClockSetCommand, elevation: Elevation) throws -> Outcome {
        let (executable, arguments) = invocation(for: command, elevation: elevation)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Outcome(exitCode: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
}
#endif
