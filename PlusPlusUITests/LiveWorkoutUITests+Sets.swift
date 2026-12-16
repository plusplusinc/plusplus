import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// On Pull-up, set 1 logged and set 2 current: a tap on the logged set opens its own sheet; a
    /// tap on the reps opens set 2's, whose − steps that set alone; a tap on the name still
    /// opens the exercise's, its plan unchanged. What only the running app arbitrates: the sets'
    /// buttons over the row's own tap, in the scroll view, raising system sheets. The numbers
    /// and words are the package's (`SetNumbersTests`, `LineTests`).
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
                app.buttons["Close"].tap()
                XCTAssertTrue(reps.disappears(), "Close left the exercise's sheet up")
            }
    }

    /// At rest on Pull-up's Log set, its measure switched to Time in Customize begins its count
    /// in "Start in" under the sheet, and the key goes for it. What only the running app joins:
    /// the form's write, the store's setter, and the screen's phase. The settle's rule is the
    /// package's (`TimedSetTests.settleCount`), the session's side `AppSessionShownScreenTests`.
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
