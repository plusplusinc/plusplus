import XCTest

/// A resting row left swiped open when a timed set runs out and makes it the current exercise
/// closes on its own: it stayed slid aside, its name cut off at the screen's edge, until a touch
/// elsewhere. Only a timed set gets there, since a tap on the key closes an open row. Here, not in
/// a hosted view, since only a real touch in the running app opens the system's swipe. That the
/// current row then offers no Remove is `RowSwipeAccessibilityTests`'. Its own test, since it
/// launches with a timed set before another exercise; swiped through "Start in", so there are
/// about 14 s to open the row in.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class RowSwipeUITests: XCTestCase {
    @MainActor
    func testRowSwipedOpenClosesAsItBecomesCurrent() {
        let app = XCUIApplication()
        app.launchSeeding(
            ["plank", "barbell-bench-press", "pull-up"],
            named: "Swipe check",
            arguments: ["-seedSets", "1", "-seedTime", "3"],
        )
        let next = app.exerciseRows.element(boundBy: 1)
        let closed = next.frame.minX
        XCTContext.runActivity(named: "A row swiped open closes as it becomes current") { _ in
            app.buttons["Start"].tap()
            XCTAssertTrue(app.workoutTime.appears(), "Start began no workout")
            XCTAssertTrue(
                settling(next.frame.minY, still: 0.25, within: 3),
                "After Start, the list never came to rest",
            )
            next.swipeOpen()
            XCTAssertTrue(app.buttons["Remove"].appears(), "A swipe did not open the row")
            XCTAssertTrue(
                reading(
                    next.label,
                    until: { $0.hasPrefix("Barbell bench press, Set 1 of 1") },
                    within: 20,
                )
                .hasPrefix("Barbell bench press, Set 1 of 1"),
                "The timed set did not move on to Barbell bench press: \(next.label)",
            )
            XCTAssertTrue(
                settling(next.frame.minY, still: 0.25, within: 3),
                "After the move, the list never came to rest",
            )
            // Current, a row's label reaches a few points further out than at rest.
            let aside = closed - next.frame.minX
            XCTAssertLessThan(aside, 10, "The current exercise sits \(aside) pt off to the side")
            attach(named: "swiped-row-current")
        }
    }
}
