import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// The heart rate in the bar opens its card. A touch on the card leaves it; one anywhere else
    /// closes it and does its own work: the heart rate's own tap doesn't open it again, and one
    /// tap on the key logs one set; `theWayBackScrollsToIt(in:)`, in the other test, scrolls with
    /// it open. What the
    /// card draws and which readings it
    /// keeps are the package's.
    func theHeartRateOpensItsCard(in app: XCUIApplication, over row: XCUIElement) {
        XCTContext.runActivity(named: "A touch outside the heart rate's card closes it") { _ in
            let (heartRate, card) = (app.heartRate, app.heartRateCard)
            XCTAssertTrue(heartRate.appears(), "No heart rate in the bar")
            XCTAssertFalse(card.exists, "The card is open at Start")
            // Through Start's countdown, which the key comes up after.
            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "A tap on the heart rate opened no card")
            let graph = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            let list = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            graph.press(forDuration: 0.1, thenDragTo: list)
            // A touch closes it as it comes down, over a second before a drag returns.
            XCTAssertTrue(card.exists, "A drag from the graph closed the card")

            heartRate.tapAtCenter()
            XCTAssertTrue(card.disappears(), "A second tap left the card open")

            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "The card did not open again")
            XCTAssertTrue(app.workoutKey.appears(within: XCUIApplication.startInWait), "No key")
            XCTAssertTrue(card.exists, "The countdown's end closed the card")
            app.tapWorkoutKey(reading: "Log set")
            let label = reading(row.label, until: { $0.contains("Set 2 of 3") }, within: 3)
            XCTAssertTrue(label.contains("Set 2 of 3"), "One tap logged no set: \(label)")
            XCTAssertTrue(card.disappears(), "Logging a set left the card open")
        }
    }
}

@MainActor
extension XCUIApplication {
    var heartRate: XCUIElement { buttons["workout.heartRate"] }

    var heartRateCard: XCUIElement {
        descendants(matching: .any)["workout.heartRateCard"].firstMatch
    }
}
