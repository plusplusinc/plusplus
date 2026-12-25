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
                app.tapWorkoutKey(reading: "Finish workout")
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

    /// The one exercise, done as planned, asks for more next time in its sheet, and its card says
    /// so.
    /// What that stores is `AppSessionFinishedScreenTests`'.
    private func setsNextTime(in app: XCUIApplication) {
        // The workout's own row of the same name goes before Done comes.
        XCTAssertTrue(
            app.buttons["Done"].appears(within: 4),
            "The screen after the workout never came",
        )
        let plank = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Plank"))
            .firstMatch
        XCTAssertTrue(plank.appears(), "Its exercise isn't there")
        XCTAssertTrue(plank.settles(), "Its exercise kept moving")
        XCTAssertFalse(plank.label.contains("Next time"), "It reads \(plank.label)")
        plank.tap()
        let time = app.buttons["Time"]
        XCTAssertTrue(time.appears(), "Done as planned, it has no next time to set")
        XCTAssertTrue(time.settles(), "Next time's numbers kept moving")
        time.tap()
        let more = app.buttons["Increase"].firstMatch
        XCTAssertTrue(more.appears(), "The number opened no stepper")
        XCTAssertTrue(more.settles(), "The stepper kept moving")
        more.tap()
        closeSheet(in: app)
        XCTAssertTrue(plank.label.contains("Next time"), "It reads \(plank.label)")
    }

    /// The "++" and the rest after it, then the screen after a workout, with no tap; Done leaves
    /// it by the drawer. What the screen shows and stores are `FinishedWorkoutTests`' and
    /// `AppSessionFinishedScreenTests`'.
    private func leaveFinishedScreen(named name: String, in app: XCUIApplication) {
        let done = app.buttons["Done"]
        XCTAssertTrue(done.appears(within: 4), "The screen after the workout never came")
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
            // A row is one element, read as its sentence, which starts with its name.
            let plank = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", "Plank"))
                .firstMatch
            XCTAssertTrue(plank.appears(), "The opened workout shows no Plank")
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

    /// In the opened workout, its exercise's sheet reads its sets, and Edit there changes one, kept
    /// as it is made. What a fix stores is `AppSessionFinishedScreenTests`'.
    private func fixesItsSet(of exercise: XCUIElement, in app: XCUIApplication) {
        let before = exercise.label
        exercise.tap()
        let edit = app.buttons["Edit"]
        XCTAssertTrue(edit.appears(), "Tapping the exercise shows no sheet")
        XCTAssertTrue(edit.settles(), "The sheet kept moving")
        let set = app.staticTexts
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Set 1, "))
            .firstMatch
        XCTAssertTrue(set.exists, "The sheet reads no set")
        let done = set.label
        XCTAssertFalse(app.staticTexts["Next time"].exists, "Log offers a next time")
        edit.tap()
        let more = app.buttons["Increase"].firstMatch
        XCTAssertTrue(more.appears(), "Edit shows no numbers")
        XCTAssertTrue(more.settles(), "The numbers kept moving")
        more.tap()
        let back = app.buttons["Done"]
        XCTAssertTrue(back.exists, "Editing has no way back")
        back.tap()
        XCTAssertTrue(set.appears(), "Done did not go back to the sets")
        XCTAssertNotEqual(set.label, done, "The set reads as it did")
        closeSheet(in: app)
        XCTAssertNotEqual(exercise.label, before, "The exercise reads as it did")
    }

    private func closeSheet(in app: XCUIApplication) {
        let close = app.buttons["Close"]
        XCTAssertTrue(close.settles(), "The sheet kept moving")
        close.tap()
        XCTAssertTrue(close.disappears(), "The sheet stayed up")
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
