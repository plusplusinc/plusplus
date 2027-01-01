import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// Three taps on the key on Barbell bench press: one moves it to its second set, the third
    /// on to Pull-up, which lands under the bar, the key reading Log set throughout. Which set
    /// comes next, and the key's words, are `WorkoutLoggingTests`'; this is the tap's wire from
    /// the bar to the log and the row, and the landing after a move.
    func tapsLogSets(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A tap on the key logs a set, and the last one moves on") { _ in
                let rows = app.exerciseRows
                let bench = rows.element(boundBy: 0)
                theHeartRateOpensItsCard(in: app, over: bench)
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
                // Pull-up's "Start in" shows no key (`LiveWorkoutKey.waitsToStart`), but Log set,
                // leaving on the move, stays in the tree about 0.8 s after the tap, as the row
                // lands: read then, it passed for Pull-up's key, and the next read found none.
                XCTAssertTrue(
                    app.workoutKey.disappears(within: 3),
                    "The key stayed up through Pull-up's \"Start in\"",
                )
                // While "Start in" counts, which has to be waited out.
                theDrawerIsLocked(in: app)
                XCTAssertTrue(
                    app.workoutKey.appears(within: XCUIApplication.startInWait),
                    "Pull-up's key never came up after its \"Start in\"",
                )
            }
    }

    /// No ++, and no swipe from the edge, in a workout.
    func theDrawerIsLocked(in app: XCUIApplication) {
        XCTContext.runActivity(named: "The drawer is locked") { _ in
            XCTAssertFalse(app.buttons["Menu"].exists, "++ shows in a workout")
            app.edgeSwipe()
            XCTAssertTrue(app.drawerTitle.staysAway(), "The edge swipe opened the drawer")
        }
    }

    /// On Pull-up, set 1 logged and set 2 current: a tap on the logged set opens its own sheet; a
    /// tap on the reps opens set 2's, whose − steps that set alone; a tap on the name still
    /// opens the exercise's, its plan unchanged, where a note written shows under the name. What
    /// only the running app arbitrates: the sets' buttons over the row's own tap, in the scroll
    /// view, raising system sheets, and the real keyboard. The numbers and words are the
    /// package's (`SetNumbersTests`, `LineTests`), the note's storing `StoreNoteTests`'.
    func aSetChangesAlone(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A set changes in its own sheet; the name opens the plan's") { _ in
                let pullUp = app.exerciseRows.element(boundBy: 1)
                app.buttons["Set 1, logged, 6 reps"].tap()
                let first = app.staticTexts["Set 1 of 3"]
                XCTAssertTrue(first.appears(), "The logged set opened no sheet")
                app.buttons["Close"].tap()
                XCTAssertTrue(first.disappears(), "Close left the sheet up")

                app.buttons["6 reps"].tap()
                XCTAssertTrue(app.staticTexts["Set 2 of 3"].appears(), "The reps opened no sheet")
                let decrease = app.buttons["Decrease"]
                XCTAssertTrue(decrease.appears(), "The set's sheet opened on no stepper")
                decrease.tapAtCenter()
                XCTAssertEqual(app.buttons["Reps"].value(becoming: "5 reps"), "5 reps")
                app.buttons["Close"].tap()
                let stepped = "Pull-up, Set 2 of 3, 5 reps"
                let label = reading(pullUp.label, until: { $0.hasPrefix(stepped) }, within: 2)
                XCTAssertTrue(label.hasPrefix(stepped), "The row reads \(label)")

                // The name, at the row's top: no set's button is there.
                pullUp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.04)).tap()
                XCTAssertTrue(
                    app.buttons["exerciseSheet.more"].appears(),
                    "The name opened no sheet",
                )
                let reps = app.buttons["Reps"]
                XCTAssertEqual(reps.value as? String, "6 reps", "The set's change reached the plan")
                // The note, written in its own page on the real keyboard; Return starts a new
                // line and keeps writing, and Back keeps it, the line it left trimmed. Its "4"
                // is typed as the app is left (`editsStayOn`).
                let note = app.textViews["Cues"]
                app.buttons["Cues"].tap()
                XCTAssertTrue(app.keyboards.element.appears(), "A tap on the note wrote nothing")
                note.typeText("Seat on\n")
                XCTAssertEqual(note.value(becoming: "Seat on\n"), "Seat on\n")
                XCTAssertTrue(app.keyboards.element.exists, "Return ended the writing")
                app.navigationBars["Cues"].buttons["BackButton"].tap()
                XCTAssertTrue(note.disappears(), "Back left the note's page up")
                app.buttons["Close"].tap()
                XCTAssertTrue(reps.disappears(), "Close left the exercise's sheet up")
                XCTAssertTrue(
                    app.buttons["Cues, Seat on"].appears(),
                    "The note is not under the current exercise's name",
                )
            }
    }

    /// On Pull-up, its note "Seat on 4" under its name: a paragraph added in the note's page,
    /// after an empty line, is kept, its lines with it, by a swipe back, and a change after it by
    /// the whole sheet dragged down from the page. What only the running app shows: the real
    /// keyboard's Return makes a line, and each way out stores what was typed.
    func aNoteKeepsItsLines(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A note keeps its lines, swiped or closed away") { _ in
                let note = app.textViews["Cues"]
                let keyboard = app.keyboards.element
                app.buttons["Cues, Seat on 4"].tap()
                XCTAssertTrue(keyboard.appears(), "A tap on the note wrote nothing")
                // An empty line, then a second paragraph.
                note.typeText("\n\nlow")
                XCTAssertEqual(note.value(becoming: "Seat on 4\n\nlow"), "Seat on 4\n\nlow")
                app.edgeSwipe()
                XCTAssertTrue(note.disappears(), "The swipe left the note's page up")
                let card = app.buttons["Cues"]
                XCTAssertEqual(card.value(becoming: "Seat on 4\n\nlow"), "Seat on 4\n\nlow")

                aCommentIsSent(in: app)
                card.tap()
                XCTAssertTrue(keyboard.appears(), "A tap on the note wrote nothing")
                note.typeText("er")
                XCTAssertEqual(note.value(becoming: "Seat on 4\n\nlower"), "Seat on 4\n\nlower")
                app.swipeSheetDown(titled: "Cues")
                XCTAssertTrue(note.disappears(), "The drag left the sheet up")
                XCTAssertTrue(
                    app.buttons["Cues, Seat on 4\n\nlower"].appears(),
                    "What was typed is not under the name, its lines kept",
                )
            }
    }

    /// In Pull-up's sheet, its first comment, on the card under Cues: the keyboard comes up by
    /// itself, words left unsent by Back are in the field when the page opens again, the arrow
    /// sends them, the field empties with the keyboard still up, and the card shows it, in a
    /// sheet as tall as before the page. What only the running app shows: the real keyboard with
    /// the field on it, in a sheet, and the page's wire to the draft the session keeps.
    private func aCommentIsSent(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A comment written and sent shows on its card") { _ in
            let card = app.buttons["Comments"]
            XCTAssertEqual(card.value as? String, "Add")
            XCTAssertLessThanOrEqual(
                app.buttons["Cues"].frame.maxY,
                card.frame.minY,
                "Comments is not under Cues",
            )
            let grabber = app.buttons["SheetGrabber"]
            let height = grabber.value as? String ?? ""
            XCTAssertFalse(height.isEmpty, "The sheet's grabber reads no height")
            card.tap()
            let field = app.descendants(matching: .any)["comments.field"]
            let keyboard = app.keyboards.element
            XCTAssertTrue(keyboard.appears(), "With no comments, the keyboard stayed down")
            let send = app.buttons["comments.send"]
            XCTAssertTrue(send.appears(), "The empty field shows no arrow")
            XCTAssertFalse(send.isEnabled, "The arrow is on with nothing to send")
            field.typeText("Felt easy")
            XCTAssertTrue(send.isEnabled, "Words in the field left the arrow off")
            XCTAssertLessThanOrEqual(
                field.frame.maxY,
                keyboard.frame.minY,
                "The keyboard covers the field",
            )
            app.navigationBars["Comments"].buttons["BackButton"].tap()
            XCTAssertTrue(field.disappears(), "Back left the comments' page up")
            XCTAssertEqual(card.value as? String, "Add", "Words not sent show as a comment")
            card.tap()
            XCTAssertEqual(
                field.value(becoming: "Felt easy"),
                "Felt easy",
                "Words left unsent are not in the field",
            )
            XCTAssertTrue(keyboard.appears(), "Opened again with no comments, it stayed down")
            send.tap()
            let comment = app.staticTexts["Now, Felt easy"]
            XCTAssertTrue(comment.appears(), "It isn't in the list")
            XCTAssertFalse(send.isEnabled, "The field kept what it sent")
            XCTAssertTrue(keyboard.exists, "Sending put the keyboard away")
            // Over the comment, whose own swipe is not to take it.
            app.edgeSwipe(at: comment.frame.midY)
            XCTAssertTrue(field.disappears(), "A swipe back over a comment left its page up")
            XCTAssertEqual(card.value(becoming: "1, Now, Felt easy"), "1, Now, Felt easy")
            XCTAssertEqual(
                grabber.value(becoming: height),
                height,
                "Back from the page, the sheet is not as tall as it was",
            )
        }
    }

    /// At rest on Pull-up's Log set, its measure switched to Time in Customize begins its count
    /// in "Start in" under the sheet, and the key goes for it. What only the running app joins:
    /// the form's write, the store's setter, and the screen's phase. The settle's rule is the
    /// package's (`TimedSetTests.settleEdit`), the session's side `AppSessionShownScreenTests`.
    func anEditAtRestReachesThePhase(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Switched to Time at rest, the set opens on Start in") { _ in
            XCTAssertEqual(app.workoutKey.label, "Log set", "Not at rest on a reps set")
            let pullUp = app.exerciseRows.element(boundBy: 1)
            pullUp.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.04)).tap()
            let more = app.buttons["exerciseSheet.more"]
            XCTAssertTrue(more.appears(), "The name opened no sheet")
            more.tap()
            app.buttons["Customize…"].tap()
            let measure = app.buttons["Measure, Reps"]
            XCTAssertTrue(measure.appears(), "Customize opened on no Measure")
            measure.tap()
            app.buttons["Time"].tap()
            XCTAssertTrue(app.buttons["Measure, Time"].appears(), "Measure did not take Time")
            app.tapBack()
            app.buttons["Close"].tap()
            let startIn = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", "Start in")).firstMatch
            XCTAssertTrue(startIn.appears(), "The slot does not read Start in")
            XCTAssertFalse(app.workoutKey.exists, "A key shows through the edit's Start in")
        }
    }
}
