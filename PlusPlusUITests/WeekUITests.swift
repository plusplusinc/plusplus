import XCTest

/// The week plan on screen, in the drawings' week (`-seedWeek`): Push, Pull, and Legs on
/// Monday, Tuesday, Thursday, Friday, and Saturday, with today set by `-today`. What is up on
/// each day is `WeekPlanTests`', and launch's choice among workouts `StoreWeekTests`'; this
/// checks that launch lands on it with its line, and that Week shows the same.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class WeekUITests: XCTestCase {
    @MainActor
    private func launch(on day: String, done: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-resetStore", "YES", "-noUIKitAnimations", "YES",
            "-seedWeek", "YES", "-today", day, "-seedWeekDone", done,
        ]
        app.launch()
        XCTAssertTrue(app.workoutTitle.appears(within: 10), "No title after launch")
        return app
    }

    /// Wednesday, with Monday's Push done and Tuesday's Pull missed: launch opens Pull with its
    /// line, and Week says the same, Pull first and green.
    @MainActor
    func testLaunchAfterAMiss() {
        let app = launch(on: "2026-11-25", done: "Push@2026-11-23")
        XCTAssertEqual(app.workoutTitle.value(becoming: "Pull"), "Pull")
        let line = app.staticTexts["workout.up"]
        XCTAssertTrue(line.appears(), "No line under the workout up")
        XCTAssertEqual(line.label, "Up next, since Tuesday")
        attach(named: "launch-missed")
        app.openDrawer(andTap: "Week")
        XCTAssertTrue(
            app.staticTexts["Next: Pull, then Legs, then Push"].appears(),
            "Week's Next line doesn't start from Pull",
        )
        XCTAssertTrue(app.buttons["Thursday"].exists, "No day toggles")
        XCTAssertTrue(app.buttons["Thursday"].isSelected, "Thursday isn't on")
        XCTAssertFalse(app.buttons["Wednesday"].isSelected, "Wednesday is on")
        attach(named: "week")
        XCTContext.runActivity(named: "Held and dragged onto Pull, Legs comes up after Push") { _ in
            let legs = app.staticTexts["Legs"].firstMatch
            let pull = app.staticTexts["Pull"].firstMatch
            legs.press(forDuration: 0.8, thenDragTo: pull)
            // Push, Legs, Pull: the order goes on from Push, the last done, so Legs is up now,
            // since the same Tuesday.
            XCTAssertTrue(
                app.staticTexts["Next: Legs, then Pull, then Push"].appears(within: 3),
                "The Next line didn't follow the drag",
            )
            XCTAssertTrue(
                app.staticTexts["2, Legs, Up next, since Tuesday"].exists,
                "Legs isn't second and up",
            )
        }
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
