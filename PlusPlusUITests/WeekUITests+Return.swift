import XCTest

/// Coming back to the app after a long time away, in the running app: that leaving and
/// returning reach `AppSession.cameBack(after:…)`, and that a name being typed, which only the
/// text system knows of, keeps the app where it is. Which workout a return shows, and from
/// where, is `AppSessionReturnTests`'.
@MainActor
extension WeekUITests {
    /// Monday, with Push up. `-leftForegroundAt 0` is read ahead of the time the app stores as
    /// it leaves, so every return is after a long time away.
    func testReturnAfterALongTimeAway() throws {
        let app = launch(on: "2026-11-23", done: "", more: ["-leftForegroundAt", "0"])
        let title = app.workoutTitle
        XCTAssertEqual(title.value(becoming: "Push"), "Push")
        app.openDrawer(andTap: "Workouts")
        let legs = app.listedWorkout(named: "Legs")
        XCTAssertTrue(legs.appears(), "No Legs on Workouts")
        legs.tap()
        XCTAssertEqual(title.value(becoming: "Legs"), "Legs")
        // The workout slides in as it is pushed.
        XCTAssertTrue(title.settles(), "The title kept moving after the push")
        let back = app.buttons["BackButton"]
        try XCTContext.runActivity(named: "With a name being typed, the app stays as it was") { _ in
            try title.tapToEditAtEnd(keyboard: app.keyboards.element)
            title.typeText(" day")
            XCTAssertEqual(title.value(becoming: "Legs day"), "Legs day")
            leaveAndReturn(to: app)
            XCTAssertTrue(app.buttons["Menu"].staysAway(for: 1), "The return left the workout")
            XCTAssertTrue(back.exists, "The workout is no longer the one pushed")
            // Still being edited: what is typed next goes on the end.
            title.typeText("s\n")
            XCTAssertEqual(title.value(becoming: "Legs days"), "Legs days")
        }
        XCTContext.runActivity(named: "With nothing being typed, the workout up shows") { _ in
            leaveAndReturn(to: app)
            XCTAssertEqual(title.value(becoming: "Push", within: 5), "Push")
            XCTAssertTrue(back.disappears(), "The workout up shows as a pushed one")
            XCTAssertTrue(app.buttons["Menu"].exists, "No ++ over the workout up")
        }
    }

    /// Home, then back to the app, as from its icon.
    private func leaveAndReturn(to app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5), "The app stayed in front")
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 5), "The app didn't come back")
    }
}
