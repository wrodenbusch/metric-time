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

    static let url: URL = {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }  // file, target, Tests, swift, libs
        return url.appendingPathComponent("vectors").appendingPathComponent("vectors.json")
    }()

    static let shared: Vectors = {
        do {
            return try JSONDecoder().decode(Vectors.self, from: Data(contentsOf: url))
        } catch {
            fatalError("cannot load \(url.path): \(error)")
        }
    }()
}
