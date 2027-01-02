import XCTest

@MainActor
extension WorkoutDrawerUITests {
    /// A workout row's More menu offers Swap exercise…, which pushes the list inside the sheet;
    /// a pick closes the sheet, and the row becomes the new exercise's. An exercise in a
    /// progression opens on Progression, one in none on All exercises; a search turns the control
    /// to All exercises, and Progression tapped there closes the search on the progression. What
    /// the list holds and what a swap keeps are the package's (`SwapListTests`,
    /// `WorkoutSwapTests`); this holds the wire through the menu, the push, and the close, and the
    /// control closing the bar's own search field, which only the running app composes.
    func rowSwaps(in app: XCUIApplication) {
        let more = app.buttons["exerciseSheet.more"]
        let openSwap = {
            XCTAssertTrue(more.appears(), "No sheet with a More menu")
            more.tap()
            let swap = app.buttons["Swap exercise…"]
            XCTAssertTrue(swap.appears(), "The More menu offers no Swap exercise…")
            swap.tap()
            XCTAssertTrue(app.pickerRows.firstMatch.appears(), "Swap exercise… opened no list")
        }
        let progression = app.buttons["Progression"]
        XCTContext.runActivity(named: "A row's Swap exercise… puts another in its place") { _ in
            app.exerciseRows.element(boundBy: 0).tap()
            openSwap()
            XCTAssertTrue(
                app.buttons["All exercises"].isSelected,
                "An exercise in no progression didn't open on All exercises",
            )
            startsProgression(in: app)
            app.buttons["All exercises"].tap()
            XCTAssertTrue(app.pickerRows["Push-up"].appears(), "All exercises didn't show them")
            app.pickerRows["Push-up"].tap()
            XCTAssertTrue(more.disappears(), "The pick left the sheet up")
            XCTAssertEqual(
                reading(app.exerciseNames, becoming: ["Push-up"], within: 2),
                ["Push-up"],
                "The row isn't the exercise picked",
            )
        }
        XCTContext.runActivity(named: "Progression closes a search in the swap's list") { _ in
            app.exerciseRows.element(boundBy: 0).tap()
            openSwap()
            XCTAssertTrue(progression.isSelected, "Push-up's list didn't open on its progression")
            // Not a button, as a tap on it does nothing.
            let current = app.otherElements.matching(identifier: "exercises.row").firstMatch
            XCTAssertEqual(current.label, "Push-up", "The exercise swapped isn't marked")
            XCTAssertTrue(current.isSelected, "VoiceOver isn't told which exercise it is")
            app.search(for: "pullup")
            XCTAssertTrue(app.pickerRows["Pull-up, Pull-up bar"].appears(), "No Pull-up found")
            XCTAssertTrue(app.buttons["All exercises"].isSelected, "A search stayed Progression's")
            progression.tap()
            let harder = app.pickerRows["Decline push-up, Bench"]
            XCTAssertTrue(harder.appears(), "Progression didn't show Push-up's")
            XCTAssertTrue(app.searchField.disappears(), "Progression left the search open")
            levelDrags(in: app)
            // The bar behind the sheet has a back button too.
            app.navigationBars["Swap exercise"].buttons["BackButton"].tap()
            XCTAssertTrue(more.appears(), "Back didn't come to the row's sheet")
            app.buttons["Close"].tap()
            XCTAssertTrue(more.disappears(), "Close left the sheet up")
            XCTAssertEqual(app.exerciseNames, ["Push-up"], "Back changed the row")
        }
    }

    /// From Swap's Progression, for an exercise in none, the pill, New progression, and a pick of
    /// the exercise that goes with it come back past both screens to the progression they made.
    /// What it is named and holds are the package's (`ProgressionTests`, `ProgressionNameTests`);
    /// this holds the three screens in the sheet's stack, two of them leaving at once.
    private func startsProgression(in app: XCUIApplication) {
        XCTContext.runActivity(named: "New progression's pick comes back to its card") { _ in
            app.buttons["Progression"].tap()
            let add = app.buttons["Add to progression"]
            XCTAssertTrue(add.appears(), "In no progression, it has no way into one")
            let current = app.otherElements.matching(identifier: "exercises.row").firstMatch
            XCTAssertTrue(current.isSelected, "VoiceOver isn't told which exercise it is")
            XCTAssertFalse(app.buttons["Level"].exists, "Level is there with nothing to narrow")
            XCTAssertTrue(
                app.staticTexts.matching(NSPredicate(
                    format: "label BEGINSWITH %@",
                    "This exercise isn’t in a progression yet.",
                )).firstMatch.exists,
                "Nothing says it is in no progression",
            )
            add.tap()
            let new = app.buttons["New progression"]
            XCTAssertTrue(new.appears() && new.settles(), "Add to progression didn't open")
            new.tap()
            let other = app.pickerRows["Dumbbell bench press, Bench, dumbbells"]
            XCTAssertTrue(other.appears() && other.settles(), "New progression opened no list")
            other.tap()
            XCTAssertTrue(
                app.buttons["Add to another progression"].appears(),
                "The pick didn't come back to Swap exercise",
            )
            XCTAssertTrue(app.staticTexts["Bench press"].exists, "The card isn't named")
            XCTAssertTrue(other.exists, "The exercise picked isn't in the card")
            XCTAssertTrue(current.isSelected, "The one swapped isn't in the card, checked")
        }
    }

    /// On Level's slider a tap or a sideways drag sets the range, and a swipe down closes the
    /// sheet and leaves it. Which range a drag reads is the package's (`RangeDragTests`); this
    /// holds the
    /// slider's pan beside the sheet's own, which only the running app has. Leaves no filter on.
    private func levelDrags(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "Level's slider drags sideways, and swiped down closes") { _ in
                app.buttons["Level"].tap()
                let easiest = app.descendants(matching: .any)["Easiest"]
                XCTAssertTrue(easiest.appears() && easiest.settles(), "Level opened no slider")
                let fromThumb = { (dx: CGFloat, dy: CGFloat) in
                    easiest.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                        .withOffset(CGVector(dx: dx, dy: dy))
                }
                fromThumb(80, 0).tap()
                XCTAssertEqual(easiest.value(becoming: "2"), "2", "A tap on the line set no Level")
                XCTAssertTrue(easiest.settles(), "The thumb never came to rest")
                fromThumb(0, 0).press(forDuration: 0.05, thenDragTo: fromThumb(100, 0))
                let dragged = reading(easiest.value as? String, until: { $0 != "2" }, within: 2)
                XCTAssertNotEqual(dragged, "2", "A sideways drag set no Level")
                let level = app.buttons["Level"].value as? String
                XCTAssertTrue(easiest.settles(), "The thumb never came to rest")
                fromThumb(0, 0).press(
                    forDuration: 0.05,
                    thenDragTo: fromThumb(20, 250),
                    withVelocity: .fast,
                    thenHoldForDuration: 0,
                )
                XCTAssertTrue(easiest.disappears(), "A swipe down on the slider left the sheet up")
                XCTAssertEqual(
                    app.buttons["Level"].value as? String,
                    level,
                    "The swipe set a Level",
                )
                app.buttons["Clear filters"].tap()
            }
    }
}
