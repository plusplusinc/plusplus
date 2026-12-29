import XCTest

/// A workout left open hours ago asks, as the app opens on it, whether it is done; kept going, it
/// runs on, and is not asked about at the next launch, and ended partway it opens again at its top;
/// asked again, Finish goes to Log.
/// When it is left open and where its Finish ends it are `LeftOpenTests`' and
/// `AppSessionLeftOpenTests`'; this is the system dialog coming up with the screen, in a launch,
/// and its buttons' wires, which only the running app gives.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class WorkoutLeftOpenUITests: XCTestCase {
    /// One set logged five hours ago, of three.
    private static let leftOpen = ["-seedSets", "3", "-seedLiveWorkout", "1", "-seedAgo", "18000"]
    private static let question = "Are you done with this workout?"

    @MainActor
    func testWorkoutLeftOpenAsksAtLaunch() {
        let app = XCUIApplication()
        XCTContext.runActivity(named: "Kept going, it runs on and doesn't ask again") { _ in
            app.launchSeeding(["dumbbell-bench-press"], arguments: Self.leftOpen)
            XCTAssertTrue(app.alerts[Self.question].appears(), "The launch asked nothing")
            XCTAssertFalse(app.buttons["Discard workout"].exists, "Discard beside a logged set")
            app.buttons["Keep going"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[Self.question].disappears(), "The question stayed")
            XCTAssertTrue(app.workoutTime.exists, "Keep going ended the workout")
            app.relaunch()
            XCTAssertTrue(app.workoutTime.appears(), "The relaunch lost the workout")
            XCTAssertTrue(app.staticTexts[Self.question].staysAway(), "The relaunch asked again")
        }
        XCTContext.runActivity(named: "Ended partway, it opens from Log at its top") { _ in
            app.openEndDialog(withSetsLogged: true)
            app.alerts.buttons["Finish workout"].tap()
            comesIntoLog(in: app).tap()
            let day = app.buttons["finished.day"]
            XCTAssertTrue(day.appears(), "Log's row opened no page")
            XCTAssertTrue(day.settles(), "The day kept moving")
            app.viewWorkout(from: day)
            XCTAssertTrue(day.disappears(), "The page never became the workout")
            XCTAssertGreaterThan(
                app.workoutTitle.frame.minY,
                app.navigationBars.firstMatch.frame.maxY - 1,
                "The workout opened scrolled down to the exercise it was ended on",
            )
        }
        XCTContext.runActivity(named: "Finish goes to Log") { _ in
            app.launchSeeding(["dumbbell-bench-press"], arguments: Self.leftOpen)
            let finish = app.buttons["Finish workout"].firstMatch
            XCTAssertTrue(finish.appears(), "The question offered no Finish")
            finish.tap()
            // Ended at its last set, not at the tap hours later.
            let logged = comesIntoLog(in: app)
            XCTAssertTrue(logged.label.hasSuffix(", 0 minutes"), "Log's row reads \(logged.label)")
        }
    }

    /// The newest workout in Log, once a finish has brought it in.
    @MainActor
    private func comesIntoLog(in app: XCUIApplication) -> XCUIElement {
        let logged = app.buttons.matching(identifier: "log.workout").firstMatch
        XCTAssertTrue(logged.appears(within: 8), "The workout never came into Log")
        XCTAssertTrue(logged.settles(), "Log kept moving")
        return logged
    }
}
