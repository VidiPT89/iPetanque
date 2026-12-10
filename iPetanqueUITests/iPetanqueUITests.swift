import XCTest

final class iPetanqueUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + extra
        app.launch()
        return app
    }

    /// Starts a quick match and waits until it is the player's turn to throw.
    private func startMatchAndWaitForTurn(_ app: XCUIApplication) {
        let play = app.buttons["play"]
        XCTAssertTrue(play.waitForExistence(timeout: 10))
        play.tap()
        XCTAssertTrue(app.buttons["style.halfLob"].waitForExistence(timeout: 40), "The player never got a turn")
    }

    func testIntroDismissesItself() {
        let app = launch(["-showIntro"])
        let intro = app.descendants(matching: .any)["intro"]
        XCTAssertTrue(intro.waitForExistence(timeout: 5))
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: intro)
        wait(for: [gone], timeout: 8)
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 3))
    }

    func testTapSkipsTheIntro() {
        let app = launch(["-showIntro"])
        let intro = app.descendants(matching: .any)["intro"]
        XCTAssertTrue(intro.waitForExistence(timeout: 5))
        intro.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: intro)
        wait(for: [gone], timeout: 2)
    }

    func testStartPauseAndLeave() {
        let app = launch()
        app.buttons["play"].tap()
        let pause = app.buttons["pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 10))
        pause.tap()
        XCTAssertTrue(app.buttons["resume"].waitForExistence(timeout: 3))
        app.buttons["leave"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["continueMatch"].waitForExistence(timeout: 3), "A match left half-way can be continued")
    }

    func testAbandoningFromThePauseLeavesNothingToContinue() {
        let app = launch()
        app.buttons["play"].tap()
        let pause = app.buttons["pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 10))
        pause.tap()
        app.buttons["abandon"].tap()
        let confirm = app.sheets.buttons["Abandon"].exists ? app.sheets.buttons["Abandon"] : app.buttons.matching(identifier: "Abandon").firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["continueMatch"].exists)
    }

    func testARealPullAndReleaseThrows() {
        let app = launch()
        startMatchAndWaitForTurn(app)
        let surface = app.descendants(matching: .any)["throwSurface"]
        let start = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        let end = start.withOffset(CGVector(dx: 0, dy: 170))
        start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.1)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: app.buttons["style.halfLob"])
        wait(for: [gone], timeout: 4)
    }

    func testLanguageAndAppearanceSwitch() {
        let app = launch()
        app.buttons["settingsGear"].tap()
        let close = app.buttons["closeSettings"]
        XCTAssertTrue(close.waitForExistence(timeout: 3))
        XCTAssertEqual(close.label, "Close")
        app.buttons["language.pt"].tap()
        XCTAssertTrue(app.buttons["Fechar"].waitForExistence(timeout: 2))
        app.buttons["appearance.light"].tap()
        XCTAssertTrue(app.buttons["appearance.light"].isSelected)
        app.buttons["appearance.dark"].tap()
        XCTAssertTrue(app.buttons["appearance.dark"].isSelected)
        app.buttons["language.en"].tap()
        XCTAssertTrue(app.buttons["Close"].waitForExistence(timeout: 2))
        close.tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 3))
    }

    func testCollectionAndRecordsOnAFreshInstall() {
        let app = launch()
        let collection = app.buttons["nav.collection"]
        app.swipeUp()
        XCTAssertTrue(collection.waitForExistence(timeout: 3))
        collection.tap()
        XCTAssertTrue(app.buttons["set.smooth"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["set.algarve"].exists)
        XCTAssertTrue(app.buttons["set.algarve"].label.contains("Locked"))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.swipeUp()
        app.buttons["nav.records"].tap()
        XCTAssertTrue(app.staticTexts["Matches"].waitForExistence(timeout: 3))
    }

    func testTheHomeScreenWorksInLandscapeOnIPad() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { throw XCTSkip("iPad only") }
        let app = launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["play"].isHittable)
        app.buttons["play"].tap()
        XCTAssertTrue(app.buttons["pause"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .portrait
    }
}
