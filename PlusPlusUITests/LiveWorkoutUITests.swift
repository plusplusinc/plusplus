import XCTest

/// A workout across real taps and relaunches: Start growing the first exercise into the
/// current one with the next in view, the heart rate opening its graph, tapping the key to log its
/// sets until the next exercise
/// is current, the key going back to it once scrolled away, pause and Continue's resume,
/// edits staying on, the time, the next set, and a note held through a relaunch while paused, a
/// measure switched at rest opening on "Start in", the drawer locked, Finish offered, and
/// Discard. Elapsed time, the time counted while the app was closed,
/// every saved field's round trip, the order of sets, the launch rule after Discard and Finish,
/// and the schema upgrade are unit-tested in the package, and `TitleWrappingUITests` relaunches a
/// running workout; this holds what only
/// the running app shows, with one relaunch, paused after the edits. Its own test, since it
/// launches with a workout's own setup.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class LiveWorkoutUITests: XCTestCase {
    @MainActor
    func testLiveWorkoutSurvivesRelaunch() throws {
        let app = XCUIApplication()
        // Long enough to scroll the current exercise, Pull-up once grown, out of view
        // past the list's end: with eight rows, the end came up before it had.
        let seeded = [
            "barbell-bench-press", "pull-up", "goblet-squat", "band-pull-apart",
            "balance-board-hold", "barbell-back-squat", "calf-raise", "step-up", "chin-up",
            "inverted-row", "ring-dip",
        ]
        let title = app.launchSeeding(seeded, arguments: [
            "-fallbackNames", "YES", "-heartRate", "124", "-seedHeartRate", "YES",
        ])
        // Added through the picker, and Start pressed straight after, as the row still enters.
        app.pickExercise("Biceps curl, Dumbbells", searching: "biceps")
        startShowsTheCurrentExercise(in: app)
        tapsLogSets(in: app)
        theWayBackScrollsToIt(in: app)
        pauseAndResume(in: app)
        aSetChangesAlone(in: app)
        let renamed = try editsStayOn(in: app, title: title)
        aNoteKeepsItsLines(in: app)
        anEditAtRestReachesThePhase(in: app)
        XCTContext.runActivity(named: "The drawer is locked") { _ in
            XCTAssertFalse(app.buttons["Menu"].exists, "++ shows in a workout")
            app.edgeSwipe()
            XCTAssertTrue(app.drawerTitle.staysAway(), "The edge swipe opened the drawer")
        }
        // What launch opens after Discard is `StoreWorkoutSessionTests`'.
        XCTContext
            .runActivity(named: "Finish is offered; Discard leaves the workout") { _ in
                app.discardWorkout(withSetsLogged: true)
                XCTAssertEqual(title.value as? String, renamed, "Discard opened another workout")
                XCTAssertFalse(app.endKey.exists)
                XCTAssertTrue(app.buttons["Menu"].exists, "No ++ after Discard")
                // The bar takes ••• back from the workout's time.
                XCTAssertTrue(
                    app.buttons["workout.more"].appears(),
                    "••• did not come back after the workout",
                )
            }
    }

    /// Start grows the first exercise to just under the bar, the next one in view under it, and
    /// puts the time key in the bar, with no End while it runs.
    @MainActor
    private func startShowsTheCurrentExercise(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Start grows the first exercise into the current one") { _ in
            let bar = app.navigationBars.firstMatch.frame.maxY
            app.buttons["Start"].tap()
            // Pressed as the last row added still enters, Start's room under the list once
            // scrolled the list into it, out of sight, and the scroll back undid the landing.
            // Whether the add's scroll to the list's end has landed by the press is a race with
            // the tap, so the first exercise may be under the bar as Start begins, until Start's
            // own scroll to the top: what never happens is every row going out of sight. Read
            // as the first row's bottom above the window's top, a landed scroll failed (run 438)
            // or passed by where the end happened to leave it, 2 pt below the top before the
            // floating +.
            XCTAssertFalse(
                reading(app.areRowsAllAbove(bar), until: { $0 }, within: 0.6),
                "Start scrolled every row out of sight",
            )
            XCTAssertTrue(app.workoutTime.appears(), "Start began no workout")
            XCTAssertEqual(app.workoutTime.label, "Pause")
            XCTAssertFalse(app.endKey.exists, "End shows while the workout runs")
            XCTAssertTrue(app.buttons["Start"].disappears(), "Start stayed in a workout")
            XCTAssertFalse(app.buttons["Menu"].exists, "++ stayed in a workout")
            let rows = app.exerciseRows
            let (current, next) = (rows.element(boundBy: 0), rows.element(boundBy: 1))
            XCTAssertTrue(
                current.label.hasPrefix("Barbell bench press, Set 1 of 3"),
                "The first exercise isn't the current one: \(current.label)",
            )
            let screen = app.windows.firstMatch.frame
            let laidOut = reading(next.frame.maxY <= screen.maxY, becoming: true, within: 3)
            XCTAssertTrue(laidOut, "The next exercise is not in view under the current one")
            XCTAssertGreaterThanOrEqual(
                current.frame.minY,
                app.navigationBars.firstMatch.frame.maxY - 1,
                "The current exercise is under the bar",
            )
            attach(named: "workout-started")
            current.swipeOpen()
            XCTAssertTrue(app.buttons["Remove"].staysAway(), "The current row swiped")
        }
    }

    /// Three taps on the key on Barbell bench press: one moves it to its second set, the third
    /// on to Pull-up, which lands under the bar, the key reading Log set throughout. Which set
    /// comes next, and the key's words, are `WorkoutLoggingTests`'; this is the tap's wire from
    /// the bar to the log and the row, and the landing after a move.
    @MainActor
    private func tapsLogSets(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A tap on the key logs a set, and the last one moves on") { _ in
                let rows = app.exerciseRows
                let bench = rows.element(boundBy: 0)
                theHeartRateOpensItsGraph(in: app, over: bench)
                XCTAssertTrue(
                    reading(
                        bench.label,
                        until: { $0.hasPrefix("Barbell bench press, Set 2 of 3") },
                        within: 3,
                    )
                    .hasPrefix("Barbell bench press, Set 2 of 3"),
                    "A tap logged nothing: \(bench.label)",
                )
                XCTAssertEqual(app.workoutKey.label, "Log set", "The key changed on a log")
                app.tapWorkoutKey(reading: "Log set")
                XCTAssertTrue(
                    reading(bench.label, until: { $0.contains("Set 3 of 3") }, within: 3)
                        .contains("Set 3 of 3"),
                    "The second tap logged nothing: \(bench.label)",
                )
                app.tapWorkoutKey(reading: "Log set")
                let pullUp = rows.element(boundBy: 1)
                XCTAssertTrue(
                    reading(pullUp.label, until: { $0.hasPrefix("Pull-up, Set 1 of 3") }, within: 3)
                        .hasPrefix("Pull-up, Set 1 of 3"),
                    "The last set did not move on to Pull-up: \(pullUp.label)",
                )
                let landed = app.navigationBars.firstMatch.frame.maxY
                    + XCUIApplication.currentLabelDrop
                let top = reading(pullUp.frame.minY, until: { abs($0 - landed) < 30 }, within: 3)
                XCTAssertLessThan(
                    abs(top - landed),
                    30,
                    "Pull-up did not land under the bar: \(top)",
                )
                attach(named: "workout-moved-on")
                // Pull-up's "Start in" shows no key (`WorkoutKey.waitsToStart`), but Log set,
                // leaving on the move, stays in the tree about 0.8 s after the tap, as the row
                // lands: read then, it passed for Pull-up's key, and the next read found none.
                XCTAssertTrue(
                    app.workoutKey.disappears(within: 3),
                    "The key stayed up through Pull-up's \"Start in\"",
                )
                XCTAssertTrue(
                    app.workoutKey.appears(within: XCUIApplication.startInWait),
                    "Pull-up's key never came up after its \"Start in\"",
                )
            }
    }

    /// Scrolled away from the current exercise, the key goes back to it, logging nothing, and
    /// reads Log set again, which then logs.
    @MainActor
    private func theWayBackScrollsToIt(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Scrolled away, the key goes back to the current one") { _ in
            let key = app.workoutKey
            let current = app.exerciseRows.element(boundBy: 1)
            let before = current.label
            let wayBack = "Go to current exercise, Pull-up"
            for _ in 0 ..< 3 where !key.label.hasPrefix(wayBack) {
                app.swipeUp()
                _ = reading(key.label, until: { $0.hasPrefix(wayBack) }, within: 1.5)
            }
            attach(named: "workout-scrolled-away")
            app.tapWorkoutKey(reading: wayBack)
            // Read once the scroll back has landed.
            let bar = app.navigationBars.firstMatch.frame.maxY
            XCTAssertGreaterThanOrEqual(
                reading(current.frame.minY, until: { $0 >= bar - 1 }, within: 2),
                bar - 1,
                "The way back left the current exercise under the bar",
            )
            XCTAssertEqual(current.label, before, "The way back logged a set")
            app.tapWorkoutKey(reading: "Log set")
            XCTAssertTrue(
                reading(current.label, until: { $0.hasPrefix("Pull-up, Set 2 of 3") }, within: 3)
                    .hasPrefix("Pull-up, Set 2 of 3"),
                "Back on Pull-up, a tap logged nothing: \(current.label)",
            )
        }
    }

    /// Paused, the time holds, the time key reads Resume, and the key at the bottom reads
    /// Continue workout, End beside it; Continue resumes it, logging nothing, the time carries on,
    /// and End goes.
    @MainActor
    private func pauseAndResume(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Pause holds the time; Continue carries on") { _ in
            let key = app.workoutTime
            let current = app.exerciseRows.element(boundBy: 1)
            let before = current.label
            key.tap()
            XCTAssertEqual(reading(key.label, becoming: "Resume", within: 2), "Resume")
            let held = key.seconds
            attach(named: "workout-paused")
            // Waited out in full when it holds. The time reads in whole seconds, so a second and
            // a half sees a tick if one comes.
            XCTAssertEqual(reading(key.seconds, until: { $0 != held }, within: 1.5), held)
            XCTAssertTrue(app.endKey.exists, "Paused, no End beside Continue")
            app.tapWorkoutKey(reading: "Continue workout")
            XCTAssertEqual(reading(key.label, becoming: "Pause", within: 2), "Pause")
            XCTAssertTrue(app.endKey.disappears(), "Continue left End up")
            // Returns at the first tick, so a longer window costs nothing when the time runs.
            XCTAssertGreaterThan(reading(key.seconds, until: { $0 > held }, within: 2.5), held)
            // Waited out in full when nothing was logged, after the tick's wait above.
            XCTAssertEqual(
                reading(current.label, until: { $0 != before }, within: 1),
                before,
                "Continue logged a set",
            )
        }
    }

    /// An add, a delete, and a rename each change the workout in progress, and, paused, it
    /// comes back through a relaunch with them and its time held. Returns the new name.
    @MainActor
    private func editsStayOn(in app: XCUIApplication, title: XCUIElement) throws -> String {
        try XCTContext
            .runActivity(named: "Edits stay on, and paused, a relaunch keeps the time") { _ in
                app.addExercise("Push-up", searching: "pushup")
                // The add scrolls the list to its end: the new row, the last, is on screen, where
                // it takes a tap once landed, and the key leads back to the current exercise.
                let added = app.exerciseRows.element(boundBy: 12)
                XCTAssertTrue(
                    reading(added.isHittable, becoming: true, within: 3),
                    "The added row is not on screen: \(added.frame)",
                )
                let wayBack = "Go to current exercise"
                let role = reading(
                    app.workoutKey.label, until: { $0.hasPrefix(wayBack) }, within: 2,
                )
                XCTAssertTrue(role.hasPrefix(wayBack), "The add left the key reading \(role)")
                // Near the end, where the add left the list: rows near its top are under the bar.
                app.exerciseRows.element(boundBy: 10).fullSwipeLeft()
                XCTAssertEqual(app.exerciseCount(becoming: 12), 12, "The swipe deleted nothing")
                moveARow(in: app)
                let name = try XCTUnwrap(title.value as? String)
                app.scrollToTop(titled: name)
                let keyboard = app.keyboards.element
                try title.tapToEditAtEnd(keyboard: keyboard)
                title.typeText(" day\n")
                let renamed = name + " day"
                XCTAssertEqual(title.value(becoming: renamed), renamed)
                XCTAssertTrue(keyboard.disappears())
                let key = app.workoutTime
                key.tap()
                XCTAssertEqual(reading(key.label, becoming: "Resume", within: 2), "Resume")
                let held = key.seconds
                relaunchThroughFailedOpens(in: app)
                XCTAssertTrue(key.appears(), "The workout did not come back")
                XCTAssertEqual(key.label, "Resume")
                XCTAssertEqual(key.seconds, held)
                key.tap()
                XCTAssertEqual(reading(key.label, becoming: "Pause", within: 2), "Pause")
                XCTAssertEqual(title.value as? String, renamed)
                XCTAssertTrue(
                    app.exerciseRows.element(boundBy: 1).label
                        .hasPrefix("Pull-up, Set 2 of 3, 5 reps"),
                    "The relaunch did not come back on Pull-up's second set, stepped to 5",
                )
                XCTAssertEqual(app.workoutKey.label, "Log set", "The key after a relaunch")
                XCTAssertEqual(app.exerciseNames, [
                    "Barbell bench press", "Pull-up", "Goblet squat", "Band pull-apart",
                    "Balance board hold", "Barbell back squat", "Calf raise", "Step-up",
                    "Inverted row", "Chin-up", "Biceps curl", "Push-up",
                ])
                // The note came back, and a tap on it opens its sheet, writing it.
                app.buttons["Note, Seat on 4"].tap()
                let note = app.textViews["Note"]
                XCTAssertTrue(app.keyboards.element.appears(), "A tap on the note wrote nothing")
                XCTAssertTrue(note.value(forKey: "hasKeyboardFocus") as? Bool == true)
                XCTAssertEqual(note.value as? String, "Seat on 4")
                // Unchanged, the × closes it without asking.
                app.buttons["noteSheet.discard"].tap()
                XCTAssertTrue(note.disappears(), "The × left the note's sheet up")
                app.buttons["Close"].tap()
                XCTAssertTrue(
                    app.buttons["Reps"].disappears(),
                    "Close left the exercise's sheet up",
                )
                return renamed
            }
    }

    /// Holding a row below the current exercise and dragging it past the next one moves it,
    /// as it does outside a workout.
    @MainActor
    private func moveARow(in app: XCUIApplication) {
        let rows = app.exerciseRows
        let (moved, below) = (rows.element(boundBy: 8), rows.element(boundBy: 9))
        for _ in 0 ..< 3 where !(moved.isHittable && below.isHittable) {
            app.swipeUp()
        }
        var expected = app.exerciseNames
        let height = below.frame.minY - moved.frame.minY
        // Past the halfway point of the row below it.
        moved.center.holdAndDrag(to: moved.center.down(1.2 * height))
        expected.swapAt(8, 9)
        XCTAssertEqual(
            reading(app.exerciseNames, becoming: expected, within: 2),
            expected,
            "The drag moved nothing in a workout",
        )
    }
}

@MainActor
extension XCUIApplication {
    /// Whether every exercise row is above `bar`'s bottom, out of sight, from one snapshot.
    func areRowsAllAbove(_ bar: CGFloat) -> Bool {
        let rows = exerciseRowSnapshots
        return !rows.isEmpty && rows.allSatisfy { $0.frame.maxY <= bar }
    }
}

@MainActor
extension XCUIElement {
    /// The time key's, a rest countdown's, or Skip rest's value, "1 minute, 5 seconds" or
    /// "1 minute left", in seconds.
    var seconds: Int {
        let spoken = value as? String ?? ""
        return spoken.split(separator: ", ").reduce(0) { total, part in
            // The unit is the second word: the last is "left" on Skip rest.
            let words = part.split(separator: " ")
            guard let count = words.first.flatMap({ Int($0) }), words.count > 1 else {
                return total
            }
            let unit = words[1]
            let scale = unit.hasPrefix("hour") ? 3600 : unit.hasPrefix("minute") ? 60 : 1
            return total + count * scale
        }
    }
}
