import XCTest

/// The key's finish to Log, then the finished workout after a relaunch, run last within
/// `testFinishKeyKeepsTheWorkout`: launch opens the Workouts list, and Log lists the finished one.
/// Which launch the store finds
/// is `StoreLaunchTests`'; what Log reads from the store and how each row reads are the
/// package's (`StoreWorkoutSessionTests`, `WorkoutLogTextTests`);
/// this is what a relaunch brings back to Log, the system push and back of an opened
/// workout, the segmented control's wire from each tab to what it shows, and a row's swipe to
/// Delete, which ends it on an empty History.
@MainActor
extension WorkoutFinishUITests {
    /// When each beat comes is `AppSessionDrawerTripTests`', and Log's leaving the workout out
    /// until it comes in is `LogPeriodTests`'; this is the key's wire through the session to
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
                let tabs = app.segmentedControls.firstMatch.buttons
                XCTAssertTrue(tabs["History"].isSelected, "Log is not on History")
                XCTAssertTrue(app.buttons["Menu"].exists, "Log shows no ++, as if pushed")
                // The first workout ever: History's one row takes the empty line's place.
                let logged = app.buttons.matching(identifier: "log.workout").firstMatch
                XCTAssertTrue(logged.appears(), "The finished workout never came into History")
                XCTAssertTrue(logged.label.hasPrefix(name), "History's row reads \(logged.label)")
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

    /// The one exercise, done as planned, asks for more next time, and its row says so once shut.
    /// What that stores is `AppSessionFinishedScreenTests`'.
    private func setsNextTime(in app: XCUIApplication) {
        let plank = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Plank"))
            .firstMatch
        XCTAssertTrue(plank.appears(within: 4), "The screen after the workout never came")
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
        plank.tap()
        XCTAssertTrue(more.disappears(), "A second tap left the exercise open")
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
            XCTAssertTrue(logged.appears(), "Back did not return to History")
        }
        // The system's segmented control is composed in the app, and only there does a tab
        // reach what the store holds: `WorkoutDiffTests` and `WorkoutBalanceTests` hold what each
        // tab works out, `LogSnapshotTests` how its rows look, and `LogPeriodTests` the period.
        XCTContext
            .runActivity(named: "History, Diff, Balance: each tab shows the one workout") { _ in
                let tabs = app.segmentedControls.firstMatch.buttons
                XCTAssertEqual(
                    tabs.allElementsBoundByIndex.map(\.label),
                    ["History", "Diff", "Balance"],
                )
                XCTAssertTrue(tabs["History"].isSelected, "Log is not on History")
                // The period shows once, in the bar, read as words.
                let period = app.navigationBars.staticTexts
                    .matching(NSPredicate(format: "label CONTAINS %@", " to "))
                XCTAssertEqual(period.count, 1, "The bar reads no period, or more than one")
                // Log slides back in under the popped workout.
                XCTAssertTrue(tabs["Diff"].settles(), "Diff kept moving")
                tabs["Diff"].tap()
                // One workout is no change yet: Diff is its one line.
                let line = app
                    .staticTexts["An exercise shows here once it has been done in two workouts."]
                XCTAssertTrue(line.appears(), "Diff shows no line about two workouts")
                XCTAssertFalse(
                    app.buttons["log.workout"].exists,
                    "Diff still lists History's workouts",
                )
                tabs["Balance"].tap()
                // The plank's one set is the only one: Core has it, the other five have none.
                let groups = app.descendants(matching: .any)
                    .matching(NSPredicate(
                        format: "label ENDSWITH %@ OR label ENDSWITH %@",
                        " sets",
                        " set",
                    ))
                XCTAssertTrue(groups["Core, 1 set"].appears(), "Balance counts no set for Core")
                XCTAssertEqual(groups.count, 6, "Balance shows \(groups.count) muscle groups")
                XCTAssertFalse(line.exists, "Balance still shows Diff's line")
            }
        deleteFromHistory(named: name, in: app)
        dialogFinishGoesToLog(named: name, in: app)
    }

    /// In the opened workout, its exercise opens in place on its sets, and a set on its numbers,
    /// which change it there; a second tap shuts it. What a fix stores is
    /// `AppSessionFinishedScreenTests`', and how the page moves, `HeartRateLinkTests`'.
    private func fixesItsSet(of exercise: XCUIElement, in app: XCUIApplication) {
        XCTAssertEqual(exercise.value as? String, "Collapsed")
        exercise.tap()
        let set = app.buttons
            .matching(NSPredicate(format: "label BEGINSWITH %@", "Set 1"))
            .firstMatch
        XCTAssertTrue(set.appears(), "Tapping the exercise shows no sets")
        XCTAssertTrue(set.settles(), "The set kept moving")
        XCTAssertEqual(exercise.value as? String, "Expanded")
        let before = set.label
        set.tap()
        let more = app.buttons["Increase"].firstMatch
        XCTAssertTrue(more.appears(), "The set opened no numbers")
        XCTAssertTrue(more.settles(), "The numbers kept moving")
        more.tap()
        XCTAssertNotEqual(set.label, before, "The set reads as it did")
        XCTAssertFalse(app.staticTexts["Next time"].exists, "Log offers a next time")
        exercise.tap()
        XCTAssertTrue(set.disappears(), "A second tap left the exercise open")
    }

    /// The system's swipe actions and alert, composed on History's scroll view, show only in the
    /// running app; what the delete stores and what the log reads after it are
    /// `AppSessionLogDeleteTests`' and `StoreDeleteTests`'.
    private func deleteFromHistory(named name: String, in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A History row's swipe asks first, and Delete takes it out") { _ in
                app.segmentedControls.firstMatch.buttons["History"].tap()
                let logged = app.buttons.matching(identifier: "log.workout").firstMatch
                XCTAssertTrue(logged.appears(), "History lists no finished workout")
                logged.swipeOpen()
                let delete = app.buttons["Delete"]
                XCTAssertTrue(delete.appears(), "A swipe did not open the row")
                delete.tap()
                let message = app.answerAlert("Delete from Log?", with: "Delete")
                XCTAssertTrue(message.hasPrefix("\(name), "), "The alert's line reads \(message)")
                XCTAssertTrue(logged.disappears(), "Delete left the row in History")
                XCTAssertTrue(
                    app.buttons["log.goToWorkouts"].appears(),
                    "History without its one workout shows no Go to Workouts",
                )
            }
    }

    /// Run last, on a launch into the workout under way with its one set logged
    /// (`-seedWorkout 1`), so the dialog offers Finish at once. That a finish goes to Log by the
    /// drawer, from a workout pushed from the list too, and what interrupts it at each step, are
    /// `AppSessionDrawerTripTests`'; Log's Go to Workouts is
    /// `TitleWrappingUITests`'. This is the wire from the system dialog's Finish workout, which
    /// only the running app composes, to the same finish as the key's.
    func dialogFinishGoesToLog(named name: String, in app: XCUIApplication) {
        XCTContext.runActivity(named: "End's Finish, then Done, goes to Log") { _ in
            app.launchSeeding(
                ["plank"],
                named: name,
                arguments: ["-seedSets", "1", "-seedWorkout", "1"],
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
                    "workout.key",
                ))
                .firstMatch
            XCTAssertTrue(finish.settles(), "The dialog kept moving")
            finish.tap()
            leaveFinishedScreen(named: name, in: app)
            XCTAssertTrue(app.drawerTitle.appears(within: 4), "The drawer never opened")
            XCTAssertTrue(app.drawerTitle.disappears(within: 4), "The drawer never closed")
            let logged = app.buttons.matching(identifier: "log.workout").firstMatch
            XCTAssertTrue(logged.appears(), "The finished workout never came into History")
            XCTAssertTrue(logged.label.hasPrefix(name), "History's row reads \(logged.label)")
            XCTAssertTrue(app.buttons["Menu"].exists, "Log shows no ++")
        }
    }
}
