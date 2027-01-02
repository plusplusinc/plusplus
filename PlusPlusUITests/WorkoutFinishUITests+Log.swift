import XCTest

/// The key's finish to Log, then the finished workout after a relaunch, run last within
/// `testFinishKeyKeepsTheWorkout`: launch opens the Workouts list, and Log lists the finished one.
/// Which launch the store finds
/// is `StoreLaunchTests`'; what Log reads from the store and how each row reads are the
/// package's (`StoreWorkoutSessionTests`, `WorkoutLogTextTests`);
/// this is what a relaunch brings back to Log, the system push and back of an opened
/// workout, the calendar's days read as words, and a row's swipe to Delete, which ends it on an
/// empty
/// Log.
@MainActor
extension WorkoutFinishUITests {
    /// When each beat comes is `AppSessionDrawerTripTests`', and Log's leaving the workout out
    /// until it comes in is `LogWeeksTests`'; this is the key's wire through the session to
    /// the drawer and Log, which only the running app composes.
    func keyFinishGoesToLog(named name: String, in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "Finish workout goes to Log, no dialog") { _ in
                // Twice, as a finger can: the second must not reach the drawer or Log.
                XCTAssertEqual(app.workoutKey.label, "Finish workout")
                XCTAssertTrue(app.workoutKey.settles(), "The key kept moving")
                app.workoutKey.doubleTap()
                XCTAssertFalse(app.buttons["Discard workout"].exists, "Finish workout asked first")
                XCTAssertTrue(app.drawerTitle.appears(within: 4), "The drawer never opened")
                XCTAssertTrue(app.drawerTitle.disappears(within: 4), "The drawer never closed")
                XCTAssertTrue(app.buttons["Menu"].exists, "Log shows no ++, as if pushed")
                // The first workout ever: Log's one row takes the empty line's place.
                let logged = app.buttons.matching(identifier: "log.workout").firstMatch
                XCTAssertTrue(logged.appears(), "The finished workout never came into Log")
                XCTAssertTrue(logged.label.hasPrefix(name), "Log's row reads \(logged.label)")
                XCTAssertFalse(app.buttons["log.goToWorkouts"].exists, "Go to Workouts stayed")
                XCTAssertFalse(app.endKey.exists, "End stayed after Finish workout")
            }
        // When the prompt shows, and that its × is for good, are `HealthOfferTests`'; its look and
        // the note's are `PromptRowSnapshotTests`'. This is Log drawing them from the session,
        // and the × and OK's wires to it.
        XCTContext
            .runActivity(named: "Log asks to sync to Apple Health; × leaves a note, OK ends it")
            { _ in
                let dismiss = app.buttons["Dismiss"]
                XCTAssertTrue(
                    dismiss.appears(),
                    "Log showed no Apple Health prompt after the finish",
                )
                XCTAssertTrue(dismiss.settles(), "The Apple Health prompt kept moving")
                dismiss.tap()
                let ok = app.buttons["OK"]
                XCTAssertTrue(ok.appears(), "The × left no note in the prompt's place")
                // At once, not after `settles()` or another check: the note ends itself 5.4 s
                // after it shows.
                ok.tap()
                XCTAssertTrue(ok.disappears(), "OK left the note on Log")
                XCTAssertTrue(dismiss.disappears(), "The × left the prompt on Log")
            }
    }

    func relaunchKeepsIt(named name: String, title: XCUIElement, in app: XCUIApplication) {
        XCTContext.runActivity(named: "The logged one was kept: launch opens Workouts") { _ in
            // Fails on a relaunch that doesn't list the workout on Workouts.
            app.relaunch(landingOn: app.listedWorkout(named: name))
            XCTAssertFalse(app.workoutTime.exists, "The finished workout came back running")
            XCTAssertFalse(title.exists, "Launch opened a workout, not the list")
        }
        XCTContext.runActivity(named: "Log lists it after the relaunch, and opens it") { _ in
            app.openDrawer(andTap: "Log")
            let logged = app.buttons.matching(identifier: "log.workout").firstMatch
            XCTAssertTrue(logged.appears(), "Log lists no finished workout")
            XCTAssertTrue(logged.label.hasPrefix(name), "Log's row reads \(logged.label)")
            // The month over the calendar reads as the days shown, in words.
            let range = app.staticTexts
                .matching(NSPredicate(format: "label MATCHES %@", #"\w+ \d+ to \w+ \d+.*"#))
            XCTAssertEqual(range.count, 1, "Log reads no range of days, or more than one")
            // Read before anything is opened from Log: coming back to it put the list right.
            XCTAssertTrue(logged.settles(), "Log kept moving")
            XCTAssertEqual(
                logged.frame.minX,
                range.firstMatch.frame.minX,
                accuracy: 1,
                "Log's row doesn't start where its month does",
            )
            logged.tap()
            let plank = app.descendants(matching: .any)["finished.exercise"].firstMatch
            XCTAssertTrue(plank.appears(), "The opened workout shows no exercise")
            fixesItsSet(of: plank, in: app)
            commentsOnIt(plank, in: app)
            turnsIntoTheWorkout(in: app)
            app.tapBack()
            XCTAssertTrue(logged.appears(), "Back did not return to Log")
            // Log slides back in under the popped workout.
            XCTAssertTrue(logged.settles(), "Log kept moving")
        }
        deleteFromLog(named: name, in: app)
        dialogFinishGoesToLog(named: name, in: app)
    }

    /// The day's menu turns the page into the workout where it is, and back turns it into the
    /// page again, by the bar's button, which the app draws there itself. Where each leads is
    /// `AppSessionFinishedTests`', and what the list ends as `FinishedListTests`'.
    private func turnsIntoTheWorkout(in app: XCUIApplication) {
        let day = app.buttons["finished.day"]
        XCTAssertTrue(day.settles(), "The day kept moving")
        app.viewWorkout(from: day)
        let start = app.buttons["Start"]
        XCTAssertTrue(start.appears(), "The day's menu brought no Start")
        XCTAssertTrue(app.buttons["workout.next"].appears(), "The page never became the workout")
        XCTAssertFalse(day.exists, "The page stayed over the workout")
        opensItsLog(day: day, start: start, in: app)
        app.tapBack()
        XCTAssertTrue(day.appears(), "Back did not return to what was done")
        XCTAssertTrue(start.disappears(), "Start stayed on what was done")
        XCTAssertTrue(app.buttons["workout.next"].disappears(), "The workout stayed under it")
        // The page in Log has the system's back button again once the turn is over.
        XCTAssertEqual(app.buttons["BackButton"].label(becoming: "Log"), "Log")
    }

    /// The system's submenu in the workout's own menu turns it into the log chosen, and back turns
    /// that into the workout. Which logs it lists, and where back leads, are
    /// `AppSessionLogsTests`'.
    private func opensItsLog(day: XCUIElement, start: XCUIElement, in app: XCUIApplication) {
        let next = app.buttons["workout.next"]
        XCTAssertTrue(next.settles(), "The workout's day kept moving")
        next.tap()
        let logs = app.buttons["Logs"].firstMatch
        XCTAssertTrue(logs.appears(), "The workout's menu has no Logs")
        XCTAssertTrue(logs.settles(), "The menu kept moving")
        logs.tap()
        // By its words, "Mon, Dec 28, 42 min": the system drops a submenu row's identifier.
        let log = app.buttons
            .matching(NSPredicate(format: "label MATCHES %@", "[A-Z][a-z]{2}, .+, .+"))
            .firstMatch
        XCTAssertTrue(log.appears(), "Logs lists no workout")
        XCTAssertTrue(log.settles(), "The submenu kept moving")
        log.tap()
        XCTAssertTrue(day.appears(), "The workout never became its log")
        XCTAssertTrue(start.disappears(), "Start stayed on the log")
        XCTAssertTrue(day.settles(), "The log kept moving")
        // The whole day opens its menu, its end too, where the workout has •••: there it once took
        // no taps on a log the workout had turned into.
        day.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.1)).tap()
        // Its only log is the one showing, so its menu has no Logs.
        let workout = app.workoutMenuRow
        XCTAssertTrue(workout.appears(), "The log's day opened no menu")
        XCTAssertTrue(workout.settles(), "The log's menu kept moving")
        XCTAssertFalse(logs.exists, "Logs lists the log showing")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertTrue(workout.disappears(), "The log's menu stayed open")
        XCTAssertTrue(day.settles(), "The log's menu did not close")
        app.tapBack()
        XCTAssertTrue(start.appears(), "Back did not return to the workout")
        XCTAssertTrue(day.disappears(), "The log stayed over the workout")
        XCTAssertTrue(next.settles(), "The workout kept moving")
    }

    /// In the opened workout, a tap on its exercise, of one set, opens a sheet that changes it:
    /// dropped by the ×, and kept by the checkmark. What a fix stores is
    /// `AppSessionFinishedTests`'.
    private func fixesItsSet(of exercise: XCUIElement, in app: XCUIApplication) {
        let before = exercise.label
        XCTAssertTrue(exercise.settles(), "The exercise kept moving")
        let more = app.buttons["Increase"].firstMatch
        func raise() {
            exercise.tap()
            XCTAssertTrue(more.appears(), "The exercise opened no numbers")
            XCTAssertTrue(more.settles(), "The numbers kept moving")
            more.tap()
        }
        raise()
        app.buttons["Close"].tap()
        let discard = app.buttons["Discard changes"]
        XCTAssertTrue(discard.appears(), "The × dropped the change without asking")
        XCTAssertTrue(discard.settles(), "The question kept moving")
        discard.tap()
        XCTAssertTrue(more.disappears(), "Discard changes left the sheet up")
        XCTAssertEqual(exercise.label, before, "The × kept the change")
        XCTAssertTrue(exercise.settles(), "The exercise kept moving")
        raise()
        confirmSheet(in: app)
        XCTAssertNotEqual(exercise.label, before, "The exercise reads as it did")
    }

    /// A comment sent from the finished workout's exercise, then swiped away, and another deleted
    /// from the menu it shows held. Both are on
    /// SwiftUI rows in a UIKit scroll view inside a sheet, which only the running app composes;
    /// what each stores is `AppSessionCommentTests`'.
    private func commentsOnIt(_ exercise: XCUIElement, in app: XCUIApplication) {
        XCTContext.runActivity(named: "In Log, a comment is sent and swiped away") { _ in
            XCTAssertTrue(exercise.settles(), "The exercise kept moving")
            exercise.tap()
            let card = app.buttons["Comments"]
            XCTAssertTrue(card.appears(), "The exercise's sheet shows no Comments")
            XCTAssertTrue(card.settles(), "The sheet kept moving")
            // Cues, Comments under it, and both above the set's numbers.
            let numbers = app.buttons["Increase"].firstMatch
            XCTAssertTrue(numbers.exists, "The sheet shows no numbers")
            let (cues, done) = (app.buttons["Cues"].frame, numbers.frame)
            XCTAssertLessThanOrEqual(cues.maxY, card.frame.minY, "Comments is not under Cues")
            XCTAssertLessThanOrEqual(card.frame.maxY, done.minY, "Comments is not above the set")
            card.tap()
            XCTAssertTrue(app.keyboards.element.appears(), "The keyboard stayed down")
            app.descendants(matching: .any)["comments.field"].typeText("Hips dropped")
            app.buttons["comments.send"].tap()
            let comment = app.staticTexts["Now, Hips dropped"]
            XCTAssertTrue(comment.appears(), "It isn't in the list")
            XCTAssertTrue(comment.settles(), "The comment kept moving")
            comment.fullSwipeLeft()
            XCTAssertTrue(comment.disappears(), "The swipe left the comment there")
            app.descendants(matching: .any)["comments.field"].typeText("Hips dropped")
            app.buttons["comments.send"].tap()
            XCTAssertTrue(comment.appears(), "The second isn't in the list")
            XCTAssertTrue(comment.settles(), "The second kept moving")
            comment.press(forDuration: 1)
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.appears(), "Held, the comment shows no Delete")
            XCTAssertTrue(delete.settles(), "The menu kept moving")
            delete.tap()
            XCTAssertTrue(comment.disappears(), "Delete left the comment there")
            app.navigationBars["Comments"].buttons["BackButton"].tap()
            XCTAssertEqual(card.value(becoming: "Add"), "Add")
            app.buttons["Close"].tap()
            XCTAssertTrue(card.disappears(), "Close left the sheet up")
        }
    }

    private func confirmSheet(in app: XCUIApplication) {
        let save = app.buttons["fittingSheet.save"]
        XCTAssertTrue(save.settles(), "The sheet kept moving")
        save.tap()
        XCTAssertTrue(save.disappears(), "The sheet stayed up")
    }

    /// The system's swipe actions and alert, composed on Log's scroll view, show only in the
    /// running app; what the delete stores and what the log reads after it are
    /// `AppSessionLogDeleteTests`' and `StoreDeleteTests`'.
    private func deleteFromLog(named name: String, in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A Log row's swipe asks first, and Delete takes it out") { _ in
                let logged = app.buttons.matching(identifier: "log.workout").firstMatch
                XCTAssertTrue(logged.appears(), "Log lists no finished workout")
                logged.swipeOpen()
                let delete = app.buttons["Delete"]
                XCTAssertTrue(delete.appears(), "A swipe did not open the row")
                delete.tap()
                let message = app.answerAlert(
                    "Delete workout \u{201C}\(name)\u{201D} from Log?",
                    with: "Delete",
                )
                // "Sat, Jan 2": which day is `WorkoutLogTextTests`'.
                XCTAssertNotNil(
                    message.wholeMatch(of: /\w{3}, \w{3} \d{1,2}/),
                    "The alert's line reads \(message), not a day",
                )
                XCTAssertTrue(logged.disappears(), "Delete left the row in Log")
                XCTAssertTrue(
                    app.buttons["log.goToWorkouts"].appears(),
                    "Log without its one workout shows no Go to Workouts",
                )
            }
    }

    /// Run last, on a launch into the workout under way with its one set logged
    /// (`-seedLiveWorkout 1`), so the dialog offers Finish at once. That a finish goes to Log by
    /// the drawer, from a workout pushed from the list too, and what interrupts it at each step,
    /// are `AppSessionDrawerTripTests`'; Log's Go to Workouts is `TitleWrappingUITests`'. This is
    /// the wire from the system dialog's Finish workout, which only the running app composes, to
    /// the same finish as the key's.
    func dialogFinishGoesToLog(named name: String, in app: XCUIApplication) {
        XCTContext.runActivity(named: "End's Finish goes to Log") { _ in
            app.launchSeeding(
                ["plank"],
                named: name,
                arguments: ["-seedSets", "1", "-seedLiveWorkout", "1"],
            )
            XCTAssertTrue(app.workoutKey.appears(), "The workout's key never came up")
            XCTAssertEqual(
                reading(app.workoutKey.label, becoming: "Finish workout", within: 5),
                "Finish workout",
                "The seeded set wasn't logged",
            )
            app.openEndDialog(withSetsLogged: true)
            let finish = app.buttons
                .matching(NSPredicate(
                    format: "label == %@ AND identifier != %@",
                    "Finish workout",
                    "liveWorkout.key",
                ))
                .firstMatch
            XCTAssertTrue(finish.settles(), "The dialog kept moving")
            finish.tap()
            XCTAssertTrue(app.drawerTitle.appears(within: 4), "The drawer never opened")
            XCTAssertTrue(app.drawerTitle.disappears(within: 4), "The drawer never closed")
            let logged = app.buttons.matching(identifier: "log.workout").firstMatch
            XCTAssertTrue(logged.appears(), "The finished workout never came into Log")
            XCTAssertTrue(logged.label.hasPrefix(name), "Log's row reads \(logged.label)")
            XCTAssertTrue(app.buttons["Menu"].exists, "Log shows no ++")
        }
    }
}
