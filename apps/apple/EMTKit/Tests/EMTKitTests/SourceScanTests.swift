import Foundation
import XCTest

/// SPEC §4.4–4.5 for EMTKit too: nothing public is called plain `year`, and no public
/// declaration hands out a floating-point value — except the two day fractions that exist
/// for drawing only (they are positions on a line, never shown, stored or compared).
final class SourceScanTests: XCTestCase {
    static let drawingOnly: [(file: String, contains: String)] = [
        ("Reading.swift", "public var dayFractionForDrawing: Double"),
        ("MyDay.swift", "public let start: Double"),
        ("MyDay.swift", "public let end: Double"),
        ("MyDay.swift", "public init(start: Double, end: Double)"),
    ]

    func testNoBareYearAndNoFloatOutsideTheDrawingAllowList() throws {
        let sources = repositoryRoot.appendingPathComponent("apps/apple/EMTKit/Sources/EMTKit")
        let files = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
        XCTAssertGreaterThanOrEqual(files.count, 10)
        var allowedSeen = 0
        for file in files where file.pathExtension == "swift" {
            let text = try String(contentsOf: file, encoding: .utf8)
            for (number, line) in text.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                let code = line.split(separator: "//", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
                guard code.contains("public ") else { continue }
                let where_ = "\(file.lastPathComponent):\(number + 1): \(line)"
                XCTAssertNil(code.range(of: #"\b(var|let|func|case)\s+year\b"#, options: .regularExpression), where_)
                XCTAssertNil(code.range(of: #"\byear\s*:"#, options: .regularExpression), where_)
                let isFloat =
                    code.range(of: #"(->|:)\s*(Double|Float|CGFloat|TimeInterval)\b"#, options: .regularExpression) != nil
                guard isFloat else { continue }
                if Self.drawingOnly.contains(where: { file.lastPathComponent == $0.file && code.contains($0.contains) }) {
                    allowedSeen += 1
                } else {
                    XCTFail("public floating-point value outside the drawing allow-list: \(where_)")
                }
            }
        }
        XCTAssertEqual(allowedSeen, Self.drawingOnly.count, "the allow-list is stale")
    }
}
