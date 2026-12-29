import XCTest

/// Two fingers on a finished workout's heart rate zoom it, which only the running app's own touches
/// show: how far a pinch goes is `ChartWindowTests`', and what opening an exercise zooms to is
/// `HeartRateWindowTests`'. A tap on the line opens the exercise done then, so the same tap opens
/// another once it is zoomed; and the list, which the pinch is over, doesn't scroll.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class FinishedChartUITests: XCTestCase {
    @MainActor
    func testPinchZoomsTheHeartRate() {
        let app = XCUIApplication()
        let exercises = ["barbell-bench-press", "pull-up", "dumbbell-row", "push-up", "plank"]
        app.launchSeeding(exercises, named: "Pinch check", arguments: [
            "-seedLiveWorkout", "60", "-seedMinutes", "60", "-seedHeartRate", "YES",
        ])
        app.buttons["Finish workout"].tap()
        let chart = app.descendants(matching: .any)["finished.chart"].firstMatch
        XCTAssertTrue(chart.appears(), "Finish showed no heart rate")
        XCTAssertTrue(settling(chart.frame.minY, still: 0.25, within: 5), "It never came to rest")
        let top = chart.frame.minY
        // Late in the first exercise's time while all of the workout is drawn. XCTest's fingers
        // spread by under half again on something this short, enough to bring the second there.
        let early = chart.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.5))

        chart.pinch(withScale: 4, velocity: 4)
        XCTAssertTrue(settling(chart.frame.minY, still: 0.25, within: 3), "It never came to rest")
        XCTAssertEqual(chart.frame.minY, top, accuracy: 1, "A pinch scrolled the list")
        XCTAssertTrue(chart.label.contains("Barbell bench press"), "A pinch opened another")
        early.tap()
        let label = reading(
            chart.label,
            until: { !$0.contains("Barbell bench press") },
            within: 2,
        )
        XCTAssertFalse(
            label.contains("Barbell bench press"),
            "Zoomed in, a tap late in its time still opened the first exercise: \(label)",
        )
    }
}
