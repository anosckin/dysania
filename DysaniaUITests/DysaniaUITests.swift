import XCTest

final class DysaniaUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testLaunchShowsEmptyList() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["No Alarms Yet"].waitForExistence(timeout: 10))
    }
}
