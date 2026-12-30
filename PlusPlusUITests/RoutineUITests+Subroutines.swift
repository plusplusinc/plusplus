import XCTest

/// Routine with two subroutines, runs at 7:00 AM on weekdays and Push, Pull, and Legs in the
/// evening: which workout launch opens, a card's way in and out, its sheet over the real keyboard,
/// Add to routine's submenu, and what a relaunch brings back; and a page of cards longer than the
/// screen under a swipe and a held row. Which is up first is `RoutineCardsTests`' and
/// `AppSessionSameTimeTests`'; every stored field's round trip, `StoreRoutineTests`'.
@MainActor
extension RoutineUITests {
    /// Thursday, both up, and Core, saved last, in neither.
    func testTwoSubroutines() {
        let app = launch(
            on: "2026-11-26",
            more: [
                "-seedSubroutine", "morning", "-seedRoutineTimes", "1080",
                "-seedExercises", "push-up", "-seedName", "Core",
            ],
        )
        let line = app.buttons["workout.next"]
        XCTContext.runActivity(named: "Launch opens the earlier of the two up today") { _ in
            XCTAssertEqual(app.workoutTitle.value(becoming: "Easy run"), "Easy run")
            XCTAssertTrue(line.appears(), "No day in the bar")
            XCTAssertTrue(line.label.hasPrefix("Up today, 7\u{A0}AM, "), line.label)
        }
        XCTContext.runActivity(named: "Routine has a card for each, with a row up in each") { _ in
            app.openDrawer(andTap: "Routine")
            XCTAssertTrue(app.buttons["Morning"].appears(), "No card for the runs")
            XCTAssertEqual(cards(["Evening", "Morning"], in: app), ["Morning", "Evening"])
            let up = app.snapshots(identified: "routine.row")
                .filter { ($0.value as? String)?.hasPrefix("Up today, ") == true }
            XCTAssertEqual(up.map(\.label), ["1, Easy run", "1, Push"])
        }
        addAndName(in: app)
        XCTContext.runActivity(named: "Remove subroutine asks first, then its card goes") { _ in
            app.buttons["Evening"].tap()
            let remove = app.buttons["subroutine.remove"]
            XCTAssertTrue(remove.appears(), "Customize has no Remove subroutine")
            XCTAssertTrue(remove.settles(), "The sheet kept rising")
            remove.tap()
            app.answerAlert("Remove Evening?", with: "Remove subroutine")
            XCTAssertTrue(app.buttons["Evening"].disappears(within: 3), "Its card stayed")
        }
        XCTContext.runActivity(named: "Add to routine asks which, and adds to that one") { _ in
            app.openDrawer(andTap: "Workouts")
            app.listedWorkout(named: "Core").tap()
            XCTAssertEqual(app.workoutTitle.value(becoming: "Core"), "Core")
            line.tap()
            let add = app.buttons["Add to routine"]
            XCTAssertTrue(add.appears(), "The day opened no Add to routine")
            add.tap()
            XCTAssertTrue(app.buttons["Lunch break"].appears(), "No Lunch break to add to")
            app.buttons["Morning"].tap()
            // After the three runs, on weekdays: Thursday, Friday, Monday, then Tuesday.
            let tuesday = "Up Tuesday, 7\u{A0}AM, 5 minutes"
            XCTAssertEqual(line.label(becoming: tuesday), tuesday)
        }
        XCTContext.runActivity(named: "A relaunch brings back the cards, name, and order") { _ in
            app.relaunch()
            app.openDrawer(andTap: "Routine")
            XCTAssertTrue(app.buttons["Lunch break"].appears(), "The name wasn't kept")
            XCTAssertEqual(cards(["Lunch break", "Morning"], in: app), ["Morning", "Lunch break"])
            XCTAssertFalse(app.buttons["Evening"].exists, "The removed one came back")
            XCTAssertEqual(
                routineRowLabels(app),
                ["1, Easy run", "2, Intervals by the river", "3, Long run", "4, Core"],
            )
        }
    }

    /// Adds a subroutine, which goes between the two, at noon, and names it Lunch break.
    private func addAndName(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Add subroutine's card is named for its time") { _ in
            let add = app.buttons["routine.addSubroutine"]
            app.swipeUp()
            XCTAssertTrue(add.settles(), "The page kept moving")
            add.tap()
            XCTAssertTrue(app.buttons["Afternoon"].appears(), "No card came")
            XCTAssertEqual(
                cards(["Morning", "Evening", "Afternoon"], in: app),
                ["Morning", "Afternoon", "Evening"],
            )
        }
        XCTContext.runActivity(named: "A name typed in its sheet shows on the card") { _ in
            let card = app.buttons["Afternoon"]
            XCTAssertTrue(card.settles(), "The card kept moving as it came")
            card.tap()
            XCTAssertTrue(app.navigationBars["Customize"].appears(), "Its name opened no sheet")
            let name = app.textFields["subroutine.name"]
            XCTAssertTrue(name.settles(), "The sheet kept rising")
            XCTAssertEqual(name.value as? String, "Afternoon")
            // Past the last letter, where a tap leaves the caret at the end.
            name.coordinate(withNormalizedOffset: CGVector(dx: 0.99, dy: 0.5)).tap()
            XCTAssertTrue(app.keyboards.element.appears(), "A tap on the name wrote nothing")
            let delete = XCUIKeyboardKey.delete.rawValue
            name.typeText(String(repeating: delete, count: "Afternoon".count) + "Lunch break")
            app.buttons["Close"].tap()
            XCTAssertTrue(name.disappears(), "Close left the sheet up")
            XCTAssertTrue(app.buttons["Lunch break"].appears(), "The card kept its old name")
        }
    }

    /// The runs' card, then one of six workouts, longer than the screen together.
    func testLongSubroutineScrollsThePage() {
        let app = launch(
            on: "2026-11-26",
            more: [
                "-seedSubroutine", "morning", "-seedRoutineTimes", "1080",
                "-seedRoutineExtra", "3",
            ],
        )
        app.openDrawer(andTap: "Routine")
        let first = app.buttons["Morning"]
        XCTAssertTrue(first.appears(), "No card for the runs")
        let walk = app.buttons["6, Sunday long walk and stretch"]
        XCTContext.runActivity(named: "A swipe on a row scrolls the page") { _ in
            XCTAssertFalse(walk.isHittable, "Every row is in sight, so nothing has to scroll")
            app.buttons["2, Intervals by the river"].swipeUp()
            XCTAssertTrue(walk.settles(), "The page kept moving")
            XCTAssertTrue(walk.isHittable, "The swipe didn't scroll the last row into sight")
            XCTAssertFalse(first.isHittable, "The first card's name is still in sight")
        }
        XCTContext.runActivity(named: "Held at the page's top, a row scrolls the page") { _ in
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let top = app.navigationBars.firstMatch.frame.maxY + 24
            walk.center.press(
                forDuration: 0.8,
                thenDragTo: origin.withOffset(CGVector(dx: walk.frame.midX, dy: top)),
                withVelocity: .slow,
                thenHoldForDuration: 2.5,
            )
            XCTAssertTrue(
                app.buttons["1, Sunday long walk and stretch"].appears(within: 3),
                "The walk isn't first in its card",
            )
            XCTAssertTrue(first.isHittable, "The page didn't scroll back to its first card")
        }
    }

    /// `names` as their cards stand, top to bottom.
    private func cards(_ names: [String], in app: XCUIApplication) -> [String] {
        app.snapshots { $0.elementType == .button && names.contains($0.label) }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }
}
