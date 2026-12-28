import XCTest

/// A workout left open hours ago asks, as the app opens on it, whether it is done; kept going, it
/// runs on, and is not asked about at the next launch; asked again, Finish then Done goes to Log,
/// where a tap opens one of its exercises at a time.
/// When it is left open and where its Finish ends it are `LeftOpenTests`' and
/// `AppSessionLeftOpenTests`'; this is the system dialog coming up with the screen, in a launch,
/// and its buttons' wires, which only the running app gives.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class WorkoutLeftOpenUITests: XCTestCase {
    /// One set logged five hours ago, of three.
    private static let leftOpen = ["-seedSets", "3", "-seedLiveWorkout", "1", "-seedAgo", "18000"]
    /// Of three exercises, two sets short of the end, so each has something done.
    private static let leftOpenOnThree = [
        "-seedSets", "3", "-seedLiveWorkout", "7", "-seedAgo", "18000",
    ]
    private static let question = "Are you done with this workout?"

    @MainActor
    func testWorkoutLeftOpenAsksAtLaunch() {
        let app = XCUIApplication()
        var key = CGRect.zero
        XCTContext.runActivity(named: "Kept going, it runs on and doesn't ask again") { _ in
            app.launchSeeding(["dumbbell-bench-press"], arguments: Self.leftOpen)
            XCTAssertTrue(app.alerts[Self.question].appears(), "The launch asked nothing")
            XCTAssertFalse(app.buttons["Discard workout"].exists, "Discard beside a logged set")
            app.buttons["Keep going"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[Self.question].disappears(), "The question stayed")
            XCTAssertTrue(app.workoutTime.exists, "Keep going ended the workout")
            app.relaunch()
            XCTAssertTrue(app.workoutTime.appears(), "The relaunch lost the workout")
            XCTAssertTrue(app.staticTexts[Self.question].staysAway(), "The relaunch asked again")
            key = app.workoutKey.frame
        }
        // Done tapped where it comes to rest as soon as it is there, still rising: only the running
        // app's hit testing says that lands.
        XCTContext.runActivity(named: "Finish, then Done as it rises, goes to Log") { _ in
            app.launchSeeding(
                ["dumbbell-bench-press", "pull-up", "plank"],
                arguments: Self.leftOpenOnThree,
            )
            let finish = app.buttons["Finish workout"].firstMatch
            XCTAssertTrue(finish.appears(), "The question offered no Finish")
            finish.tap()
            // Ended at its last set, as Log has it, not at the tap hours later.
            XCTAssertEqual(
                app.workoutTime.value(becoming: "0 seconds"), "0 seconds", "The time ran on",
            )
            let done = app.buttons["Done"]
            XCTAssertTrue(done.appears(within: 8), "The key never turned into Done")
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: key.midX, dy: key.midY))
                .tap()
            let logged = app.buttons.matching(identifier: "log.workout").firstMatch
            XCTAssertTrue(logged.appears(within: 8), "The workout never came into Log")
            XCTAssertTrue(logged.settles(), "Log kept moving")
            logged.tap()
        }
        tapsOpenOneAtATime(in: app)
    }

    /// In the workout Log opened, its first exercise open: a tap on one below it, then on one
    /// above that. Where the list goes is `FinishedPlacesTests`' and `FinishedListTests`'; this is
    /// the tap reaching a closed row, which only the running app's hit testing says.
    @MainActor
    private func tapsOpenOneAtATime(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A tap opens a finished exercise, and closes the other") { _ in
                let rows = app.descendants(matching: .any).matching(identifier: "finished.exercise")
                let set = app.buttons
                    .matching(NSPredicate(format: "label BEGINSWITH %@", "Set 1, "))
                XCTAssertTrue(
                    rows.element(boundBy: 2).appears(),
                    "Log opened without its exercises",
                )
                XCTAssertTrue(rows.element(boundBy: 2).settles(), "The opened workout kept moving")
                for (row, side) in [(2, "below"), (1, "above")] {
                    let top = rows.element(boundBy: row).frame.minY
                    rows.element(boundBy: row).tap()
                    XCTAssertTrue(
                        settling(set.firstMatch.frame.minY, still: 0.25, within: 3),
                        "The list never came to rest",
                    )
                    XCTAssertEqual(set.count, 1, "Not one exercise open after a tap \(side)")
                    let open = rows.element(boundBy: row).frame
                    let next = row == 2 ? CGFloat.infinity : rows.element(boundBy: row + 1).frame
                        .minY
                    XCTAssertTrue(
                        (open.minY ..< next).contains(set.firstMatch.frame.minY),
                        "The exercise tapped \(side) the open one isn't the one open",
                    )
                    if side == "above" {
                        XCTAssertEqual(open.minY, top, accuracy: 1, "The tapped exercise moved")
                    }
                }
            }
    }
}
