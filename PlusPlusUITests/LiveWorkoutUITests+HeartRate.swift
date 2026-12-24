import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// The heart rate in the bar opens its card, which takes no tap from the key: the first logs
    /// a set and leaves it open. Another tap on the heart rate closes it. What the card draws and
    /// which readings it keeps are the package's.
    func theHeartRateOpensItsCard(in app: XCUIApplication, over row: XCUIElement) {
        XCTContext.runActivity(named: "Heart rate opens its card, and a set logs under it") { _ in
            let heartRate = app.buttons["workout.heartRate"]
            let card = app.descendants(matching: .any)["workout.heartRateCard"].firstMatch
            XCTAssertTrue(heartRate.appears(), "No heart rate in the bar")
            XCTAssertFalse(card.exists, "The card is open at Start")
            // After Start's countdown.
            XCTAssertTrue(app.workoutKey.appears(within: XCUIApplication.startInWait), "No key")
            heartRate.tapAtCenter()
            XCTAssertTrue(card.appears(), "A tap on the heart rate opened no card")
            app.tapWorkoutKey(reading: "Log set")
            let label = reading(row.label, until: { $0.contains("Set 2 of 3") }, within: 3)
            XCTAssertTrue(label.contains("Set 2 of 3"), "One tap logged no set: \(label)")
            XCTAssertTrue(card.exists, "Logging a set closed the card")
            heartRate.tapAtCenter()
            XCTAssertTrue(card.disappears(), "A second tap left the card open")
        }
    }
}
