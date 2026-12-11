// SPDX-License-Identifier: MIT OR Apache-2.0
import Foundation
import XCTest

/// `vectors/vectors.json`, read from the repository root (never a copied subset).
struct Vectors: Decodable {
    struct InstantRow: Decodable {
        let unix_ns: String
        let week_year: Int
        let day: Int
        let ns_of_day: String
        let weekday: Int
        let week: Int
        let quarter: Int
        let leap_week: Bool
        let long_year: Bool
        let mjd_day: Int64
        let date, stamp3, stamp5, stamp9, restricted3, url3, short3, time3, time5, clock3, clock5, mjd0, mjd3, mjd5: String
    }
    struct ParseRow: Decodable {
        let input: String
        let unix_ns: String
    }
    struct TimeRow: Decodable {
        let input: String
        let ns_of_day: String
    }
    struct YearRow: Decodable {
        let week_year: Int
        let start_unix_day: Int64
        let length: Int
    }
    struct PlusYearsRow: Decodable {
        let week_year: Int
        let day: Int
        let years: Int
        let result_week_year: Int
        let result_day: Int
        let clamped: Bool
    }
    struct DurationRow: Decodable {
        let ns: String
        let d3, d6, md1, md0, ud0: String
    }

    struct RoundtripRow: Decodable {
        let unix_ns: String
        let stamp12, mjd12, parsed12, stamp14, mjd14, parsed14, stamp18, mjd18, parsed18, time18: String
    }
    struct DurationParseRow: Decodable {
        let input: String
        let ns: String
    }

    struct DurationRoundtripRow: Decodable {
        let ns: String
        let d18, parsed_d18, d14, parsed_d14, md15, parsed_md15, ud12, parsed_ud12, d6, parsed_d6: String
    }

    struct WordsRow: Decodable {
        let week_year: Int
        let day: String
        let iso_week: Int
        let iso_weekday: Int
        let quarter_number: Int?
        let week_of_quarter: Int?
        let weekday_name: String
        let leap_week: Bool
        let quarter, season, year, week, display: String
    }
    struct RecurQuarterRow: Decodable {
        let week_year: Int
        let quarter_number: Int
        let n: Int
        let iso_weekday: Int
        let day: Int
    }
    struct RecurYearRow: Decodable {
        let week_year: Int
        let n: Int
        let iso_weekday: Int
        let day: Int
    }
    struct NextQuarterlyRow: Decodable {
        let after_unix_ns: String
        let n: Int
        let iso_weekday: Int
        let next_unix_ns: String
    }

    struct UnitRow: Decodable {
        let name: String
        let symbol: String
        let ns: String
    }
    struct DurationUnitsRow: Decodable {
        let ns: String
        let dd0, parsed_dd0, dd3, parsed_dd3, dd13, parsed_dd13, cd0, parsed_cd0, cd2, parsed_cd2, cd12, parsed_cd12: String
    }
    struct DurationWordsRow: Decodable {
        let ns: String
        let auto_short, auto_formal, short_cd0, formal_cd0, short_cd2, formal_cd2, short_dd1, formal_dd1: String
        let short_d3, formal_d3, short_md0, formal_md0, short_ud0, formal_ud0: String
    }
    struct MoonRow: Decodable {
        let week_year: Int
        let day: Int
        let moon: Int?
        let day_of_moon: Int?
        let words: String
    }

    let spec_version: String
    let instants: [InstantRow]
    let parse_ok: [ParseRow]
    let parse_bad: [String]
    let parse_url_ok: [ParseRow]
    let time_ok: [TimeRow]
    let time_bad: [String]
    let years: [YearRow]
    let plus_years: [PlusYearsRow]
    let durations: [DurationRow]
    let roundtrip: [RoundtripRow]
    let duration_ok: [DurationParseRow]
    let duration_bad: [String]
    let duration_roundtrip: [DurationRoundtripRow]
    let words: [WordsRow]
    let words_bad: [String]
    let recur_quarter: [RecurQuarterRow]
    let recur_year: [RecurYearRow]
    let next_quarterly: [NextQuarterlyRow]
    let units: [UnitRow]
    let duration_units: [DurationUnitsRow]
    let duration_words: [DurationWordsRow]
    let duration_words_ok: [ParseDurationWordsRow]
    let duration_words_bad: [String]
    let moons: [MoonRow]
    let moons_bad: [String]
    typealias ParseDurationWordsRow = DurationParseRow

    /// `$EMT_VECTORS` if set; otherwise the first `vectors/vectors.json` found walking up from
    /// this file (the repository root in the monorepo, or the copy at the root of a split-out
    /// package repository).
    static let url: URL = {
        if let path = ProcessInfo.processInfo.environment["EMT_VECTORS"], !path.isEmpty {
            return URL(fileURLWithPath: path)
        }
        var dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        for _ in 0..<8 {
            let candidate = dir.appendingPathComponent("vectors").appendingPathComponent("vectors.json")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
            dir.deleteLastPathComponent()
        }
        fatalError("vectors/vectors.json not found above \(#filePath); set EMT_VECTORS to its path")
    }()

    static let shared: Vectors = {
        do {
            return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
        } catch {
            fatalError("cannot load \(url.path): \(error)")
        }
    }()
}
