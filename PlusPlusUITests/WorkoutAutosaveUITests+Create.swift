import XCTest

extension WorkoutAutosaveUITests {
    /// The created exercise's row, as the workout reads it: with two dumbbells, its weight would
    /// read per side.
    static let ringRow = "Ring row with rotation, 3 sets of 10 reps, 10 pounds"
    /// Its Equipment row on Customize, Rings carried from the filter, Bench and one dumbbell
    /// checked there, and Blocks created there, keeping its capital.
    static let ringEquipment = "Equipment, Bench, Blocks, one dumbbell, rings"

    /// A search with no exact name offers Create as the list's last row, and one with no match
    /// narrows the list down to it; with Back and Rings chosen in the filters' sheets, the row
    /// reads what it carries; Create stores the exercise under the search text, closes
    /// Add exercise, and adds its row; then the row's own sheet opens by itself on the
    /// exercise's Customize form, with no Save and no Done, Back and Rings already checked; the
    /// checklist marks what is checked for VoiceOver and the form reads it back; back goes to
    /// the row's values, and Close leaves the workout with the row in. The relaunch after it
    /// lists the exercise with the equipment checked here, and its row still on one dumbbell, so
    /// each change was stored as made. The rule for Create, the derived plan, and the store's
    /// round trip are the package's (`CreatedExerciseTests`, `StoreExerciseTests`,
    /// `AppSessionTests`); this holds the wire through the sheets, the search, and the pushed
    /// screens.
    @MainActor
    func createAnExercise(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "An exercise created from the search joins the workout") { _ in
                let search = app.openPicker()
                app.search(for: "Ring")
                let create = app.buttons["picker.create"]
                let ring = "Create exercise \u{201C}Ring\u{201D}"
                XCTAssertEqual(create.label(becoming: ring), ring)
                let lastMatch = app.pickerRows.element(boundBy: app.pickerRows.count - 1)
                XCTAssertGreaterThan(
                    create.frame.midY,
                    lastMatch.frame.midY,
                    "Create is not below the matches",
                )
                app.typeIntoSearch(" row with rotation")
                let created = "Create exercise \u{201C}Ring row with rotation\u{201D}"
                XCTAssertEqual(create.label(becoming: created), created)
                XCTAssertEqual(app.pickerRows.count, 0, "Rows other than Create match")
                attach(named: "picker-create-only")
                // Rings hold no weight, so the row still reads no load.
                app.choose("Back", under: "Muscle")
                app.choose("Rings", under: "Equipment")
                let carried = created + ", Back, Rings"
                XCTAssertEqual(create.label(becoming: carried), carried, "Create shows no carry")
                let count = app.exerciseRows.count
                create.tap()
                XCTAssertTrue(search.disappears(), "Create left Add exercise up")
                XCTAssertEqual(
                    app.exerciseCount(becoming: count + 1),
                    count + 1,
                    "Create added no row",
                )
                let name = app.textFields["customize.name"]
                XCTAssertTrue(app.createdSheetOpens(), "The created row's sheet isn't on Customize")
                XCTAssertEqual(name.value as? String, "Ring row with rotation")
                XCTAssertFalse(app.buttons["Save"].exists, "Customize has a Save")
                XCTAssertFalse(app.buttons["Done"].exists, "Create's Customize has a Done")
                // Carried from the filters, with no tap here.
                XCTAssertTrue(app.buttons["Muscle groups, Back"].exists, "Back wasn't carried")
                // In view in the half sheet.
                check("Bench", andCreate: "Blocks", in: app, from: "Equipment, Rings")
                XCTAssertTrue(app.buttons[Self.ringEquipment].exists)
                XCTAssertTrue(app.buttons["Measure, Reps"].exists, "Measure reads no value")
                XCTAssertEqual(app.switches["Per side"].value as? String, "0")
                attach(named: "customize-form")
                app.tapBack()
                let sets = app.buttons["Sets"]
                XCTAssertTrue(sets.appears(), "Back didn't come to the row's values")
                app.buttons["Close"].tap()
                XCTAssertTrue(sets.disappears(), "Close left the sheet up")
                XCTAssertEqual(app.exerciseRowLabels.last, Self.ringRow)
            }
    }

    /// On an empty workout, an exercise created in Add exercise, after `addTheMissingPiece`
    /// there, lands as the first row, and its sheet opens on Customize; deleted there, with a
    /// question naming this workout, it shuts the sheet, and only then takes its row, and the
    /// workout shows empty again: No exercises, no Start, and the + back down where it sat
    /// before. Only the running app shows the screen taking up the stored workout from inside
    /// the sheet; that a delete removes its rows, and the question's wording, are the package's
    /// (`StoreCustomizeTests`, `DeleteQuestionTests`).
    @MainActor
    func deleteCreatedEmptiesWorkout(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Deleting a created exercise that empties the workout") { _ in
            let plus = app.buttons["Add exercise"]
            XCTAssertEqual(app.exerciseRows.count, 0, "The workout isn't empty to start")
            XCTAssertTrue(plus.settles(), "The + kept moving")
            let low = plus.frame
            _ = app.openPicker()
            addTheMissingPiece(in: app)
            app.search(for: "zq")
            let create = app.buttons["picker.create"]
            XCTAssertTrue(create.appears(), "The search offered no Create")
            create.tap()
            XCTAssertEqual(app.exerciseCount(becoming: 1), 1, "Create added no row")
            let name = app.textFields["customize.name"]
            XCTAssertTrue(app.createdSheetOpens(), "The created row's sheet isn't on Customize")
            // Below the half sheet's fold, out of the tree until the form scrolls to it.
            app.collectionViews.containing(.textField, identifier: "customize.name").firstMatch
                .swipeUp()
            let delete = app.buttons["Delete exercise"]
            XCTAssertTrue(delete.settles(), "Delete exercise kept moving")
            delete.tap()
            let message = app.answerAlert(
                "Delete exercise \u{201C}Zq\u{201D}?",
                with: "Delete exercise",
            )
            XCTAssertTrue(
                message.hasPrefix("It will be removed from this workout."),
                "The question doesn't name the open workout: \(message)",
            )
            XCTAssertTrue(name.disappears(), "Delete left the sheet up")
            // The row leaves once the sheet has gone, a rest after it.
            XCTAssertEqual(app.exerciseRows.count, 1, "The row went before the sheet had gone")
            XCTAssertEqual(app.exerciseCount(becoming: 0), 0, "The deleted exercise's row stayed")
            XCTAssertTrue(app.noExercises.appears(), "No exercises did not return")
            // A beat after the row, as after Remove.
            XCTAssertTrue(app.buttons["Start"].disappears(), "Start stayed with no exercises")
            XCTAssertTrue(plus.settles(), "The + kept moving")
            XCTAssertEqual(plus.frame.minY, low.minY, accuracy: 1, "The + stayed up with no Start")
            attach(named: "deleted-in-picker")
        }
    }

    /// With Chest and Dumbbells chosen nothing matches, and the exercises a bench short follow
    /// under their heading: its button reads to VoiceOver as what it does, "Add bench to
    /// Equipment", and a tap adds Bench to the Equipment filter, the bench's section gone. Clear
    /// then leaves no filter on, as the search after this expects.
    /// Which exercises are a piece short, and that they match once it is chosen, are the
    /// package's (`ExerciseFilterTests`); only the running app shows what VoiceOver reads for
    /// the button and that its tap reaches the filter. `filterAtAX5` never brings a section up.
    @MainActor
    private func addTheMissingPiece(in app: XCUIApplication) {
        app.choose("Chest", under: "Muscle")
        app.choose("Dumbbells", under: "Equipment")
        let add = app.buttons["Add bench to Equipment"]
        XCTAssertTrue(add.appears(), "No button reads as adding the bench")
        XCTAssertTrue(add.settles(), "The bench's button kept moving")
        add.tap()
        let equipment = app.buttons["Equipment"]
        XCTAssertEqual(equipment.value(becoming: "Bench, Dumbbells"), "Bench, Dumbbells")
        XCTAssertTrue(add.disappears(), "The bench's section stayed with Bench chosen")
        let clear = app.buttons["Clear filters"]
        XCTAssertTrue(clear.settles(), "Clear kept moving")
        clear.tap()
        XCTAssertTrue(clear.disappears(), "Clear left a filter on")
    }

    /// On the equipment list, checks Dumbbells, whose row then has a menu, on Two, and picks One
    /// there, which leaves Dumbbells checked. Only the running app shows the menu taking its tap
    /// from the row, whose own tap would uncheck it. What the number changes is the package's
    /// (`DumbbellsTests`).
    @MainActor
    private func checkOneDumbbell(in app: XCUIApplication) {
        let dumbbells = app.buttons["Dumbbells"]
        let count = app.buttons["How many dumbbells"]
        XCTAssertFalse(count.exists, "Dumbbells asks how many while unchecked")
        dumbbells.tap()
        XCTAssertTrue(count.appears(), "Checking Dumbbells brought no menu")
        XCTAssertEqual(count.value as? String, "Two")
        count.tap()
        let one = app.buttons["One"]
        XCTAssertTrue(one.appears(), "The menu opened with no One")
        one.tap()
        XCTAssertEqual(count.value(becoming: "One"), "One")
        XCTAssertTrue(dumbbells.isSelected, "Picking One unchecked Dumbbells")
    }

    /// Opens the row labeled `row`, checks `item` there, and one dumbbell, then creates a piece of
    /// equipment named `created`: typed in the bar's search, lowercase, Create reads it
    /// capitalized and pushes Create equipment with it filled in and the keyboard down, and ✓ makes
    /// the piece, back on the list, checked. Then comes back to the form. It runs the push from
    /// the open search, where XCTest once lost track of UIKit's animations
    /// (`LaunchOptions.turnsOffUIKitAnimations`). The list's rules and the session's writes are
    /// the package's (`EquipmentListTests`, `AppSessionAddExerciseTests`).
    @MainActor
    private func check(
        _ item: String,
        andCreate created: String,
        in app: XCUIApplication,
        from row: String,
    ) {
        app.buttons[row].tap()
        let button = app.buttons[item]
        XCTAssertTrue(button.appears(), "\(row) opened no list")
        button.tap()
        XCTAssertTrue(
            reading(button.isSelected, becoming: true, within: 2),
            "\(item) does not read as selected",
        )
        checkOneDumbbell(in: app)
        // Search takes the half sheet to full height, and closing it, by its button here and by
        // ✓ below, leaves the sheet there, as Add exercise's does.
        let back = app.buttons["BackButton"]
        let halfTop = back.frame.minY
        app.searchButton.tap()
        XCTAssertEqual(app.searchButton.label(becoming: "Close search"), "Close search")
        let fullTop = reading(back.frame.minY, until: { $0 < halfTop }, within: 2)
        XCTAssertLessThan(fullTop, halfTop, "Search left the sheet at half height")
        // Open, the button's frame spans the field; its × is the 44 pt at the trailing end.
        app.searchButton.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 0.5))
            .withOffset(CGVector(dx: -22, dy: 0)).tap()
        XCTAssertEqual(app.searchButton.label(becoming: "Search"), "Search")
        XCTAssertTrue(app.keyboards.firstMatch.disappears(), "Closing search left the keyboard up")
        XCTAssertTrue(back.settles(), "The sheet kept moving after search closed")
        XCTAssertEqual(back.frame.minY, fullTop, "Closing search moved the sheet")
        // A name no piece has narrows the list to Create, which reads it.
        app.search(for: created.lowercased())
        let create = app.buttons["checklist.create"]
        let offer = "Create equipment \u{201C}\(created)\u{201D}"
        XCTAssertEqual(create.label(becoming: offer), offer, "Search offers no Create")
        // A drag up the list drops the keyboard, the search staying open on what's typed. Tapped
        // with the keyboard up, Create's push lands inside the keyboard's own going down, which
        // UIKit animates even with UIKit's animations off; now and then it reported three of
        // those animations started and never stopped, and XCTest then waited out 60 s at every
        // step. The app itself was idle, with nothing drawing.
        let start = create.center
        start.press(
            forDuration: 0.05,
            thenDragTo: start.withOffset(CGVector(dx: 0, dy: -100)),
            withVelocity: .slow,
            thenHoldForDuration: 0,
        )
        XCTAssertTrue(app.keyboards.firstMatch.disappears(), "A drag left the keyboard up")
        XCTAssertEqual(app.searchField.value as? String, created.lowercased())
        create.tap()
        // Create equipment, the name brought from search, with the keyboard down for ✓.
        let name = app.textFields["equipment.name"]
        XCTAssertTrue(name.appears(), "Create pushed no Create equipment screen")
        XCTAssertEqual(name.value as? String, created)
        XCTAssertTrue(app.keyboards.firstMatch.disappears(), "The screen kept the keyboard up")
        app.buttons["equipment.save"].tap()
        // ✓ made it and went back to the list, the piece checked there; the form's Equipment
        // row reads it back (`ringEquipment`).
        let piece = app.buttons[created]
        XCTAssertTrue(piece.appears(), "✓ left Create equipment up")
        XCTAssertTrue(
            reading(piece.isSelected, becoming: true, within: 2),
            "\(created) is not checked",
        )
        XCTAssertTrue(back.settles(), "The sheet kept moving after ✓")
        XCTAssertEqual(back.frame.minY, fullTop, "✓ moved the sheet")
        app.tapBack()
        XCTAssertTrue(button.disappears(), "Back left the list up")
    }
}
