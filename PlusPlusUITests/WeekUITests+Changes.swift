import XCTest

/// What Routine's swipe, Add workout's tap and hold, and Shuffle's hidden grips reach, and the
/// Workouts list's day lines, which only the running app shows: the system's swipe actions,
/// sheet, context menu, and alert, the hold's arbitration, and what VoiceOver reads. What the
/// plan does with a remove, an add, or a delete is `WeekPlanTests`' and `AppSessionWeekTests`';
/// which day each row reads, `WeekQueueTests`'.
@MainActor
extension WeekUITests {
    /// From Thursday's Routine with Legs, Pull, and Push in that order and Legs up since
    /// Tuesday. Leaves Legs and Pull, Push deleted; the rows stay where they showed throughout.
    func removeAddAndDelete(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Swiped, Remove takes Pull out of the order") { _ in
            app.buttons["2, Pull"].swipeOpen()
            let remove = app.buttons["Remove"]
            XCTAssertTrue(remove.appears(), "The swipe showed no Remove")
            remove.tap()
            let left = ["1, Legs", "2, Push"]
            XCTAssertEqual(reading(weekRowLabels(app), becoming: left, within: 2), left)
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
        let addable = app.buttons.matching(identifier: "week.addable")
        XCTContext.runActivity(named: "Add workout lists Pull, and a tap puts it last") { _ in
            app.buttons["week.add"].tap()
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
            XCTAssertEqual(reading(weekRowLabels(app), becoming: order, within: 2), order)
        }
        XCTContext
            .runActivity(named: "In Add workout, a hold's Delete asks first, then deletes") { _ in
                app.buttons["2, Push"].swipeOpen()
                app.buttons["Remove"].tap()
                XCTAssertTrue(app.buttons["Remove"].disappears(), "Remove stayed out")
                app.buttons["week.add"].tap()
                let push = addable["Push"]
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
                let left = ["1, Legs", "2, Pull"]
                XCTAssertEqual(reading(weekRowLabels(app), becoming: left, within: 2), left)
            }
    }

    /// What VoiceOver reads under Routine's days once `setTime(in:)` has set 7:00 PM for them all.
    static let timesSet = ["Monday", "Tuesday", "Thursday", "Friday", "Saturday"]
        .map { "\($0) 7:00\u{A0}PM" }.joined(separator: ", ")

    /// Add a time, under Routine's days, to 7:00 PM for them all on its sheet's wheel: the
    /// system's wheel in a sheet that drags too. What a turn reports is `ClockWheelTests`'.
    func setTime(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A time, set on its sheet's wheel, shows by day") { _ in
            let time = app.buttons["week.time"]
            XCTAssertEqual(time.label, "Add a time")
            time.tap()
            let constant = app.buttons["Constant"]
            XCTAssertTrue(constant.appears(), "Add a time opened no sheet")
            XCTAssertTrue(constant.settles(), "The sheet kept rising")
            constant.tap()
            let hour = app.pickerWheels.element(boundBy: 0)
            XCTAssertTrue(hour.appears(), "Constant opened no wheel")
            XCTAssertTrue(hour.settles(), "The wheel kept moving")
            hour.adjust(toPickerWheelValue: "7")
            app.buttons["Close"].tap()
            XCTAssertTrue(constant.disappears(), "Close left the sheet up")
            XCTAssertEqual(time.value(becoming: Self.timesSet), Self.timesSet)
        }
    }

    /// With Shuffle on, a row held and dragged over the next moves nothing and opens nothing.
    func shuffleHoldMovesNothing(in app: XCUIApplication) {
        XCTContext.runActivity(named: "With Shuffle on, a hold and drag moves nothing") { _ in
            let before = weekRowLabels(app)
            XCTAssertEqual(before.count, 2, "Routine doesn't list two workouts")
            let rows = app.buttons.matching(identifier: "week.row")
            rows.element(boundBy: 0).press(forDuration: 0.8, thenDragTo: rows.element(boundBy: 1))
            XCTAssertTrue(
                app.buttons["BackButton"].staysAway(),
                "The hold opened a workout as it let go",
            )
            XCTAssertEqual(weekRowLabels(app), before, "The hold moved a row under Shuffle")
        }
    }

    /// Routine's rows' labels, top to bottom.
    private func weekRowLabels(_ app: XCUIApplication) -> [String] {
        app.snapshots(identified: "week.row").map(\.label)
    }
}
