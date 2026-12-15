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

    func testALessonLocksTheThrowAndMovesToTheNextAttempt() {
        let app = launch()
        let academy = app.buttons["mode.academy"]
        if !academy.waitForExistence(timeout: 5) || !academy.isHittable { app.swipeUp() }
        academy.tap()
        let lesson = app.buttons["lesson.roll"]
        XCTAssertTrue(lesson.waitForExistence(timeout: 3))
        lesson.tap()
        let start = app.buttons["startLesson"]
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        start.tap()
        let chip = app.descendants(matching: .any)["lessonChip"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["style.halfLob"].exists, "The throw is fixed in a lesson")
        let lens = app.buttons["jackLens"]
        XCTAssertTrue(lens.waitForExistence(timeout: 3), "The lens shows once the jack is down")
        lens.tap()
        XCTAssertTrue(app.buttons["closeTopView"].waitForExistence(timeout: 3))
        app.buttons["closeTopView"].tap()
        let surface = app.descendants(matching: .any)["throwSurface"]
        let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
        from.press(forDuration: 0.15, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: .slow, thenHoldForDuration: 0.1)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: chip)
        wait(for: [gone], timeout: 4)
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "The next attempt never came")
        let board = app.descendants(matching: .any)["scoreboard"]
        XCTAssertTrue(board.label.contains("2 of 5"), board.label)
    }

    /// "Play again" used to keep the finished game on screen, with its result.
    func testPlayingAgainStartsANewGame() {
        let app = launch(["-route", "play.roll"])
        let chip = app.descendants(matching: .any)["lessonChip"]
        let surface = app.descendants(matching: .any)["throwSurface"]
        let again = app.buttons["again"]
        for _ in 0..<5 {
            XCTAssertTrue(chip.waitForExistence(timeout: 20), "The next attempt never came")
            let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55))
            from.press(forDuration: 0.15, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 90)), withVelocity: .slow, thenHoldForDuration: 0.1)
            let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: chip)
            wait(for: [gone], timeout: 4)
        }
        XCTAssertTrue(again.waitForExistence(timeout: 20), "The result never came")
        again.tap()
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "The new game never started")
        XCTAssertFalse(again.exists, "The old result is still on screen")
        let board = app.descendants(matching: .any)["scoreboard"]
        XCTAssertTrue(board.label.contains("1 of 5"), board.label)
    }

    func testPlayingAgainAfterLosingAMatchReachesTheFirstTurn() {
        let app = launch(["-demo", "lost"])
        let again = app.buttons["again"]
        XCTAssertTrue(again.waitForExistence(timeout: 20), "The result never came")
        again.tap()
        XCTAssertTrue(app.buttons["style.halfLob"].waitForExistence(timeout: 40), "The new match never started")
        XCTAssertFalse(again.exists, "The old result is still on screen")
        let board = app.descendants(matching: .any)["scoreboard"]
        XCTAssertTrue(board.label.contains("You, 0, End 1"), board.label)
        app.buttons["pause"].tap()
        app.buttons["leave"].tap()
        XCTAssertTrue(app.buttons["play"].waitForExistence(timeout: 5))
    }

    func testACarreauIsReplayedAndTheMatchGoesOn() {
        let app = launch(["-demo", "carreau"])
        let skip = app.buttons["skipReplay"]
        XCTAssertTrue(skip.waitForExistence(timeout: 20), "The replay never came")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: skip)
        wait(for: [gone], timeout: 12)
        XCTAssertTrue(app.buttons["style.halfLob"].waitForExistence(timeout: 40), "The match never went on")
    }

    func testThePlayOfTheDayCanBeShared() {
        let app = launch(["-route", "daily"])
        let start = app.buttons["startDaily"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.tap()
        let again = app.buttons["again"]
        let surface = app.descendants(matching: .any)["throwSurface"]
        let styles = app.buttons["style.halfLob"]
        for _ in 0..<2 {
            let deadline = Date().addingTimeInterval(25)
            while !styles.exists && !again.exists && Date() < deadline { usleep(300_000) }
            if again.exists { break }
            let from = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.15, thenDragTo: from.withOffset(CGVector(dx: 0, dy: 160)), withVelocity: .slow, thenHoldForDuration: 0.1)
            let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: styles)
            wait(for: [gone], timeout: 5)
        }
        XCTAssertTrue(again.waitForExistence(timeout: 25), "The result never came")
        let share = app.buttons["shareDaily"]
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10), "The share sheet never opened")
    }

    func testFrenchAndSpanish() {
        let app = launch()
        app.buttons["settingsGear"].tap()
        XCTAssertTrue(app.buttons["language.fr"].waitForExistence(timeout: 3))
        app.buttons["language.fr"].tap()
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 2))
        app.buttons["language.es"].tap()
        XCTAssertTrue(app.buttons["Cerrar"].waitForExistence(timeout: 2))
        app.buttons["closeSettings"].tap()
        XCTAssertEqual(app.buttons["play"].label, "Jugar")
    }

    func testRestartingFromThePauseStartsANewGame() {
        let app = launch()
        startMatchAndWaitForTurn(app)
        app.buttons["pause"].tap()
        let resume = app.buttons["resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 3))
        app.buttons["restart"].tap()
        let confirm = app.sheets.buttons["Restart"].exists ? app.sheets.buttons["Restart"] : app.buttons.matching(NSPredicate(format: "label == 'Restart' AND identifier != 'restart'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: resume)
        wait(for: [gone], timeout: 5)
        XCTAssertTrue(app.buttons["style.halfLob"].waitForExistence(timeout: 40), "The new match never started")
    }

    /// The link sits just above a terrain postcard, whose wide backdrop used to take its touches.
    func testTheRulesLeadToTheAcademy() {
        let app = launch(["-route", "rules"])
        let link = app.buttons["rules.academy"]
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        for _ in 0..<6 where !link.isHittable { app.scrollViews.firstMatch.swipeUp(velocity: .slow) }
        link.tap()
        XCTAssertTrue(app.buttons["lesson.highLob"].waitForExistence(timeout: 3))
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
