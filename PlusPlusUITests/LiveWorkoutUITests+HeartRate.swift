import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// The heart rate in the bar opens its card. A touch on the card leaves it; one anywhere else
    /// closes it and does its own work: the heart rate's own tap doesn't open it again, a scroll
    /// closes it, and one tap on the key logs one set. What the card draws and which readings it
    /// keeps are the package's.
    func theHeartRateOpensItsCard(in app: XCUIApplication, over row: XCUIElement) {
        XCTContext.runActivity(named: "A touch outside the heart rate's card closes it") { _ in
            let heartRate = app.buttons["workout.heartRate"]
            let card = app.descendants(matching: .any)["workout.heartRateCard"].firstMatch
            XCTAssertTrue(heartRate.appears(), "No heart rate in the bar")
            XCTAssertFalse(card.exists, "The card is open at Start")
            // After Start's countdown.
            XCTAssertTrue(app.workoutKey.appears(within: XCUIApplication.startInWait), "No key")

            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "A tap on the heart rate opened no card")
            let graph = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let list = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            graph.press(forDuration: 0.1, thenDragTo: list)
            XCTAssertTrue(
                reading(card.exists, becoming: false, within: 0.5),
                "A drag from the graph closed the card",
            )

            heartRate.tapAtCenter()
            XCTAssertTrue(card.disappears(), "A second tap left the card open")

            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "The card did not open again")
            list.press(
                forDuration: 0,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)),
            )
            XCTAssertTrue(card.disappears(), "A scroll left the card open")

            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "The card did not open after a scroll")
            app.tapWorkoutKey(reading: "Log set")
            let label = reading(row.label, until: { $0.contains("Set 2 of 3") }, within: 3)
            XCTAssertTrue(label.contains("Set 2 of 3"), "One tap logged no set: \(label)")
            XCTAssertTrue(card.disappears(), "Logging a set left the card open")
        }
    }
}
