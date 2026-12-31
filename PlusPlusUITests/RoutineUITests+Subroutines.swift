import XCTest

/// Routine with two subroutines, runs at 7:00 AM on weekdays and Push, Pull, and Legs in the
/// evening: which workout launch opens, a card's way in and out, its menu's alerts and the real
/// keyboard in one, Add to routine's submenu, and what a relaunch brings back; and a page of cards
/// longer than the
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
            XCTAssertTrue(app.staticTexts["Main"].appears(), "No card for the lifting")
            XCTAssertEqual(cards(in: app), ["Main", "New subroutine"])
            let up = app.snapshots(identified: "routine.row")
                .filter { ($0.value as? String)?.hasPrefix("Up today, ") == true }
            XCTAssertEqual(up.map(\.label), ["1, Push", "1, Easy run"])
        }
        addAndName(in: app)
        XCTContext.runActivity(named: "Delete asks first, then its card goes") { _ in
            app.swipeDown()
            let more = app.buttons.matching(identifier: "routine.more").firstMatch
            XCTAssertTrue(more.settles(), "The page kept moving")
            more.tap()
            let delete = app.buttons["Delete"]
            XCTAssertTrue(delete.appears(), "The menu has no Delete")
            XCTAssertTrue(delete.settles(), "The menu kept moving")
            delete.tap()
            app.answerAlert("Delete Main?", with: "Delete")
            let left = ["New subroutine", "Lunch break"]
            XCTAssertEqual(reading(cards(in: app), becoming: left, within: 3), left)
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
            app.buttons["New subroutine"].tap()
            // After the three runs, on weekdays: Thursday, Friday, Monday, then Tuesday.
            let tuesday = "Up Tuesday, 7\u{A0}AM, 5 minutes"
            XCTAssertEqual(line.label(becoming: tuesday), tuesday)
        }
        XCTContext.runActivity(named: "A relaunch brings back the cards, name, and order") { _ in
            app.relaunch()
            app.openDrawer(andTap: "Routine")
            XCTAssertTrue(app.staticTexts["Lunch break"].appears(), "The name wasn't kept")
            XCTAssertEqual(cards(in: app), ["New subroutine", "Lunch break"])
            XCTAssertEqual(
                routineRowLabels(app),
                ["1, Easy run", "2, Intervals by the river", "3, Long run", "4, Core"],
            )
        }
    }

    /// Adds a subroutine, which goes last, and names it Lunch break.
    private func addAndName(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Add subroutine's card goes last") { _ in
            let add = app.buttons["routine.addSubroutine"]
            app.swipeUp()
            XCTAssertTrue(add.settles(), "The page kept moving")
            add.tap()
            let added = ["Main", "New subroutine", "New subroutine"]
            XCTAssertEqual(reading(cards(in: app), becoming: added, within: 3), added)
        }
        XCTContext.runActivity(named: "Rename's alert has the name selected, to type over") { _ in
            let more = app.buttons.matching(identifier: "routine.more").element(boundBy: 2)
            XCTAssertTrue(more.settles(), "The card kept moving as it came")
            more.tap()
            let rename = app.buttons["Rename"]
            XCTAssertTrue(rename.appears(), "The menu has no Rename")
            XCTAssertTrue(rename.settles(), "The menu kept moving")
            rename.tap()
            let name = app.alerts["Rename subroutine"].textFields.firstMatch
            XCTAssertTrue(name.appears(), "Rename opened no alert with a field")
            XCTAssertTrue(app.keyboards.element.appears(), "The alert brought no keyboard")
            name.typeText("Lunch break")
            XCTAssertEqual(name.value(becoming: "Lunch break"), "Lunch break")
            // Over the keyboard, so not centered, as `answerAlert(_:with:)` expects.
            app.alerts["Rename subroutine"].buttons["Save"].tap()
            let named = ["Main", "New subroutine", "Lunch break"]
            XCTAssertEqual(reading(cards(in: app), becoming: named, within: 3), named)
        }
    }

    /// A card of six workouts, then the runs', longer than the screen together.
    func testLongSubroutineScrollsThePage() {
        let app = launch(
            on: "2026-11-26",
            more: [
                "-seedSubroutine", "morning", "-seedRoutineTimes", "1080",
                "-seedRoutineExtra", "3",
            ],
        )
        app.openDrawer(andTap: "Routine")
        let first = app.staticTexts["Main"]
        XCTAssertTrue(first.appears(), "No card for the six")
        let last = app.buttons["3, Long run"]
        XCTContext.runActivity(named: "A swipe on a row scrolls the page") { _ in
            XCTAssertFalse(last.isHittable, "Every row is in sight, so nothing has to scroll")
            app.buttons["6, Sunday long walk and stretch"].swipeUp()
            XCTAssertTrue(last.settles(), "The page kept moving")
            XCTAssertTrue(last.isHittable, "The swipe didn't scroll the last row into sight")
            XCTAssertFalse(first.isHittable, "The first card's name is still in sight")
        }
        XCTContext.runActivity(named: "Held at the top, a row drops in the first card") { _ in
            let rows = routineRowLabels(app)
            let main = rows.prefix(6).enumerated().map { place, label in
                "\(place + 2), \(label.dropFirst(3))"
            }
            let moved = ["1, Long run"] + main + rows.dropFirst(6).dropLast()
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let top = app.navigationBars.firstMatch.frame.maxY + 24
            last.center.press(
                forDuration: 0.8,
                thenDragTo: origin.withOffset(CGVector(dx: last.frame.midX, dy: top)),
                withVelocity: .slow,
                thenHoldForDuration: 2.5,
            )
            XCTAssertEqual(
                reading(routineRowLabels(app), becoming: moved, within: 3),
                moved,
                "The long run isn't first in the first card and gone from its own",
            )
            XCTAssertTrue(first.isHittable, "The page didn't scroll back to its first card")
        }
    }

    /// The cards' names, top to bottom.
    private func cards(in app: XCUIApplication) -> [String] {
        let names = ["Main", "New subroutine", "Lunch break"]
        return app.snapshots { $0.elementType == .staticText && names.contains($0.label) }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }
}
