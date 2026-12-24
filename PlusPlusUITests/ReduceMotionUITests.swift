import XCTest

/// With Reduce Motion, Start, and a set logged that moves on to the next exercise, land the
/// current exercise under the bar, where they land it with motion (`WorkoutFinishUITests`,
/// `LiveWorkoutUITests`). Start's crossfade gave up its key's room in the bar and took it back as
/// the workout's key came up, and the list rested up to 11 pt low. A move's scrolled to the
/// landing with no room under the list's end, so the scroll stopped at the old end, 56 pt short,
/// and the exercise left still showed above. Six rows of one set each, so the move comes
/// after one tap and what follows the next row is shorter than the screen. Only the running app's
/// scroll view shows where the list rests. Its own test, since it launches with Reduce Motion
/// (`-reduceMotion`).
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class ReduceMotionUITests: XCTestCase {
    @MainActor
    func testStartAndAMoveLandUnderTheBar() {
        let app = XCUIApplication()
        app.launchSeeding(
            [
                "barbell-bench-press", "pull-up", "goblet-squat", "band-pull-apart",
                "balance-board-hold", "barbell-back-squat",
            ],
            named: "Reduce Motion check",
            arguments: ["-seedSets", "1", "-reduceMotion", "YES"],
        )
        XCTContext.runActivity(named: "Start rests the first exercise under the bar") { _ in
            app.buttons["Start"].tap()
            XCTAssertTrue(app.workoutTime.appears(), "Start began no workout")
            rests(app.exerciseRows.element(boundBy: 0), underTheBarOf: app, after: "start")
        }
        XCTContext.runActivity(named: "A move lands the next exercise under the bar") { _ in
            app.tapWorkoutKey(reading: "Log set")
            let pullUp = app.exerciseRows.element(boundBy: 1)
            XCTAssertTrue(
                reading(pullUp.label, until: { $0.hasPrefix("Pull-up, Set 1 of 1") }, within: 3)
                    .hasPrefix("Pull-up, Set 1 of 1"),
                "The set did not move on to Pull-up: \(pullUp.label)",
            )
            rests(pullUp, underTheBarOf: app, after: "move")
        }
    }

    /// Checks that `row`, the current exercise, comes to rest where the list lands it with motion.
    @MainActor
    private func rests(
        _ row: XCUIElement,
        underTheBarOf app: XCUIApplication,
        after moment: String,
    ) {
        XCTAssertTrue(
            settling(row.frame.minY, still: 0.25, within: 3),
            "After the \(moment), the list never came to rest",
        )
        let bar = app.navigationBars.firstMatch.frame.maxY
        let low = row.frame.minY - bar - XCUIApplication.currentLabelDrop
        XCTAssertLessThan(abs(low), 1, "After the \(moment), the exercise rests \(low) pt low")
        attach(named: "reduce-motion-\(moment)")
    }
}
