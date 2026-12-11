// SPDX-License-Identifier: MIT OR Apache-2.0
/// The short explainer shown in the apps. Kept here so every platform says the same thing.
///
/// Stamps inside this text must be shown verbatim (in SwiftUI, `Text(verbatim:)`) and in a
/// monospaced face: a stamp has the shape of an e-mail address and must never be auto-linked.
public enum EMTExplainer {
    public struct Section: Sendable, Hashable, Identifiable {
        public let id: String
        public let title: String
        public let body: String
        /// An example to set apart in monospaced type, if any.
        public let example: String?
        /// How to say the example aloud.
        public let spokenExample: String?
    }

    public static let sections: [Section] = [
        Section(
            id: "one", title: "One clock for the whole Earth",
            body: "Earth Metric Time is the same number everywhere. It has no time zones and no daylight saving, so nobody has to ask \u{201C}your time or mine?\u{201D}",
            example: nil, spokenExample: nil),
        Section(
            id: "time", title: "The time is a fraction of the day",
            body: "The clock shows how much of the day has gone by, in thousandths. At .534 the day is 53.4% over. The day begins at .000, which is midnight UTC. One thousandth of a day, a milliday, lasts 86.4 seconds.",
            example: ".534", spokenExample: "point five three four"),
        Section(
            id: "say", title: "Saying and writing it",
            body: "On its own, a time is written with the suffix emt and said \u{201C}five thirty-four E M T\u{201D}. A hundred millidays is a deciday (2 hours 24 minutes); ten is a centiday (about a quarter of an hour). Read the clock digit by digit: .534 is 5 deci, 3 centi, 4 milli, and \u{201C}back in two centi\u{201D} means about half an hour.",
            example: "534emt", spokenExample: "five thirty-four E M T"),
        Section(
            id: "date", title: "The date is a year and a day number",
            body: "Days are counted from 0 through the year, with no Gregorian months. Every year starts on a Monday, so the day number alone tells you the weekday, the week and the quarter. Weeks and quarters are labels and count from 1, like any calendar\u{2019}s: day 346 of 2026 is a Thursday in week 50, the 11th Thursday of Q4.",
            example: "2026@346.534", spokenExample: "2026 at day 346, five thirty-four E M T"),
        Section(
            id: "weekyear", title: "The year number can differ for a few days",
            body: "The year is the ISO week-numbering year: 364 days, or 371 in a year with a leap week. Around New Year it can differ from the ordinary calendar year. 1 January 2027, for example, is day 368 of 2026.",
            example: "2026@368", spokenExample: "2026 at day 368"),
        Section(
            id: "exact", title: "It is ordinary time, written differently",
            body: "Earth Metric Time is an exact conversion of UTC. Nothing drifts and nothing needs to be synchronised separately: if your device\u{2019}s clock is right, this clock is right.",
            example: nil, spokenExample: nil),
        Section(
            id: "privacy", title: "What this app does",
            body: "It reads your device\u{2019}s clock and does arithmetic. It does not use the network, collects nothing, and contains no analytics.",
            example: nil, spokenExample: nil),
    ]
}
