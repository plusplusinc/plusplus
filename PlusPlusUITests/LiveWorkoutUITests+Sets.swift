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
                // The note, written in its own sheet on the real keyboard; Return starts a new
                // line and keeps writing, and the checkmark saves it with the line it left trimmed.
                let note = app.textViews["Cues"]
                app.buttons["Cues"].tap()
                XCTAssertTrue(app.keyboards.element.appears(), "A tap on the note wrote nothing")
                let save = app.buttons["cuesSheet.save"]
                XCTAssertFalse(save.isEnabled, "The checkmark was on with nothing written")
                note.typeText("Seat on 4\n")
                XCTAssertEqual(note.value(becoming: "Seat on 4\n"), "Seat on 4\n")
                XCTAssertTrue(app.keyboards.element.exists, "Return ended the writing")
                app.buttons["cuesSheet.save"].tap()
                XCTAssertTrue(note.disappears(), "The checkmark left the note's sheet up")
                app.buttons["Close"].tap()
                XCTAssertTrue(reps.disappears(), "Close left the exercise's sheet up")
                XCTAssertTrue(
                    app.buttons["Cues, Seat on 4"].appears(),
                    "The note is not under the current exercise's name",
                )
            }
    }

    /// On Pull-up, its note "Seat on 4" under its name: a paragraph added in the note's sheet,
    /// after an empty line, is kept, its lines with it, by the checkmark; a change after it is
    /// thrown away by the × once "Discard Changes" confirms it. What only the running app shows:
    /// the real keyboard's Return makes a line, and the dialog comes up over the sheet.
    func aNoteKeepsItsLines(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "A note keeps its lines by the checkmark; × asks first") { _ in
                let note = app.textViews["Cues"]
                let keyboard = app.keyboards.element
                app.buttons["Cues, Seat on 4"].tap()
                XCTAssertTrue(keyboard.appears(), "A tap on the note wrote nothing")
                // An empty line, then a second paragraph.
                note.typeText("\n\nlow")
                XCTAssertEqual(note.value(becoming: "Seat on 4\n\nlow"), "Seat on 4\n\nlow")
                app.buttons["cuesSheet.save"].tap()
                XCTAssertTrue(note.disappears(), "The checkmark left the note's sheet up")
                let card = app.buttons["Cues"]
                XCTAssertEqual(card.value(becoming: "Seat on 4\n\nlow"), "Seat on 4\n\nlow")

                card.tap()
                XCTAssertTrue(keyboard.appears(), "A tap on the note wrote nothing")
                note.typeText("er")
                XCTAssertEqual(note.value(becoming: "Seat on 4\n\nlower"), "Seat on 4\n\nlower")
                app.buttons["cuesSheet.discard"].tap()
                let discard = app.buttons["Discard Changes"]
                XCTAssertTrue(discard.appears(), "The × closed a changed note without asking")
                discard.tap()
                XCTAssertTrue(note.disappears(), "Discard Changes left the note's sheet up")
                XCTAssertEqual(card.value as? String, "Seat on 4\n\nlow", "The × kept the change")
                aCommentIsSent(in: app)
                app.buttons["Close"].tap()
                XCTAssertTrue(card.disappears(), "Close left the exercise's sheet up")
                XCTAssertTrue(
                    app.buttons["Cues, Seat on 4\n\nlow"].appears(),
                    "The saved note is not under the name, its lines kept",
                )
            }
    }

    /// In Pull-up's sheet, its first comment: the keyboard comes up by itself, the arrow sends
    /// what it wrote, the field empties with the keyboard still up, and the card shows it. What
    /// only the running app shows: the real keyboard with the field on it, inside the sheet.
    private func aCommentIsSent(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A comment written and sent shows on its card") { _ in
            let card = app.buttons["Comments"]
            XCTAssertEqual(card.value as? String, "Add")
            card.tap()
            let field = app.descendants(matching: .any)["comments.field"]
            let keyboard = app.keyboards.element
            XCTAssertTrue(keyboard.appears(), "With no comments, the keyboard stayed down")
            field.typeText("Felt easy")
            let send = app.buttons["comments.send"]
            XCTAssertTrue(send.appears(), "Words in the field brought no arrow")
            XCTAssertLessThanOrEqual(
                field.frame.maxY,
                keyboard.frame.minY,
                "The keyboard covers the field",
            )
            send.tap()
            XCTAssertTrue(app.staticTexts["Now, Felt easy"].appears(), "It isn't in the list")
            XCTAssertTrue(send.disappears(), "The field kept what it sent")
            XCTAssertTrue(keyboard.exists, "Sending put the keyboard away")
            app.tapBack()
            XCTAssertEqual(card.value(becoming: "1, Now, Felt easy"), "1, Now, Felt easy")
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
