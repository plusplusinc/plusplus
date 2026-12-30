import XCTest

/// The routine on screen, in the drawings' week (`-seedRoutine`): Push, Pull, and Legs on
/// Monday, Tuesday, Thursday, Friday, and Saturday, with today set by `-today`. What is up on
/// each day is `SubroutineTests`', and launch's choice among workouts `StoreRoutineTests`'; this
/// checks that launch lands on it with its line, and that Routine shows the same; and that a
/// row's hold, swipe, and tap each reach only their own action, back and Create workout's push
/// coming back to Routine. What the order keeps through them is `AppSessionRoutineTests`'.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class RoutineUITests: XCTestCase {
    @MainActor
    func launch(on day: String, done: String? = nil, more: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
            "-appearance", "dark", "-resetStore", "YES", "-noUIKitAnimations", "YES",
            "-seedRoutine", "YES", "-today", day,
        ] + (done.map { ["-seedRoutineDone", $0] } ?? []) + more
        app.launch()
        XCTAssertTrue(app.workoutTitle.appears(within: 10), "No title after launch")
        return app
    }

    /// Thursday, with Monday's Push done and Tuesday's Pull missed: launch opens Pull with its
    /// line, and Routine says the same, Pull on top and green, Push, done last, at the bottom.
    @MainActor
    func testLaunchAfterAMiss() {
        let app = launch(on: "2026-11-26", done: "Push@2026-11-23")
        XCTAssertEqual(app.workoutTitle.value(becoming: "Pull"), "Pull")
        let line = app.buttons["workout.next"]
        XCTAssertTrue(line.appears(), "No line under the workout up")
        XCTAssertTrue(line.label.hasPrefix("Up next, since Tuesday, 6\u{A0}AM, "), line.label)
        attach(named: "launch-missed")
        app.openDrawer(andTap: "Routine")
        let pull = app.buttons["1, Pull"]
        XCTAssertTrue(pull.appears(), "Pull isn't on top")
        XCTAssertTrue(
            (pull.value as? String)?.hasPrefix("Up next, since Tuesday, ") == true,
            "Pull isn't up",
        )
        XCTAssertTrue(app.buttons["3, Push"].exists, "Push, done last, isn't at the bottom")
        XCTAssertTrue(app.buttons["Thursday"].exists, "No day toggles")
        XCTAssertTrue(app.buttons["Thursday"].isSelected, "Thursday isn't on")
        XCTAssertFalse(app.buttons["Wednesday"].isSelected, "Wednesday is on")
        attach(named: "routine")
        XCTContext.runActivity(named: "Held and dragged onto Pull, Legs is on top and up") { _ in
            app.buttons["2, Legs"].press(forDuration: 0.8, thenDragTo: pull)
            // Legs, Pull, Push, as dropped: the top row is next, up since the same Tuesday.
            let legs = app.buttons["1, Legs"]
            XCTAssertTrue(legs.appears(within: 3), "Legs isn't on top")
            XCTAssertTrue(
                (legs.value as? String)?.hasPrefix("Up next, since Tuesday, ") == true,
                "Legs isn't up",
            )
            XCTAssertTrue(app.buttons["2, Pull"].exists, "Pull isn't second as dropped")
            XCTAssertFalse(app.buttons["BackButton"].exists, "The hold opened Legs as it let go")
        }
        XCTContext.runActivity(named: "Swiped, Push shows Remove and opens nothing") { _ in
            app.buttons["3, Push"].swipeOpen()
            XCTAssertTrue(app.buttons["Remove"].appears(), "The swipe showed no Remove")
            XCTAssertFalse(app.buttons["BackButton"].exists, "The swipe opened Push")
            app.staticTexts["Routine"].firstMatch.tap()
            XCTAssertTrue(app.buttons["Remove"].disappears(), "Remove stayed out")
        }
        XCTContext.runActivity(named: "Tapped, Pull opens, and back returns to Routine") { _ in
            app.buttons["2, Pull"].tap()
            XCTAssertEqual(app.workoutTitle.value(becoming: "Pull"), "Pull")
            app.tapBack()
            XCTAssertTrue(app.buttons["2, Pull"].appears(), "Back didn't return to Routine")
        }
        XCTContext.runActivity(named: "Create workout opens one; left empty, it isn't kept") { _ in
            app.buttons["routine.add"].tap()
            app.buttons["routine.create"].tap()
            XCTAssertTrue(app.buttons["BackButton"].appears(), "Create workout opened nothing")
            XCTAssertEqual(app.workoutTitle.value(becoming: "New workout"), "New workout")
            app.tapBack()
            XCTAssertTrue(app.buttons["2, Pull"].appears(), "Back didn't return to Routine")
            let rows = app.buttons.matching(identifier: "routine.row")
            XCTAssertEqual(rows.count, 3, "The empty workout stayed in the order")
        }
        removeAndAdd(in: app)
        setTime(in: app)
        XCTContext.runActivity(named: "Shuffle and the time stay as set after a relaunch") { _ in
            shuffleSurvivesRelaunch(app)
            XCTAssertEqual(app.buttons["routine.time"].value as? String, Self.timesSet)
        }
        shuffleHoldMovesNothing(in: app)
        delete(in: app)
    }

    /// Shuffle's tap reaches the plan, and the plan's Shuffle the store. What it draws is
    /// `RoutineShuffleTests`', and every stored field's round trip `StoreRoutineTests`'.
    @MainActor
    private func shuffleSurvivesRelaunch(_ app: XCUIApplication) {
        let shuffle = app.switches["routine.shuffle"]
        XCTAssertEqual(shuffle.value as? String, "0", "Shuffle starts on")
        shuffle.switches.firstMatch.tap()
        XCTAssertEqual(shuffle.value(becoming: "1"), "1", "The tap didn't turn Shuffle on")
        app.relaunch()
        app.openDrawer(andTap: "Routine")
        XCTAssertTrue(shuffle.appears(), "No Shuffle on Routine after the relaunch")
        XCTAssertEqual(shuffle.value as? String, "1", "Shuffle wasn't kept")
    }

    /// Thursday, with Pull done on Wednesday's rest day: launch opens Legs, up today at the
    /// time Routine has for the day; once started, its line gives way to the sets done.
    @MainActor
    func testLaunchOnTime() {
        let app = launch(
            on: "2026-11-26",
            done: "Push@2026-11-23,Pull@2026-11-25",
            more: ["-seedRoutineTimes", "1080"],
        )
        XCTAssertEqual(app.workoutTitle.value(becoming: "Legs"), "Legs")
        let line = app.buttons["workout.next"]
        XCTAssertTrue(line.appears(), "No line under the workout up")
        // The space before PM is one that never wraps.
        XCTAssertTrue(
            line.label.hasPrefix("Up today, 6\u{A0}PM, "),
            "The line reads \(line.label)",
        )
        app.buttons["Start"].tap()
        XCTAssertTrue(line.disappears(within: 3), "The line stayed through Start")
        let sets = app.staticTexts["liveWorkout.setsDone"]
        XCTAssertTrue(sets.appears(within: 3), "No sets done in the line's place")
        XCTAssertTrue(sets.label.hasPrefix("0 of "), "The sets done read \(sets.label)")
    }

    /// Legs, done today, says when it is next in Workouts and on its own screen, and only on
    /// Routine that it is done: each screen picks its words, so only the running app shows it.
    @MainActor
    func testDoneToday() {
        let app = launch(
            on: "2026-11-26",
            done: "Push@2026-11-23,Pull@2026-11-24,Legs@2026-11-26",
        )
        app.openDrawer(andTap: "Workouts")
        let row = app.listedWorkout(named: "Legs")
        XCTAssertTrue(row.appears(), "Legs isn't in Workouts")
        let listed = row.value as? String
        XCTAssertTrue(listed?.contains("Up Monday") == true, "The row reads \(listed ?? "")")
        row.tap()
        let line = app.buttons["workout.next"]
        XCTAssertTrue(line.appears(), "No line under Legs")
        XCTAssertTrue(line.label.hasPrefix("Up Monday, 6\u{A0}AM, "), line.label)
        app.tapBack()
        app.openDrawer(andTap: "Routine")
        let legs = app.buttons["3, Legs"]
        XCTAssertTrue(legs.appears(within: 5), "Legs, done last, isn't at the bottom")
        let value = legs.value as? String
        XCTAssertTrue(value?.hasPrefix("Done today") == true, "Routine reads \(value ?? "")")
    }

    /// The line's menu, the system's, reached only in the running app: on Core, saved last and
    /// in no routine, opened from Workouts over Legs, which is due and so is what launch opens,
    /// "Not scheduled" offers Add to routine, which stays on Core, its line turning to the day it
    /// now comes up, with Core last on Routine; on Legs, opened from Workouts and up today, it
    /// offers Routine, which lands on Routine by way of the drawer. Where the add goes and
    /// what Routine takes is `AppSessionRoutineTests`'.
    @MainActor
    func testLineMenus() {
        let app = launch(
            on: "2026-11-26",
            done: "Push@2026-11-23,Pull@2026-11-25",
            more: ["-seedExercises", "push-up", "-seedName", "Core"],
        )
        // Legs is due today, Thursday, so it wins the launch over Core, saved last.
        XCTAssertEqual(app.workoutTitle.value(becoming: "Legs"), "Legs")
        app.openDrawer(andTap: "Workouts")
        app.listedWorkout(named: "Core").tap()
        XCTAssertEqual(app.workoutTitle.value(becoming: "Core"), "Core")
        let line = app.buttons["workout.next"]
        XCTAssertTrue(line.appears(), "No line under Core")
        XCTAssertEqual(line.label, "Not scheduled, 5 minutes")
        XCTContext.runActivity(named: "Add to routine puts Core last and stays on Core") { _ in
            line.tap()
            let add = app.buttons["Add to routine"]
            XCTAssertTrue(add.appears(), "The line opened no Add to routine")
            add.tap()
            // Legs is up today, Thursday; Push, Pull, then Core follow on the training days.
            let monday = "Up Monday, 6\u{A0}AM, 5 minutes"
            XCTAssertEqual(line.label(becoming: monday), monday)
            XCTAssertEqual(app.workoutTitle.value as? String, "Core", "The add left Core")
            // The key follows the line: Core is a later day's now.
            XCTAssertTrue(
                app.buttons["Start early. Scheduled in 4 days."].appears(),
                "The key still reads Start",
            )
            // Pushed on Workouts, Core has back in ++'s place.
            app.tapBack()
            app.openDrawer(andTap: "Routine")
            XCTAssertTrue(app.buttons["4, Core"].appears(within: 5), "Core isn't last on Routine")
        }
        XCTContext.runActivity(named: "Routine in the menu on Legs shows Routine") { _ in
            app.openDrawer(andTap: "Workouts")
            app.listedWorkout(named: "Legs").tap()
            XCTAssertEqual(app.workoutTitle.value(becoming: "Legs"), "Legs")
            let today = "Up today, 6\u{A0}AM, 25 minutes"
            XCTAssertEqual(line.label(becoming: today), today)
            line.tap()
            let routine = app.buttons["Routine"]
            XCTAssertTrue(routine.appears(), "The line's menu has no Routine")
            routine.tap()
            XCTAssertTrue(
                app.buttons["1, Legs"].appears(within: 5),
                "The menu's Routine stayed on Legs",
            )
        }
    }
}
