import XCTest

/// A Routine order longer than the screen: the page stays put with Shuffle on the screen, the
/// rows scroll inside their card with "Add workout" fixed under them, and a row held toward the
/// card's top scrolls the rows under it. Only the running app shows the scroll views' nesting
/// and the hold's autoscroll inside the card; where the card's height is capped is
/// `CappedStackTests`'.
@MainActor
extension RoutineUITests {
    /// Six workouts, Pull up next on top and Push, done last, at the bottom, out of sight.
    func testLongOrderScrollsInsideItsCard() {
        let app = launch(
            on: "2026-11-25",
            done: "Push@2026-11-23",
            more: ["-seedRoutineExtra", "3"],
        )
        app.openDrawer(andTap: "Routine")
        let shuffle = app.switches["routine.shuffle"]
        let add = app.buttons["routine.add"]
        XCTAssertTrue(shuffle.appears(), "No Shuffle on Routine")
        let screen = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(shuffle.frame.maxY, screen.maxY, "Shuffle is below the screen")
        XCTAssertTrue(add.isHittable, "Add workout isn't in sight")
        let push = app.buttons["6, Push"]
        XCTAssertFalse(push.isHittable, "Push shows, so the card wasn't capped")
        let shuffleTop = shuffle.frame.minY
        // The card's top: under the days' times.
        let cardTop = app.buttons["routine.time"].frame.maxY + 24
        XCTContext.runActivity(named: "A swipe in the card scrolls the rows, not the page") { _ in
            app.buttons["2, Legs"].swipeUp()
            XCTAssertTrue(push.settles(), "The rows kept moving")
            XCTAssertTrue(push.isHittable, "The swipe didn't scroll Push into sight")
            XCTAssertEqual(shuffle.frame.minY, shuffleTop, "The page moved")
            XCTAssertTrue(add.isHittable, "Add workout scrolled away with the rows")
        }
        XCTContext.runActivity(named: "Held at the card's top, a row scrolls the rows") { _ in
            XCTAssertFalse(app.buttons["1, Pull"].isHittable, "Pull is still in sight")
            let walk = app.buttons["5, Sunday long walk and stretch"]
            let origin = app.coordinate(withNormalizedOffset: .zero)
            walk.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
                forDuration: 0.8,
                thenDragTo: origin.withOffset(CGVector(dx: walk.frame.midX, dy: cardTop + 24)),
                withVelocity: .slow,
                thenHoldForDuration: 2.5,
            )
            XCTAssertTrue(
                app.buttons["1, Sunday long walk and stretch"].appears(within: 3),
                "The walk didn't reach the top: the rows didn't scroll under it",
            )
        }
    }
}
