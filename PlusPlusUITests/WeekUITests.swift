import XCTest

/// The week plan on screen, in the drawings' week (`-seedWeek`): Push, Pull, and Legs on
/// Monday, Tuesday, Thursday, Friday, and Saturday, with today set by `-today`. What is up on
/// each day is `WeekPlanTests`', and launch's choice among workouts `StoreWeekTests`'; this
/// checks that launch lands on it with its line, and that Week shows the same; and that a row's
/// hold, swipe, and tap each reach only their own action, back and Create workout's push coming
/// back to Week. What the order keeps through them is `AppSessionWeekTests`'.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class WeekUITests: XCTestCase {
    @MainActor
    func launch(on day: String, done: String, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-resetStore", "YES", "-noUIKitAnimations", "YES",
            "-seedWeek", "YES", "-today", day, "-seedWeekDone", done,
        ] + more
        app.launch()
        XCTAssertTrue(app.workoutTitle.appears(within: 10), "No title after launch")
        return app
    }

    /// Wednesday, with Monday's Push done and Tuesday's Pull missed: launch opens Pull with its
    /// line, and Routine says the same, Pull on top and green, Push, done last, at the bottom.
    @MainActor
    func testLaunchAfterAMiss() {
        let app = launch(on: "2026-11-25", done: "Push@2026-11-23")
        XCTAssertEqual(app.workoutTitle.value(becoming: "Pull"), "Pull")
        let line = app.staticTexts["workout.up"]
        XCTAssertTrue(line.appears(), "No line under the workout up")
        XCTAssertEqual(line.label, "Up next, since Tuesday")
        attach(named: "launch-missed")
        app.openDrawer(andTap: "Routine")
        let pull = app.buttons["1, Pull"]
        XCTAssertTrue(pull.appears(), "Pull isn't on top")
        XCTAssertTrue(
            (pull.value as? String)?.hasPrefix("Up next, since Tuesday, ") == true,
            "Pull isn't up",
        )
        XCTAssertTrue(app.buttons["3, Push"].exists, "Push, done last, isn't at the bottom")
        XCTAssertTrue(app.buttons["Thursday"].exists, "No day toggles")
        XCTAssertTrue(app.buttons["Thursday"].isSelected, "Thursday isn't on")
        XCTAssertFalse(app.buttons["Wednesday"].isSelected, "Wednesday is on")
        attach(named: "week")
        XCTContext.runActivity(named: "Held and dragged onto Pull, Legs is on top and up") { _ in
            app.buttons["2, Legs"].press(forDuration: 0.8, thenDragTo: pull)
            // Legs, Pull, Push, as dropped: the top row is next, up since the same Tuesday.
            let legs = app.buttons["1, Legs"]
            XCTAssertTrue(legs.appears(within: 3), "Legs isn't on top")
            XCTAssertTrue(
                (legs.value as? String)?.hasPrefix("Up next, since Tuesday, ") == true,
                "Legs isn't up",
            )
            XCTAssertTrue(app.buttons["2, Pull"].exists, "Pull isn't second as dropped")
            XCTAssertFalse(app.buttons["BackButton"].exists, "The hold opened Legs as it let go")
        }
        XCTContext.runActivity(named: "Swiped, Push shows Remove and opens nothing") { _ in
            app.buttons["3, Push"].swipeOpen()
            XCTAssertTrue(app.buttons["Remove"].appears(), "The swipe showed no Remove")
            XCTAssertFalse(app.buttons["BackButton"].exists, "The swipe opened Push")
            app.staticTexts["Routine"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Remove"].disappears(), "Remove stayed out")
        }
        XCTContext.runActivity(named: "Tapped, Pull opens, and back returns to Routine") { _ in
            app.buttons["2, Pull"].tap()
            XCTAssertEqual(app.workoutTitle.value(becoming: "Pull"), "Pull")
            app.tapBack()
            XCTAssertTrue(app.buttons["2, Pull"].appears(), "Back didn't return to Routine")
        }
        XCTContext.runActivity(named: "Create workout opens one; left empty, it isn't kept") { _ in
            app.buttons["week.add"].tap()
            app.buttons["week.create"].tap()
            XCTAssertTrue(app.buttons["BackButton"].appears(), "Create workout opened nothing")
            XCTAssertEqual(app.workoutTitle.value(becoming: "New workout"), "New workout")
            app.tapBack()
            XCTAssertTrue(app.buttons["2, Pull"].appears(), "Back didn't return to Routine")
            let rows = app.buttons.matching(identifier: "week.row")
            XCTAssertEqual(rows.count, 3, "The empty workout stayed in the order")
        }
        removeAddAndDelete(in: app)
        XCTContext.runActivity(named: "Shuffle, tapped, stays chosen after a relaunch") { _ in
            shuffleSurvivesRelaunch(app)
        }
        shuffleHoldMovesNothing(in: app)
    }

    /// Shuffle's tap reaches the plan, and the plan's Shuffle the store. What it draws is
    /// `WeekShuffleTests`', and every stored field's round trip `StoreWeekTests`'.
    @MainActor
    private func shuffleSurvivesRelaunch(_ app: XCUIApplication) {
        let shuffle = app.switches["week.shuffle"]
        XCTAssertEqual(shuffle.value as? String, "0", "Shuffle starts on")
        shuffle.switches.firstMatch.tap()
        XCTAssertEqual(shuffle.value(becoming: "1"), "1", "The tap didn't turn Shuffle on")
        app.relaunch()
        app.openDrawer(andTap: "Routine")
        XCTAssertTrue(shuffle.appears(), "No Shuffle on Routine after the relaunch")
        XCTAssertEqual(shuffle.value as? String, "1", "Shuffle wasn't kept")
    }

    /// Thursday, with Pull done on Wednesday's rest day: launch opens Legs, up today; Start
    /// fades its line.
    @MainActor
    func testLaunchOnTime() {
        let app = launch(on: "2026-11-26", done: "Push@2026-11-23,Pull@2026-11-25")
        XCTAssertEqual(app.workoutTitle.value(becoming: "Legs"), "Legs")
        let line = app.staticTexts["workout.up"]
        XCTAssertTrue(line.appears(), "No line under the workout up")
        XCTAssertEqual(line.label, "Up today")
        app.buttons["Start"].tap()
        XCTAssertTrue(line.disappears(within: 3), "The line stayed through Start")
    }
}
