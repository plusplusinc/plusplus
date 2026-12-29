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
            .runActivity(named: "Finish workout, then Done, goes to Log, no dialog") { _ in
                // Twice, as a finger can: the second must not go on past the finished workout.
                XCTAssertEqual(app.workoutKey.label, "Finish workout")
                XCTAssertTrue(app.workoutKey.settles(), "The key kept moving")
                app.workoutKey.doubleTap()
                XCTAssertFalse(app.buttons["Discard workout"].exists, "Finish workout asked first")
                setsNextTime(in: app)
                leaveFinishedScreen(named: name, in: app)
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

    /// The one exercise is open, and its next time's number opens a sheet that raises it. What
    /// that stores is `AppSessionFinishedScreenTests`'.
    private func setsNextTime(in app: XCUIApplication) {
        XCTAssertTrue(
            app.buttons["Done"].appears(within: 4),
            "The key never turned into Done",
        )
        let time = app.buttons["next.figure.0"]
        XCTAssertTrue(time.appears(), "Its exercise isn't open on its next time")
        XCTAssertTrue(time.settles(), "Next time's numbers kept moving")
        let before = time.value as? String
        // On the number, left of its chevrons.
        time.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.3)).tap()
        let more = app.buttons["Increase"].firstMatch
        XCTAssertTrue(more.appears(), "The number opened no stepper")
        XCTAssertTrue(more.settles(), "The stepper kept moving")
        more.tap()
        XCTAssertEqual(time.value as? String, before, "It changed before the checkmark")
        confirmSheet(in: app)
        XCTAssertNotEqual(time.value as? String, before, "Next time reads as it did")
    }

    /// The "++" and the rest after it, then the workout finished where it is, with no tap; Done
    /// leaves it by the drawer. What the screen shows and stores are `FinishedWorkoutTests`' and
    /// `AppSessionFinishedScreenTests`'.
    private func leaveFinishedScreen(named name: String, in app: XCUIApplication) {
        let done = app.buttons["Done"]
        XCTAssertTrue(done.appears(within: 4), "The key never turned into Done")
        XCTAssertTrue(app.staticTexts[name].exists, "It doesn't name the workout")
        XCTAssertFalse(app.buttons["Menu"].exists, "It shows ++, which Done alone should replace")
        XCTAssertTrue(done.settles(), "Done kept moving")
        done.tap()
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
            logged.tap()
            let plank = app.descendants(matching: .any)["finished.exercise"].firstMatch
            XCTAssertTrue(plank.appears(), "The opened workout shows no exercise")
            fixesItsSet(of: plank, in: app)
            app.tapBack()
            XCTAssertTrue(logged.appears(), "Back did not return to Log")
            // The month over the calendar reads as the days shown, in words.
            let range = app.staticTexts
                .matching(NSPredicate(format: "label MATCHES %@", #"\w+ \d+ to \w+ \d+.*"#))
            XCTAssertEqual(range.count, 1, "Log reads no range of days, or more than one")
            // Log slides back in under the popped workout.
            XCTAssertTrue(logged.settles(), "Log kept moving")
        }
        deleteFromLog(named: name, in: app)
        dialogFinishGoesToLog(named: name, in: app)
    }

    /// In the opened workout, a tap on its exercise's set opens a sheet that changes it: thrown
    /// away by the ×, once "Discard Changes" confirms it, and kept by the checkmark. What a fix
    /// stores is `AppSessionFinishedScreenTests`'.
    private func fixesItsSet(of exercise: XCUIElement, in app: XCUIApplication) {
        let before = exercise.label
        XCTAssertFalse(app.buttons["next.figure.0"].exists, "Log offers a next time")
        let set = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Set 1, "))
            .firstMatch
        XCTAssertTrue(set.appears(), "The open exercise shows no set")
        XCTAssertTrue(set.settles(), "The set kept moving")
        let more = app.buttons["Increase"].firstMatch
        func raise() {
            set.tap()
            XCTAssertTrue(more.appears(), "The set opened no numbers")
            XCTAssertTrue(more.settles(), "The numbers kept moving")
            more.tap()
        }
        raise()
        app.buttons["fittingSheet.close"].tap()
        let discard = app.buttons["Discard Changes"]
        XCTAssertTrue(discard.appears(), "The × threw a change away unasked")
        discard.tap()
        XCTAssertTrue(more.disappears(), "Discard Changes left the sheet up")
        XCTAssertEqual(exercise.label, before, "A change thrown away was kept")
        XCTAssertTrue(set.settles(), "The set kept moving")
        raise()
        confirmSheet(in: app)
        XCTAssertNotEqual(exercise.label, before, "The exercise reads as it did")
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
                let message = app.answerAlert("Delete from Log?", with: "Delete")
                XCTAssertTrue(message.hasPrefix("\(name), "), "The alert's line reads \(message)")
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
        XCTContext.runActivity(named: "End's Finish, then Done, goes to Log") { _ in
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
            leaveFinishedScreen(named: name, in: app)
            XCTAssertTrue(app.drawerTitle.appears(within: 4), "The drawer never opened")
            XCTAssertTrue(app.drawerTitle.disappears(within: 4), "The drawer never closed")
            let logged = app.buttons.matching(identifier: "log.workout").firstMatch
            XCTAssertTrue(logged.appears(), "The finished workout never came into Log")
            XCTAssertTrue(logged.label.hasPrefix(name), "Log's row reads \(logged.label)")
            XCTAssertTrue(app.buttons["Menu"].exists, "Log shows no ++")
        }
    }
}
