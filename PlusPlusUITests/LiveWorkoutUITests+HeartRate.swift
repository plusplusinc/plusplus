import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// The heart rate in the bar opens its graph under it, the current exercise keeping its
    /// place under the graph; a set logs with it open; only another tap closes it. What the graph
    /// draws and which readings it keeps are the package's.
    func theHeartRateOpensItsGraph(in app: XCUIApplication, over row: XCUIElement) {
        XCTContext
            .runActivity(named: "Heart rate opens its graph, which stays as a set logs") { _ in
                let heartRate = app.buttons["workout.heartRate"]
                let graph = app.descendants(matching: .any)["workout.heartRateGraph"]
                XCTAssertTrue(heartRate.appears(), "No heart rate in the bar")
                XCTAssertFalse(graph.exists, "The graph is open at Start")
                let closed = row.frame.minY
                heartRate.tapAtCenter()
                XCTAssertTrue(graph.appears(), "A tap on the heart rate opened no graph")
                let height = graph.frame.height
                let open = reading(
                    row.frame.minY,
                    until: { abs($0 - closed - height) < 2 },
                    within: 2,
                )
                XCTAssertLessThan(abs(open - closed - height), 2, "The exercise left its place")
                app.tapWorkoutKey(reading: "Log set")
                let label = reading(row.label, until: { $0.contains("Set 2 of 3") }, within: 3)
                XCTAssertTrue(label.contains("Set 2 of 3"), "No set logged: \(label)")
                XCTAssertTrue(graph.exists, "A log closed the graph")
                heartRate.tapAtCenter()
                XCTAssertTrue(graph.disappears(), "A second tap left the graph open")
                let back = reading(row.frame.minY, until: { abs($0 - closed) < 2 }, within: 2)
                XCTAssertLessThan(abs(back - closed), 2, "The exercise did not come back")
            }
    }
}
