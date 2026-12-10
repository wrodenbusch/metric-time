import EMTKit
import EarthMetricTime
import XCTest

/// Drives the iPhone app in the simulator and checks what it shows against the reading
/// computed here, in the test process, from the same machine's clock.
///
/// The face is one accessibility element (identifier `emt.face`) whose label is the spoken
/// form of the reading on screen, e.g. "four fourteen E M T. Thursday, day 346 of 2026, …",
/// so comparing labels compares the stamp, the weekday, week and quarter at once.
final class PhoneUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(tab: Int) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-startTab", String(tab)]
        app.launch()
        return app
    }

    private func face(_ app: XCUIApplication) -> XCUIElement {
        let face = app.descendants(matching: .any)["emt.face"].firstMatch
        XCTAssertTrue(face.waitForExistence(timeout: 15), "the clock face is on screen")
        return face
    }

    /// The spoken faces the screen may legitimately show between `start` and `end`.
    private func references(from start: Date, to end: Date, digits: Int) -> Set<String> {
        var result = Set<String>()
        var t = start.addingTimeInterval(-0.5)
        while t <= end.addingTimeInterval(0.5) {
            result.insert(EMTReading(EMTInstant(t), fractionDigits: digits).spokenFace)
            t.addTimeInterval(0.05)
        }
        return result
    }

    private func assertFaceMatchesClock(_ face: XCUIElement, digits: Int, _ note: String) {
        let before = Date()
        let label = face.label
        let after = Date()
        let allowed = references(from: before, to: after, digits: digits)
        XCTAssertTrue(allowed.contains(label), "\(note): screen says “\(label)”, the clock says one of \(allowed.sorted())")
        print("EMT-UI \(note): “\(label)” matches the reference")
    }

    func testFaceMatchesTheClockAndAdvancesByItself() throws {
        let app = launch(tab: 0)
        let face = face(app)
        assertFaceMatchesClock(face, digits: 3, "at launch")
        // Wait past the next milliday boundary without touching the app.
        let next = try EMTInstant(Date()).nextBoundary(fractionDigits: 3).date(rounding: .up)
        Thread.sleep(until: next.addingTimeInterval(3))
        assertFaceMatchesClock(face, digits: 3, "after the next milliday")
    }

    func testTappingTheFaceShowsFiveDigitsAndBack() {
        let app = launch(tab: 0)
        let face = face(app)
        face.tap()
        assertFaceMatchesClock(face, digits: 5, "five digits")
        face.tap()
        assertFaceMatchesClock(face, digits: 3, "three digits again")
    }

    /// BUILD-ON-MAC.md item 16: "My Day" redraws once a minute; an open time picker must
    /// survive that.
    func testTimePickerStaysOpenAcrossAMinute() throws {
        let app = launch(tab: 2)
        let picker = app.datePickers.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "a time picker in My Day")
        // Start early in a minute so the boundary falls inside the wait.
        let calendar = Calendar.current
        if calendar.component(.second, from: Date()) > 40 { Thread.sleep(forTimeInterval: 25) }
        picker.tap()
        let wheel = app.pickerWheels.firstMatch
        guard wheel.waitForExistence(timeout: 5) else {
            throw XCTSkip("the compact picker opened no wheels that XCUITest can see; checked by eye only")
        }
        let minute = calendar.component(.minute, from: Date())
        while calendar.component(.minute, from: Date()) == minute { Thread.sleep(forTimeInterval: 1) }
        Thread.sleep(forTimeInterval: 3)
        Shots.save("ios-myday-picker-open")
        XCTAssertTrue(wheel.exists, "the picker is still open after the minute changed")
        print("EMT-UI time picker stayed open across a minute boundary")
    }

    /// BUILD-ON-MAC.md item 19: every keystroke rewrites the stored list; the field must keep
    /// its focus.
    func testTypingANameKeepsFocus() {
        let app = launch(tab: 2)
        app.buttons["Reset"].tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText(" early")  // typeText fails if focus is lost between characters
        XCTAssertEqual(field.value as? String, "Wake up early")
        print("EMT-UI typing a name kept focus: “\(field.value as? String ?? "")”")
        app.buttons["Reset"].tap()
    }
}

/// Screenshots written straight to the host (the simulator shares its file system), to the
/// directory in `EMT_SHOT_DIR` — set by CI through `TEST_RUNNER_EMT_SHOT_DIR`.
enum Shots {
    static func save(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        guard let dir = ProcessInfo.processInfo.environment["EMT_SHOT_DIR"], !dir.isEmpty else { return }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
