import XCTest

@MainActor
extension WorkoutDrawerUITests {
    /// From one saved workout, its row's Customize…, the progressions changed from it, a
    /// built-in's hold menu in Add exercise, a created exercise deleted there, which leaves the
    /// workout as it was, and the row's Swap exercise….
    func testCustomizeInTheSheetAndAddExercise() {
        let app = XCUIApplication()
        _ = launchIntoChest(app)
        rowCustomizes(in: app)
        progressionsEdit(in: app)
        customizedNameSurvivesLeaving(in: app)
        builtInHoldMenuCustomizes(in: app)
        customizeInPickerDeletes(in: app)
        rowSwaps(in: app)
    }

    /// A workout row's More menu offers Customize…, which pushes the exercise's Customize form
    /// inside the sheet: a built-in's opens with its name and ends in Clear customizations, not
    /// Delete, disabled while nothing is changed. Arms checked and Kind's menu set to
    /// Conditioning, Clear asks first in a centered alert, saying what changed; confirmed, the
    /// form reads as shipped; back comes to the sheet.
    /// What a customize or clear does to the workouts, and the question's wording, are the
    /// package's (`StoreBuiltInTests`, `AppSessionExerciseTests`,
    /// `CustomizationTests`); this holds the wire through the menu, the push, the checklist, and
    /// the alert, which only the running app composes.
    func rowCustomizes(in app: XCUIApplication) {
        let sets = app.buttons["Sets"]
        let clear = app.buttons["Clear customizations"]
        XCTContext.runActivity(named: "A row's More menu opens its exercise's Customize") { _ in
            app.exerciseRows.element(boundBy: 0).tap()
            XCTAssertTrue(sets.appears(), "Tapping a row opened no sheet")
            // The sheet's, not the workout's ••• in the bar behind it, also More.
            app.buttons["exerciseSheet.more"].tap()
            let customize = app.buttons["Customize…"]
            XCTAssertTrue(customize.appears(), "The More menu offers no Customize…")
            XCTAssertTrue(app.buttons["Remove"].exists, "The More menu offers no Remove")
            customize.tap()
            let name = app.textFields["customize.name"]
            XCTAssertTrue(name.appears(), "Customize… opened no form")
            XCTAssertEqual(
                name.value as? String,
                "Barbell bench press",
                "A built-in's form doesn't open with its name",
            )
            // Clear is below the sheet's fold, out of the tree until the form scrolls to it.
            let form = app.collectionViews.containing(.textField, identifier: "customize.name")
            form.firstMatch.swipeUp()
            XCTAssertTrue(clear.appears(), "A built-in's form doesn't end in Clear customizations")
            XCTAssertFalse(clear.isEnabled, "Clear customizations is enabled with nothing changed")
            XCTAssertFalse(app.buttons["Delete exercise"].exists, "A built-in's form offers Delete")
        }
        XCTContext.runActivity(named: "Clear customizations asks, then puts it back") { _ in
            app.buttons["Muscle groups, Chest"].tap()
            let arms = app.buttons["Arms"]
            XCTAssertTrue(arms.appears(), "Muscle groups opened no list")
            arms.tap()
            XCTAssertTrue(reading(arms.isSelected, becoming: true, within: 2), "Arms isn't checked")
            app.tapBack()
            let groups = app.buttons["Muscle groups, Arms, chest"]
            XCTAssertTrue(groups.appears(), "The form doesn't read the new group")
            // Kind, a menu above Measure.
            app.buttons["Kind, Strength"].tap()
            let conditioning = app.buttons["Conditioning"]
            XCTAssertTrue(conditioning.appears(), "Kind opened no menu")
            conditioning.tap()
            XCTAssertTrue(app.buttons["Kind, Conditioning"].appears(), "Kind doesn't read it")
            XCTAssertTrue(reading(clear.isEnabled, becoming: true, within: 2), "Clear stayed off")
            clear.tap()
            let message = app.answerAlert(
                "Clear your customizations to Barbell bench press?",
                with: "Clear customizations",
            )
            XCTAssertTrue(message.contains("Arms added"), "The question doesn't say what changed")
            XCTAssertTrue(
                message.contains("Kind set to Conditioning"),
                "The question doesn't name the kind",
            )
            XCTAssertTrue(app.buttons["Muscle groups, Chest"].appears(), "Clear left Arms")
            XCTAssertTrue(app.buttons["Kind, Strength"].appears(), "Clear left the kind")
            XCTAssertFalse(
                reading(clear.isEnabled, becoming: false, within: 2),
                "Clear customizations is enabled once cleared",
            )
            app.tapBack()
            XCTAssertTrue(sets.appears(), "Back didn't come to the row's sheet")
            app.buttons["Close"].tap()
            XCTAssertTrue(sets.disappears(), "Close left the sheet up")
        }
    }

    /// A name typed in Customize, with the keyboard still up, is kept when the app is left and
    /// ended: Home ends no edit, so only the save as the app leaves keeps it. Clear then puts the
    /// shipped name back for the steps after. Which names can be saved is
    /// `CreatedExercise.canAdd`'s rule (`CreatedExerciseTests`); only the running app leaves the
    /// front.
    func customizedNameSurvivesLeaving(in app: XCUIApplication) {
        let name = app.textFields["customize.name"]
        let renamed = "Barbell bench press at home"
        let openCustomize = {
            app.exerciseRows.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["Sets"].appears(), "Tapping a row opened no sheet")
            app.buttons["exerciseSheet.more"].tap()
            app.buttons["Customize…"].tap()
            XCTAssertTrue(name.appears(), "Customize… opened no form")
        }
        XCTContext.runActivity(named: "A name typed in Customize survives leaving") { _ in
            openCustomize()
            // The name trails its row, so a tap at the field's end puts the caret after it.
            name.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap()
            XCTAssertTrue(app.keyboards.element.appears(), "Tapping the name started no edit")
            name.typeText(" at home")
            XCTAssertEqual(name.value(becoming: renamed), renamed)
            // Home with the keyboard still up, then ended.
            app.relaunch()
            openCustomize()
            XCTAssertEqual(name.value(becoming: renamed), renamed, "The typed name was lost")
        }
        XCTContext.runActivity(named: "Clear puts the shipped name back") { _ in
            let form = app.collectionViews.containing(.textField, identifier: "customize.name")
            form.firstMatch.swipeUp()
            app.buttons["Clear customizations"].tap()
            app.answerAlert(
                "Clear your customizations to Barbell bench press?",
                with: "Clear customizations",
            )
            XCTAssertEqual(name.value(becoming: "Barbell bench press"), "Barbell bench press")
            app.tapBack()
            app.buttons["Close"].tap()
            XCTAssertTrue(app.buttons["Sets"].disappears(), "Close left the sheet up")
            XCTAssertEqual(app.workoutTitle.value(becoming: "Chest"), "Chest")
            XCTAssertEqual(app.exerciseNames, ["Barbell bench press"], "Clear left the row's name")
        }
    }

    /// In Add exercise, holding a row opens the system's context menu instead of adding it: a
    /// built-in's offers Customize… alone, which pushes its form, and back finds the list. A
    /// created one's menu, which adds Delete, is `RowDragUITests`', on the exercise its Create
    /// made.
    func builtInHoldMenuCustomizes(in app: XCUIApplication) {
        let name = app.textFields["customize.name"]
        let customize = app.buttons["Customize…"]
        let count = app.exerciseRows.count
        XCTContext.runActivity(named: "A built-in's hold menu offers Customize… alone") { _ in
            _ = app.openPicker()
            let first = app.pickerRows.firstMatch
            XCTAssertTrue(first.appears(), "Add exercise lists nothing")
            XCTAssertTrue(first.settles(), "The row kept moving")
            let label = first.label
            first.holdForMenu()
            XCTAssertTrue(customize.appears(), "Holding a row opened no menu")
            XCTAssertFalse(
                app.buttons["picker.menu.delete"].exists,
                "A built-in's hold menu offers Delete",
            )
            customize.tap()
            XCTAssertTrue(name.appears(), "Customize… opened no form")
            let exercise = name.value as? String ?? ""
            XCTAssertTrue(label.hasPrefix(exercise), "The form isn't the held row's exercise")
            app.tapBack()
            XCTAssertTrue(first.appears(), "Back didn't come to the list")
            XCTAssertEqual(app.exerciseRows.count, count, "The hold added the exercise")
            let close = app.buttons["Close"]
            XCTAssertTrue(close.settles(), "Close kept moving")
            close.tap()
            XCTAssertTrue(close.disappears(), "Close left the picker up")
        }
    }

    /// An exercise created here is deleted from the form its hold menu's Customize… pushes
    /// inside Add exercise: the form goes back to the list, still searched, and only then does
    /// the row leave it, the name free to create again, and its row leave the workout. Only the
    /// running app shows the sheet's own navigation popping under an alert's answer; the hold
    /// menu's Delete (`RowDragUITests`) and the row's sheet (`deleteCreatedEmptiesWorkout`)
    /// close nothing or a whole sheet.
    func customizeInPickerDeletes(in app: XCUIApplication) {
        let count = app.exerciseRows.count
        _ = app.openPicker()
        createdSheetSwipesDown(in: app, from: count)
        XCTContext.runActivity(named: "Customize… in Add exercise deletes a created one") { _ in
            let search = app.openPicker()
            app.search(for: "zq")
            let row = app.pickerRows["Zq"]
            XCTAssertTrue(row.appears(), "The created exercise isn't in the list")
            XCTAssertTrue(row.settles(), "The created exercise's row kept moving")
            row.holdForMenu()
            let customize = app.buttons["Customize…"]
            XCTAssertTrue(customize.appears(), "Holding the row opened no menu")
            customize.tap()
            let name = app.textFields["customize.name"]
            XCTAssertTrue(name.appears(), "Customize… opened no form")
            let delete = app.buttons["Delete exercise"]
            XCTAssertTrue(delete.appears(), "The form has no Delete exercise")
            XCTAssertTrue(delete.settles(), "Delete exercise kept moving")
            delete.tap()
            app.answerAlert("Delete Zq?", with: "Delete exercise")
            XCTAssertTrue(name.disappears(), "Delete left the form up")
            XCTAssertTrue(search.exists, "Delete closed Add exercise with the form")
            // The row leaves a rest after the list is back.
            XCTAssertTrue(row.disappears(within: 4), "The deleted exercise is still listed")
            XCTAssertTrue(app.buttons["picker.create"].appears(), "Its name isn't free again")
            search.tap()
            let close = app.buttons["Close"]
            XCTAssertTrue(close.settles(), "Close kept moving")
            close.tap()
            XCTAssertTrue(close.disappears(), "Close left the picker up")
            XCTAssertEqual(
                app.exerciseCount(becoming: count),
                count,
                "The deleted exercise's row stayed",
            )
        }
        workoutsListsChestAsItWas(in: app)
    }

    /// Once the created exercise is deleted, Workouts still lists the one workout by its first
    /// name, and its row pushes it with the exercise it had before.
    private func workoutsListsChestAsItWas(in app: XCUIApplication) {
        XCTContext.runActivity(named: "The delete leaves Workouts and the workout alone") { _ in
            app.openDrawer(andTap: "Workouts")
            XCTAssertEqual(reading(app.workoutRowLabels, becoming: ["Chest"], within: 2), ["Chest"])
            app.listedWorkout(named: "Chest").tap()
            let title = app.workoutTitle
            XCTAssertEqual(title.value(becoming: "Chest"), "Chest", "The row pushed no workout")
            XCTAssertEqual(app.exerciseNames, ["Barbell bench press"])
        }
    }

    /// From Add exercise's list, Create "Zq" on a workout of `count` rows: the sheet closes, the
    /// row goes in, and its own sheet opens on Customize; a swipe down closes it, the row kept.
    private func createdSheetSwipesDown(in app: XCUIApplication, from count: Int) {
        XCTContext.runActivity(named: "Create's sheet swipes down, leaving its row") { _ in
            app.search(for: "zq")
            let create = app.buttons["picker.create"]
            XCTAssertTrue(create.appears(), "The search offered no Create")
            create.tap()
            let name = app.textFields["customize.name"]
            XCTAssertTrue(app.createdSheetOpens(), "The created row's sheet isn't on Customize")
            XCTAssertEqual(app.exerciseRows.count, count + 1, "Create added no row")
            app.swipeSheetDown(titled: "Customize")
            XCTAssertTrue(name.disappears(), "A swipe down left the sheet up")
            XCTAssertEqual(app.exerciseRows.count, count + 1, "The swipe down took the row")
        }
    }
}
