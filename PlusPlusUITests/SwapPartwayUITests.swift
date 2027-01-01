import XCTest

/// An exercise swapped with a round of its superset done, in a workout under way: the list shows
/// the round done as it was and the sets left under the new exercise, the key's log goes to the
/// new one, and a Remove of it leaves the list on the exercises that stay. What the parts are and
/// where each write goes are the package's (`WorkoutPartsTests`, `AppSessionPartsTests`); this
/// holds the wire from the sheet to the list and the key, and the Remove: its animation fades one
/// list out as another comes in, and while both reported the current exercise's place, the app
/// hung. Its own test, since no other launches into a superset with a round done.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class SwapPartwayUITests: XCTestCase {
    @MainActor
    func testASwapPartwaySplitsTheSuperset() {
        let app = XCUIApplication()
        app.launchSeeding(
            ["push-up", "pull-up", "plank"],
            named: "Swap check",
            arguments: ["-seedSuperset", "0,1", "-seedSets", "3", "-seedLiveWorkout", "2"],
        )
        let more = app.buttons["exerciseSheet.more"]
        let choose = { (item: String, current: XCUIElement) in
            // The name, at the current row's top: its middle is its numbers.
            current.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.04)).tap()
            XCTAssertTrue(more.appears(), "No sheet with a More menu")
            more.tap()
            XCTAssertTrue(app.buttons[item].appears(), "The More menu offers no \(item)")
            app.buttons[item].tap()
        }
        let split = ["Push-up", "Pull-up", "Incline push-up", "Pull-up", "Plank"]
        XCTContext
            .runActivity(named: "The round done stays, the sets left are the new one's") { _ in
                choose("Swap exercise…", app.exerciseRows.element(boundBy: 0))
                let pick = app.pickerRows["Incline push-up, Bench"]
                XCTAssertTrue(pick.appears(), "Swap exercise… listed no Incline push-up")
                pick.tap()
                XCTAssertTrue(more.disappears(), "The pick left the sheet up")
                XCTAssertEqual(reading(app.exerciseNames, becoming: split, within: 3), split)
            }
        XCTContext.runActivity(named: "The key logs the new exercise") { _ in
            app.tapWorkoutKey(reading: "Log set")
            let row = app.exerciseRows.element(boundBy: 2)
            let logged = reading(row.label, until: { $0.hasSuffix("1 of 2 sets done") }, within: 3)
            XCTAssertTrue(logged.hasPrefix("Incline push-up"), "Logged on \(logged)")
            XCTAssertTrue(logged.hasSuffix("1 of 2 sets done"), "The log didn't show: \(logged)")
        }
        XCTContext.runActivity(named: "Jump to here goes to the new one's next round") { _ in
            let next = app.exerciseRows.element(boundBy: 3)
            _ = reading(next.label, until: { $0.hasPrefix("Pull-up, Round 1") }, within: 3)
            XCTAssertTrue(next.settles(), "The move to Pull-up never ended")
            app.swipeDown()
            let row = app.exerciseRows.element(boundBy: 2)
            XCTAssertTrue(row.settles(), "The list never came to rest")
            choose("Jump to here", row)
            let round = "Incline push-up, Round 2 of 2"
            let label = reading(row.label, until: { $0.hasPrefix(round) }, within: 3)
            XCTAssertTrue(label.hasPrefix(round), "The jump went to \(label)")
        }
        XCTContext.runActivity(named: "A hold opens the menu while rows can't be moved") { _ in
            XCTAssertTrue(more.disappears(), "The jump left the sheet up")
            app.exerciseRows.element(boundBy: 4).center.press(forDuration: 1)
            let customize = app.buttons["Customize…"]
            XCTAssertTrue(customize.appears(), "The hold opened no menu")
            app.point(x: 20, y: 120).tap()
            XCTAssertTrue(customize.disappears(), "A tap outside left the menu up")
        }
        XCTContext.runActivity(named: "Remove leaves the list on what stays") { _ in
            XCTAssertTrue(more.disappears(), "The jump left the sheet up")
            // The current one, landed under the bar: where the app hung.
            choose("Remove", app.exerciseRows.element(boundBy: 2))
            XCTAssertTrue(more.disappears(), "Remove left the sheet up")
            let left = ["Pull-up", "Plank"]
            XCTAssertEqual(reading(app.exerciseNames, becoming: left, within: 3), left)
        }
    }
}
