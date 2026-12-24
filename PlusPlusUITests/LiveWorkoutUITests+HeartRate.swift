import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// The heart rate in the bar opens its graph in a popover. Another tap on the heart rate
    /// closes it, and so does one on the key, which logs nothing until the next. What the graph
    /// draws and which readings it keeps are the package's.
    func theHeartRateOpensItsGraph(in app: XCUIApplication, over row: XCUIElement) {
        XCTContext.runActivity(named: "Heart rate opens its graph, and a tap closes it") { _ in
            let heartRate = app.buttons["workout.heartRate"]
            let graph = app.descendants(matching: .any)["workout.heartRateGraph"]
            XCTAssertTrue(heartRate.appears(), "No heart rate in the bar")
            XCTAssertFalse(graph.exists, "The graph is open at Start")
            let button = heartRate.frame
            // After Start's countdown.
            XCTAssertTrue(app.workoutKey.appears(within: XCUIApplication.startInWait), "No key")
            let key = app.workoutKey.frame
            heartRate.tapAtCenter()
            XCTAssertTrue(graph.appears(), "A tap on the heart rate opened no graph")
            tap(button, in: app)
            XCTAssertTrue(graph.disappears(), "A second tap left the graph open")
            heartRate.tapAtCenter()
            XCTAssertTrue(graph.appears(), "The graph did not open again")
            tap(key, in: app)
            XCTAssertTrue(graph.disappears(), "A tap outside left the graph open")
            XCTAssertTrue(row.label.contains("Set 1 of 3"), "It logged a set: \(row.label)")
            app.tapWorkoutKey(reading: "Log set")
            let label = reading(row.label, until: { $0.contains("Set 2 of 3") }, within: 3)
            XCTAssertTrue(label.contains("Set 2 of 3"), "No set logged: \(label)")
        }
    }

    /// A tap at the middle of `frame`: under a popover, its element is out of the tree.
    private func tap(_ frame: CGRect, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.midY))
            .tap()
    }
}
