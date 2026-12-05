import XCTest

/// With Reduce Motion, a set logged that moves on to the next exercise lands that exercise under
/// the bar, where the move with motion lands it (`LiveWorkoutUITests`). The crossfade scrolled to
/// the landing with no room under the list's end, so the scroll stopped at the old end, 56 pt
/// short, and the exercise left still showed above. Six rows of one set each, so the move comes
/// after one tap and what follows the next row is shorter than the screen. Only the running app's
/// scroll view shows where the list rests. Its own test, since it launches with Reduce Motion
/// (`-reduceMotion`).
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class ReduceMotionUITests: XCTestCase {
    @MainActor
    func testMoveLandsTheNextExerciseUnderTheBar() {
        let app = XCUIApplication()
        app.launchSeeding(
            [
                "barbell-bench-press", "pull-up", "goblet-squat", "band-pull-apart",
                "balance-board-hold", "barbell-back-squat",
            ],
            named: "Reduce Motion check",
            arguments: ["-seedSets", "1", "-reduceMotion", "YES"],
        )
        XCTContext.runActivity(named: "A move lands the next exercise under the bar") { _ in
            app.buttons["Start"].tap()
            app.tapWorkoutKey(reading: "Log set")
            let pullUp = app.exerciseRows.element(boundBy: 1)
            XCTAssertTrue(
                reading(pullUp.label, until: { $0.hasPrefix("Pull-up, Set 1 of 1") }, within: 3)
                    .hasPrefix("Pull-up, Set 1 of 1"),
                "The set did not move on to Pull-up: \(pullUp.label)",
            )
            XCTAssertTrue(
                settling(pullUp.frame.minY, still: 0.25, within: 3),
                "After the move, the list never came to rest",
            )
            let bar = app.navigationBars.firstMatch.frame.maxY
            let low = pullUp.frame.minY - bar - XCUIApplication.currentLabelDrop
            XCTAssertLessThan(abs(low), 1, "After the move, Pull-up rests \(low) pt low")
            attach(named: "reduce-motion-moved-on")
        }
    }
}
