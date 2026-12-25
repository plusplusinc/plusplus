import XCTest

/// Adding exercises, within `testRenameAtDefaultSize`, so it shares its launch. Deleting is
/// `RowDragUITests`'.
@MainActor
extension RenameUITests {
    /// The picker opens fast and without the keyboard, and a pick adds a row, Start rising with
    /// the + above it. The rest of the rows are seeded at the test's launch, in a workout the
    /// Workouts screen then opens, and one more is added through the picker's search onto them.
    /// Search's list and empty state are left to use, and the add's scroll to the list's end is
    /// `TitleWrappingUITests`' at AX5. Where the + sits, to the point, is `PrimaryKeyBarTests`'.
    func addExercises(in app: XCUIApplication, keyboard: XCUIElement) {
        let search = app.searchButton
        let start = app.buttons["Start"]
        let plus = app.buttons["Add exercise"]
        // At rest, before the picker covers it.
        let low = plus.frame
        openPickerFromEmptySpace(in: app, keyboard: keyboard)
        let (seeded, added) = XCUIApplication.renameRows
        takeTypedFilter(in: app, keyboard: keyboard)
        XCTContext
            .runActivity(named: "Start appears with the first exercise, the + above it") { _ in
                // Below the half-height sheet's first screenful; searched for, and Bench on,
                // above.
                app.pickerRows[seeded[0].label].tap()
                XCTAssertTrue(search.disappears(), "The add left the picker open")
                XCTAssertEqual(app.exerciseCount(becoming: 1), 1, "The pick added no row")
                // What Start does is `LiveWorkoutUITests`'.
                XCTAssertTrue(start.appears())
                XCTAssertTrue(
                    app.noExercises.disappears(),
                    "No exercises stayed with an exercise in",
                )
                XCTAssertTrue(start.settles() && plus.settles(), "Start or the + kept moving")
                XCTAssertGreaterThan(low.maxY, start.frame.minY, "The + sat no lower with no Start")
                XCTAssertLessThanOrEqual(
                    plus.frame.maxY,
                    start.frame.minY,
                    "The + is not above Start",
                )
            }
        openPickerBelowTheRow(in: app, keyboard: keyboard)
        keepsFilterAfterAPick(in: app)
        XCTContext.runActivity(named: "An add through search lands after seeded rows") { _ in
            // Back to the Workouts screen the new workout was pushed from.
            app.tapBack()
            app.listedWorkout(named: Self.seededName).tap()
            XCTAssertEqual(app.workoutTitle.value(becoming: Self.seededName), Self.seededName)
            XCTAssertEqual(app.exerciseCount(becoming: seeded.count), seeded.count)
            app.addExercise(added.label, searching: added.query)
            attach(named: "nine-exercises")
        }
        XCTContext.runActivity(named: "Rows read as name and plan") { _ in
            let labels = app.exerciseRowLabels
            XCTAssertEqual(labels, [
                "Barbell bench press, 3 sets of 5 reps, 45 pounds",
                "Band pull-apart, 3 sets of 15 reps",
                "Band pull-apart, 3 sets of 15 reps",
                "Balance board hold, 3 sets of 30 seconds",
                "Barbell back squat, 3 sets of 5 reps, 45 pounds",
                "Biceps curl, 3 sets of 12 reps, 10 pounds per side",
                "Balance board hold, 3 sets of 30 seconds",
                "Barbell back squat, 3 sets of 5 reps, 45 pounds",
                "Push-up, 3 sets of 10 reps",
            ])
        }
        XCTContext.runActivity(named: "A tap on the small title scrolls back to the top") { _ in
            // The ninth row went in under the +, and the add scrolled to the list's end.
            app.scrollToTop(titled: Self.seededName)
            let smallTitle = app.navigationBars.firstMatch.buttons[Self.seededName]
            XCTAssertTrue(smallTitle.disappears(), "The small title stayed with the title in view")
        }
    }

    /// "bench" typed in the picker's search offers Bench; taking it turns Equipment's Bench on,
    /// takes the word out of the field, and leaves the keyboard up, so typing goes on. Which
    /// words offer what is `FilterOfferTests`'; the line's look, `ExerciseListSnapshotTests`'.
    /// The real keyboard staying up is only the running app's. Leaves "bench" typed and no
    /// filter on, as a plain search would.
    private func takeTypedFilter(in app: XCUIApplication, keyboard: XCUIElement) {
        XCTContext.runActivity(named: "Taking a typed word's filter keeps the keyboard up") { _ in
            app.search(for: "bench")
            XCTAssertTrue(
                app.staticTexts["Filter by"].appears(),
                "The offer line does not read \u{201C}Filter by\u{201D}",
            )
            app.buttons["Add bench to Equipment"].tap()
            XCTAssertEqual(
                app.buttons["Equipment"].value(becoming: "Bench"),
                "Bench",
                "The offer did not turn Bench on",
            )
            XCTAssertTrue(keyboard.exists, "Taking the offer put the keyboard down")
            app.typeIntoSearch("bench")
            XCTAssertEqual(
                app.searchField.value(becoming: "bench"),
                "bench",
                "Typing after the offer did not land in an emptied field",
            )
            // Bench alone would move the next pick, which needs a barbell too, under "Also
            // needs a barbell".
            app.buttons["Clear filters"].tap()
            XCTAssertEqual(app.buttons["Equipment"].value(becoming: ""), "")
        }
    }

    /// The picker, opened again after the pick that left "bench" typed, has its search closed and
    /// its whole list; Legs chosen in Muscle is still on after the next pick, with the list
    /// narrowed and Clear showing. That the session keeps the filter, and for which workout, is
    /// `AppSessionAddExerciseTests`'; that the sheet the running app presents again draws that
    /// filter, and starts its search over, is only the app's. Leaves no filter on and the picker
    /// closed.
    private func keepsFilterAfterAPick(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A filter is still on after a pick, the search is not") { _ in
            let search = app.openPicker()
            // The whole list, A to Z, starts here; "bench" or a filter would start it elsewhere.
            let whole = "Ab wheel rollout, Ab wheel"
            XCTAssertEqual(
                search.label(becoming: "Search"),
                "Search",
                "The last opening's search is still open",
            )
            XCTAssertEqual(
                reading(app.pickerRows.firstMatch.label, becoming: whole, within: 2),
                whole,
                "The last opening's search still narrows the list",
            )
            searchShowsTheFirstMatch(in: app)
            app.choose("Legs", under: "Muscle")
            app.pickerRows["Barbell back squat, Barbell, rack"].tap()
            XCTAssertTrue(search.disappears(), "The pick left the picker open")
            XCTAssertEqual(app.exerciseCount(becoming: 2), 2, "The pick added no row")
            _ = app.openPicker()
            let clear = app.buttons["Clear filters"]
            XCTAssertTrue(clear.appears(), "No Clear on the picker opened after a pick")
            XCTAssertEqual(
                app.buttons["Muscle"].value(becoming: "Legs"),
                "Legs",
                "Legs is not on after a pick",
            )
            XCTAssertNotEqual(
                reading(app.pickerRows.firstMatch.label, until: { $0 != whole }, within: 2),
                whole,
                "The kept filter does not narrow the list",
            )
            // It rises with the sheet.
            XCTAssertTrue(clear.settles(), "Clear kept moving")
            clear.tap()
            XCTAssertTrue(clear.disappears(), "Clear left a filter on")
            app.buttons["Close"].tap()
            XCTAssertTrue(search.disappears(), "Close left the picker up")
        }
    }

    /// In the open picker scrolled down, a search with more matches than the screen holds shows
    /// from its first one, and closed, the whole list shows from its top. The `List`'s scroll as
    /// its rows change is the running app's; a scroll view's is `BarSearchScrollTests`'. Leaves
    /// the search closed and the sheet at full height.
    private func searchShowsTheFirstMatch(in app: XCUIApplication) {
        let first = app.pickerRows["Ab wheel rollout, Ab wheel"]
        // Opening it takes the sheet to full height, where a swipe scrolls the list.
        app.search(for: "p")
        closeSearch(in: app)
        XCTAssertTrue(first.settles(), "The list kept moving as the sheet rose")
        app.pickerRows.element(boundBy: 6).swipeUp()
        XCTAssertTrue(first.disappears(), "The list didn't scroll")
        app.search(for: "p")
        XCTAssertEqual(app.searchField.value(becoming: "p"), "p")
        let match = app.pickerRows["Arnold press, Dumbbells"]
        XCTAssertTrue(match.appears(), "The first match isn't in sight")
        XCTAssertGreaterThan(match.frame.minY, app.buttons["Equipment"].frame.maxY)
        closeSearch(in: app)
        XCTAssertTrue(first.appears(), "The cleared search doesn't show the list from its top")
    }

    /// Taps the open search's ×, the 44 pt at the trailing end of its button's frame, which spans
    /// the field.
    private func closeSearch(in app: XCUIApplication) {
        app.searchButton.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -22, dy: 0)).tap()
        XCTAssertEqual(app.searchButton.label(becoming: "Search"), "Search")
    }

    /// On an empty workout, a tap in the empty space opens the picker, and one that ends the
    /// title's edit opens it too, once the keyboard is down: through the tap gesture, the title's
    /// own tap, the touch-down that ends the edit, and the real keyboard's going, which only the
    /// running app arbitrates. That the picker waits for the keyboard is `TapPastTitleTests`'.
    private func openPickerFromEmptySpace(in app: XCUIApplication, keyboard: XCUIElement) {
        let search = app.searchButton
        XCTContext.runActivity(named: "A tap just under the title opens the picker, no edit") { _ in
            XCTAssertTrue(app.noExercises.exists, "An empty workout shows no No exercises")
            XCTAssertFalse(app.buttons["Start"].exists, "Start shows with no exercises")
            // Past the title's 44pt target, where SwiftUI still hands the target a tap.
            app.workoutTitle.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 60, dy: 50)).tap()
            XCTAssertTrue(search.appears(within: 1), "The tap under the title opened no picker")
            XCTAssertTrue(keyboard.staysAway(), "The tap under the title also started an edit")
            app.buttons["Close"].tap()
            XCTAssertTrue(search.disappears(), "Close left the picker up")
        }
        XCTContext.runActivity(named: "A tap that ends the title's edit opens the picker") { _ in
            app.workoutTitle.tap()
            XCTAssertTrue(keyboard.appears(), "A tap on the title did not start an edit")
            // The line takes no touches, so a tap on it lands on the screen's empty space.
            app.noExercises.center.tap()
            XCTAssertTrue(search.appears(within: 2), "The tap that ended the edit opened no picker")
            XCTAssertFalse(keyboard.exists, "The picker opened with the keyboard still up")
            XCTAssertEqual(app.pickerRows.firstMatch.label, "Ab wheel rollout, Ab wheel")
        }
    }

    /// On a workout with one exercise, a tap below the row that ends the title's edit opens the
    /// picker once the keyboard is down, as on an empty workout. What only the running app shows
    /// is where the room below the last row is while the keyboard is up and going, which decides
    /// whether the tap counts; the wait for the keyboard is `TapPastTitleTests`', and the same
    /// tap at rest `WorkoutDrawerUITests`'.
    private func openPickerBelowTheRow(in app: XCUIApplication, keyboard: XCUIElement) {
        let search = app.searchButton
        let row = app.exerciseRows.firstMatch
        XCTContext
            .runActivity(named: "A tap below the row that ends the edit opens the picker") { _ in
                XCTAssertTrue(app.workoutTitle.settles(), "The title kept moving before the edit")
                let atRest = row.frame
                app.workoutTitle.tap()
                XCTAssertTrue(keyboard.appears(), "A tap on the title did not start an edit")
                // Halfway down the bare space between the row and the keyboard.
                let gap = keyboard.frame.minY - atRest.maxY
                XCTAssertGreaterThan(gap, 20, "The keyboard covers the space below the row")
                row.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1))
                    .withOffset(CGVector(dx: 0, dy: gap / 2)).tap()
                XCTAssertTrue(
                    search.appears(within: 2),
                    "The tap below the row that ended the edit opened no picker",
                )
                XCTAssertFalse(keyboard.exists, "The picker opened with the keyboard still up")
                app.buttons["Close"].tap()
                XCTAssertTrue(search.disappears(), "Close left the picker up")
                XCTAssertTrue(row.settles(), "The row kept moving after the picker closed")
                XCTAssertEqual(row.frame, atRest, "The row moved as the edit ended")
            }
    }

    /// Start stays where it rests while the title is edited, behind the keyboard, rather than
    /// riding up on it. A long press on the title shows the edit menu, and a long name shortened
    /// goes back to one line.
    func keyboardCoversStart(in app: XCUIApplication, keyboard: XCUIElement) throws {
        let title = app.workoutTitle
        let start = app.buttons["Start"]
        let atRest = start.frame
        let name = try XCTUnwrap(title.value as? String)
        let longer = name + " and core and arms"
        try XCTContext.runActivity(named: "The keyboard covers Start") { _ in
            try title.tapToEditAtEnd(keyboard: keyboard)
            XCTAssertTrue(
                reading(keyboard.frame.minY < atRest.minY, becoming: true, within: 2),
                "The keyboard did not rise over Start's place",
            )
            XCTAssertEqual(start.frame, atRest, "Start moved as the keyboard rose")
            // Two lines, so the title is taller than its 44pt target.
            title.typeText(String(longer.dropFirst(name.count)))
            XCTAssertEqual(title.value(becoming: longer), longer)
            XCTAssertGreaterThan(title.frame.height, 44, "The longer name did not wrap")
            // Read again after the typing, past the time a lift took to follow the keyboard.
            XCTAssertEqual(start.frame, atRest, "Start moved while the keyboard was up")
        }
        title.typeText("\n")
        XCTAssertTrue(keyboard.disappears(), "Return did not end the edit")
        // The keyboard's element goes before the keyboard has finished going down. Pressed
        // 0.1 s after Return, in a full parallel run, the long press once showed no edit menu,
        // so it waits for the edit's end to finish: Add exercise back, and the title still.
        XCTAssertTrue(
            app.buttons["Add exercise"].appears(),
            "Add exercise did not come back as the edit ended",
        )
        XCTAssertTrue(title.settles(), "The title kept moving after the edit")
        XCTAssertEqual(start.frame, atRest, "Start moved as the keyboard went down")
        XCTContext.runActivity(named: "A long press on the title shows the edit menu") { _ in
            title.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25))
                .press(forDuration: 1)
            XCTAssertTrue(keyboard.appears(), "A long press did not start an edit")
            XCTAssertTrue(
                app.menuItems["Select All"].appears(),
                "A long press showed no edit menu",
            )
            title.typeText("\n")
            XCTAssertTrue(keyboard.disappears())
        }
        try XCTContext.runActivity(named: "The name goes back to one line") { _ in
            try title.tapToEditAtEnd(keyboard: keyboard)
            let delete = XCUIKeyboardKey.delete.rawValue
            title.typeText(String(repeating: delete, count: longer.count - name.count))
            XCTAssertEqual(title.value(becoming: name), name)
            title.typeText("\n")
            XCTAssertTrue(keyboard.disappears())
        }
    }
}

/// A built-in exercise as the picker labels it, the search that finds it when it is not in the
/// picker's first screenful, and its id for seeding.
struct BuiltInRow {
    let label: String
    let query: String?
    let id: String
}

@MainActor
extension XCUIApplication {
    /// The rows `testRenameAtDefaultSize` ends with and `RowDragUITests` seeds, in order. Nine
    /// run past one screen.
    static let nineExercises: [BuiltInRow] = [
        BuiltInRow(
            label: "Barbell bench press, Barbell, bench",
            query: nil,
            id: "barbell-bench-press",
        ),
        BuiltInRow(label: "Band pull-apart, Band", query: nil, id: "band-pull-apart"),
        BuiltInRow(label: "Band pull-apart, Band", query: nil, id: "band-pull-apart"),
        BuiltInRow(
            label: "Balance board hold, Balance board",
            query: nil,
            id: "balance-board-hold",
        ),
        BuiltInRow(
            label: "Barbell back squat, Barbell, rack",
            query: nil,
            id: "barbell-back-squat",
        ),
        BuiltInRow(label: "Biceps curl, Dumbbells", query: "biceps", id: "biceps-curl"),
        BuiltInRow(label: "Push-up", query: "pushup", id: "push-up"),
        BuiltInRow(
            label: "Balance board hold, Balance board",
            query: nil,
            id: "balance-board-hold",
        ),
        BuiltInRow(
            label: "Barbell back squat, Barbell, rack",
            query: nil,
            id: "barbell-back-squat",
        ),
    ]

    /// The rows `testRenameAtDefaultSize` seeds, and the one it then adds through search: the
    /// nine, with Push-up moved to the end.
    static var renameRows: (seeded: [BuiltInRow], added: BuiltInRow) {
        var rows = nineExercises
        let added = rows.remove(at: 6)
        return (rows, added)
    }

    /// Launches into a workout named `name` holding `nineExercises`, seeded, for the checks
    /// that only need the rows. Adding them is `testRenameAtDefaultSize`'s.
    func launchSeedingNineExercises(named name: String) {
        let title = launchSeeding(Self.nineExercises.map(\.id), named: name)
        XCTAssertEqual(title.value(becoming: name), name)
    }

    /// Taps through the keyboard's one-time tip on sliding to type, which a freshly erased
    /// simulator, as each Xcode Cloud run's is, shows over the keys a second or so after the
    /// keyboard first rises. It covers the keyboard's top, so a check of what shows there reads
    /// the tip. Its button is the app's, not the keyboard element's.
    func dismissKeyboardTip() {
        let tip = buttons["Continue"]
        if tip.exists {
            tip.tap()
            XCTAssertTrue(tip.disappears(), "The keyboard's tip stayed up")
        }
    }
}
