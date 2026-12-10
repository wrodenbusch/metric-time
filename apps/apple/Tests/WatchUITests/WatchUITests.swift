import EMTKit
import EarthMetricTime
import XCTest

/// Drives the watch app in the simulator: the face against the reading computed here from
/// the same clock, and the second page.
final class WatchUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testFaceMatchesTheClock() {
        let app = XCUIApplication()
        app.launch()
        let face = app.descendants(matching: .any)["emt.face"].firstMatch
        XCTAssertTrue(face.waitForExistence(timeout: 20), "the clock face is on screen")
        let before = Date()
        let label = face.label
        let after = Date()
        let allowed: Set<String> = [
            EMTReading(EMTInstant(before.addingTimeInterval(-0.5))).spokenFace,
            EMTReading(EMTInstant(after.addingTimeInterval(0.5))).spokenFace,
        ]
        XCTAssertTrue(allowed.contains(label), "screen says “\(label)”, the clock says one of \(allowed.sorted())")
        print("EMT-UI watch face: “\(label)” matches the reference")
    }

    func testSecondPageIsMyDay() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["emt.face"].firstMatch.waitForExistence(timeout: 20))
        app.swipeLeft()
        let wake = app.staticTexts["Wake up"]
        XCTAssertTrue(wake.waitForExistence(timeout: 10), "My Day's first row")
        print("EMT-UI watch second page shows My Day")
    }
}
