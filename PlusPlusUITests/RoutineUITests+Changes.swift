import XCTest

/// What Routine's swipe, Add workout's tap and hold, and a hold under Shuffle reach, and the
/// Workouts list's day lines, which only the running app shows: the system's swipe actions,
/// sheet, context menu, and alert, the hold's arbitration, and what VoiceOver reads. What the
/// plan does with a remove, an add, or a delete is `SubroutineTests`' and
/// `AppSessionRoutineTests`'; which day each row reads, `SubroutineQueueTests`'.
@MainActor
extension RoutineUITests {
    /// From Pull, Legs, and Push in that order. Leaves Legs, Pull, and Push.
    func dragLegsOntoPull(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Held and dragged onto Pull, Legs is on top and up") { _ in
            app.buttons["2, Legs"].press(forDuration: 0.8, thenDragTo: app.buttons["1, Pull"])
            // As dropped: the top row is next, up since the same Tuesday. Until the drop has
            // settled, Legs is there twice: its row, and the card over it, which XCTest reads
            // though VoiceOver doesn't.
            let dropped = ["1, Legs", "2, Pull", "3, Push"]
            XCTAssertEqual(reading(routineRowLabels(app), becoming: dropped, within: 3), dropped)
            XCTAssertTrue(
                (app.buttons["1, Legs"].value as? String)?
                    .hasPrefix("Up next, since Tuesday, ") == true,
                "Legs isn't up",
            )
            XCTAssertFalse(app.buttons["BackButton"].exists, "The hold opened Legs as it let go")
        }
    }

    /// From Thursday's Routine with Legs, Pull, and Push in that order and Legs up since
    /// Tuesday. Leaves Legs, Push, and Pull; the rows stay where they showed throughout.
    func removeAndAdd(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Swiped, Remove takes Pull out, and Shuffle goes") { _ in
            app.buttons["2, Pull"].swipeOpen()
            let remove = app.buttons["Remove"]
            XCTAssertTrue(remove.appears(), "The swipe showed no Remove")
            remove.tap()
            let left = ["1, Legs", "2, Push"]
            XCTAssertEqual(reading(routineRowLabels(app), becoming: left, within: 2), left)
            XCTAssertTrue(app.switches["routine.shuffle"].disappears(), "Two still show Shuffle")
        }
        XCTContext.runActivity(named: "On Workouts, each row says when it comes up") { _ in
            app.openDrawer(andTap: "Workouts")
            let spoken = [
                ("Legs", "Up next, since Tuesday, "),
                ("Push", "Up Friday, "),
                ("Pull", "Not scheduled, "),
            ]
            for (name, line) in spoken {
                let row = app.listedWorkout(named: name)
                XCTAssertTrue(row.appears(), "No \(name) on Workouts")
                let value = row.value as? String ?? ""
                XCTAssertTrue(value.hasPrefix(line), "\(name) reads \"\(value)\"")
            }
            app.openDrawer(andTap: "Routine")
        }
        let addable = app.buttons.matching(identifier: "routine.addable")
        XCTContext.runActivity(named: "Add workout lists Pull, and a tap puts it last") { _ in
            app.buttons["routine.add"].tap()
            let pull = addable["Pull"]
            XCTAssertTrue(pull.appears(), "Add workout doesn't list Pull")
            XCTAssertTrue(pull.settles(), "Pull kept moving as the sheet rose")
            // By the one rule every search has (`WorkoutNamerTests`): punctuation doesn't count.
            app.search(for: "pu-ll")
            XCTAssertTrue(pull.appears(), "\u{201C}pu-ll\u{201D} doesn't find Pull")
            XCTAssertTrue(pull.settles(), "Pull kept moving as search opened")
            pull.tap()
            XCTAssertTrue(pull.disappears(), "The sheet stayed up after the add")
            let order = ["1, Legs", "2, Push", "3, Pull"]
            XCTAssertEqual(reading(routineRowLabels(app), becoming: order, within: 2), order)
        }
    }

    /// With Legs, Push, and Pull in any order, as Shuffle dealt them, so with no numbers. Leaves
    /// Legs and Pull, Push deleted, in the order they had.
    func delete(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "In Add workout, a hold's Delete asks first, then deletes") { _ in
                app.buttons.matching(identifier: "routine.row")["Push"].swipeOpen()
                app.buttons["Remove"].tap()
                XCTAssertTrue(app.buttons["Remove"].disappears(), "Remove stayed out")
                let add = app.buttons["routine.add"]
                XCTAssertTrue(add.settles(), "Add workout kept moving up as Push left")
                add.tap()
                let push = app.buttons.matching(identifier: "routine.addable")["Push"]
                XCTAssertTrue(push.appears(), "Add workout doesn't list Push once removed")
                XCTAssertTrue(push.settles(), "Push kept moving as the sheet rose")
                push.holdForMenu()
                let delete = app.buttons["Delete"]
                XCTAssertTrue(delete.appears(), "Holding Push opened no menu with Delete")
                delete.tap()
                app.answerAlert("Delete Push?", with: "Delete")
                XCTAssertTrue(push.disappears(), "Push stayed in Add workout")
                app.buttons["Close"].tap()
                XCTAssertTrue(app.buttons["Close"].disappears(), "The sheet stayed up")
                let left = ["Legs", "Pull"]
                XCTAssertEqual(routineRowLabels(app).map { String($0.dropFirst(3)) }.sorted(), left)
            }
    }

    /// From two rows. Each has a place, so a grip and a number (`SubroutineRow`); the other
    /// removed, the one left has neither, and a hold on it lifts and opens nothing.
    func aloneHasNoPlace(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Two workouts have places; one alone has none") { _ in
            let two = routineRowLabels(app)
            XCTAssertEqual(two.map { String($0.prefix(3)) }, ["1, ", "2, "])
            app.buttons[two[1]].swipeOpen()
            app.buttons["Remove"].tap()
            let alone = [String(two[0].dropFirst(3))]
            XCTAssertEqual(reading(routineRowLabels(app), becoming: alone, within: 2), alone)
            let row = app.buttons.matching(identifier: "routine.row").firstMatch
            let place = row.frame
            row.press(forDuration: 0.8, thenDragTo: app.buttons["routine.time"])
            XCTAssertTrue(app.buttons["BackButton"].staysAway(), "The hold opened the workout")
            XCTAssertEqual(row.frame, place, "The hold moved the only row")
        }
    }

    /// What VoiceOver reads under Routine's days once `setTime(in:)` has set 7:00 AM for them all.
    static let timesSet = ["Monday", "Tuesday", "Thursday", "Friday", "Saturday"]
        .map { "\($0) 7:00\u{A0}AM" }.joined(separator: ", ")

    /// The time under a card's days, from 6:00 AM to 7:00 AM for them all on its sheet's wheel:
    /// the system's wheel in a sheet that drags too. What a turn reports is `ClockWheelTests`'.
    func setTime(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A time, set on its sheet's wheel, shows by day") { _ in
            let time = app.buttons["routine.time"]
            time.tap()
            let hour = app.pickerWheels.element(boundBy: 0)
            XCTAssertTrue(hour.appears(), "The times opened no wheel")
            XCTAssertTrue(hour.settles(), "The sheet kept rising")
            hour.adjust(toPickerWheelValue: "7")
            app.buttons["Close"].tap()
            XCTAssertTrue(hour.disappears(), "Close left the sheet up")
            XCTAssertEqual(time.value(becoming: Self.timesSet), Self.timesSet)
        }
    }

    /// With Shuffle on, a row held and dragged over the next moves nothing and opens nothing.
    func shuffleHoldMovesNothing(in app: XCUIApplication) {
        XCTContext.runActivity(named: "With Shuffle on, a hold and drag moves nothing") { _ in
            let before = routineRowLabels(app)
            XCTAssertEqual(before.count, 3, "Routine doesn't list three workouts")
            let rows = app.buttons.matching(identifier: "routine.row")
            rows.element(boundBy: 0).press(forDuration: 0.8, thenDragTo: rows.element(boundBy: 1))
            XCTAssertTrue(
                app.buttons["BackButton"].staysAway(),
                "The hold opened a workout as it let go",
            )
            XCTAssertEqual(routineRowLabels(app), before, "The hold moved a row under Shuffle")
        }
    }

    /// Routine's rows' labels, top to bottom.
    func routineRowLabels(_ app: XCUIApplication) -> [String] {
        app.snapshots(identified: "routine.row").map(\.label)
    }
}
