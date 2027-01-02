import XCTest

/// A workout's sections with real touches over the scroll view: a row held and dragged across a
/// card's edge, a section made, named, removed, and filled through the menus, the keyboard, and
/// the picker, and where a log that leaves a card lands the list. Where a drag can land and
/// which section takes the row are unit-tested in the package (`RailCardTests`,
/// `WorkoutMoveTests`), as are where a section can start and what its removal leaves
/// (`WorkoutSectionTests`) and how far the list goes (`ListLandingTests`), and the cards are
/// snapshot-tested (`RailCardSnapshotTests`); this checks that the gestures, the system's menus
/// and keyboard, and the scroll view reach them.
///
/// `nonisolated` because XCTestCase's initializers are; the test drives the UI on the main actor.
final nonisolated class SectionsUITests: XCTestCase {
    private static let first = "Before anyone else is up"
    private static let second = "Heavy"
    private static let unnamed = "Section"

    @MainActor
    func testSections() {
        let app = XCUIApplication()
        app.launchSeeding(
            ["push-up", "bodyweight-squat", "dumbbell-bench-press", "barbell-row", "biceps-curl"],
            arguments: ["-seedSets", "1", "-seedSections", "2:\(Self.first)|2:\(Self.second)|1:"],
        )
        aRowCrossesAnEdge(in: app)
        newSectionIsNamedFromAChip(in: app)
        removeSectionLeavesItsRows(in: app)
        addSectionIsFilledFromItsOwnRow(in: app)
        aLogLandsTheNextCard(in: app)
    }

    /// Every drag here begins as a hold that opens the row's menu.
    @MainActor
    func testDraggingFromTheMenu() {
        let app = XCUIApplication()
        app.launchSeeding(
            ["push-up", "bodyweight-squat", "dumbbell-bench-press"],
            arguments: [
                "-seedSets",
                "1",
                "-seedSections",
                "2:\(Self.first)|1:\(Self.second)|0:Later",
            ],
        )
        let rows = app.exerciseRows
        func drag(_ index: Int, toY y: CGFloat) {
            let row = rows.element(boundBy: index)
            row.center.holdAndDrag(to: row.center.besideMenu(down: y - row.frame.midY))
        }
        XCTContext.runActivity(named: "A hold in a card opens the row's menu") { _ in
            rows.element(boundBy: 1).center.press(forDuration: 1)
            XCTAssertTrue(app.buttons["Customize…"].appears(), "The hold opened no menu")
            XCTAssertTrue(createSectionItem(in: app).exists, "The menu has no Create section")
            attach(named: "sections-menu")
            app.point(x: 20, y: app.frame.maxY - 20).tap()
            XCTAssertTrue(app.buttons["Customize…"].disappears(), "The menu stayed up")
        }
        XCTContext.runActivity(named: "A row moves within its card") { _ in
            let below = rows.element(boundBy: 1).frame
            drag(0, toY: below.midY + 0.2 * below.height)
            expect([
                Self.first, "Bodyweight squat", "Push-up",
                Self.second, "Dumbbell bench press", "Later",
            ], in: app)
        }
        XCTContext.runActivity(named: "A card's only row leaves it empty") { _ in
            let above = rows.element(boundBy: 1).frame
            drag(2, toY: above.maxY + 0.3 * above.height)
            expect([
                Self.first, "Bodyweight squat", "Push-up", "Dumbbell bench press",
                Self.second, "Later",
            ], in: app)
            attach(named: "sections-emptied")
        }
        XCTContext.runActivity(named: "A row fills an empty card") { _ in
            // The nearer one: straight on to the other, the finger goes through the menu, which
            // picks from it.
            let empty = app.buttons.matching(identifier: "section.add").firstMatch
            drag(2, toY: empty.frame.midY)
            expect([
                Self.first, "Bodyweight squat", "Push-up",
                Self.second, "Dumbbell bench press", "Later",
            ], in: app)
            attach(named: "sections-filled")
        }
    }

    /// The first card's last row, held and let go just under the second card's name, is the
    /// second card's first.
    @MainActor
    private func aRowCrossesAnEdge(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A row dragged across a card's edge joins that card") { _ in
            expect([
                Self.first, "Push-up", "Bodyweight squat",
                Self.second, "Dumbbell bench press", "Barbell row",
                Self.unnamed, "Biceps curl",
            ], in: app)
            let row = app.exerciseRows.element(boundBy: 1)
            let head = heading(Self.second, in: app).frame
            row.center.holdAndDrag(to: row.center.besideMenu(down: head.midY - row.frame.midY))
            expect(Self.crossed, in: app)
            attach(named: "sections-dragged")
        }
    }

    private static let crossed = [
        first, "Push-up",
        second, "Bodyweight squat", "Dumbbell bench press", "Barbell row",
        unnamed, "Biceps curl",
    ]

    /// A row's menu's Create section, and not the button under the cards, which reads the same.
    @MainActor
    private func createSectionItem(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(
            format: "label == 'Create section' AND identifier != 'workout.addSection'",
        )).element
    }

    /// Through the sheet's menu, the sheet going, and the keyboard coming with the names on it.
    @MainActor
    private func newSectionIsNamedFromAChip(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "Create section brings the keyboard, and a chip names it") { _ in
                app.exerciseRows.element(boundBy: 3).tap()
                let more = app.buttons["exerciseSheet.more"]
                XCTAssertTrue(more.appears(), "Tapping a row opened no sheet")
                more.tap()
                createSectionItem(in: app).tap()
                nameIsBeingTyped(in: app)
                // Which the keyboard corrects to "The" as the field lets go.
                for key in ["T", "e", "h"] {
                    app.keys[key].tap()
                }
                app.buttons["Finisher"].tap()
                XCTAssertTrue(app.keyboards.element.disappears(), "A chip left the keyboard up")
                expect([
                    Self.first, "Push-up",
                    Self.second, "Bodyweight squat", "Dumbbell bench press",
                    "Finisher", "Barbell row",
                    Self.unnamed, "Biceps curl",
                ], in: app)
                attach(named: "sections-new")
            }
    }

    @MainActor
    private func removeSectionLeavesItsRows(in app: XCUIApplication) {
        XCTContext.runActivity(named: "Remove section leaves its rows in the card above") { _ in
            app.buttons.matching(identifier: "section.more").element(boundBy: 2).tap()
            app.buttons["Remove section"].tap()
            expect(Self.crossed, in: app)
            attach(named: "sections-removed")
        }
    }

    @MainActor
    private func addSectionIsFilledFromItsOwnRow(in app: XCUIApplication) {
        XCTContext
            .runActivity(named: "An empty section is named, and its own row fills it") { _ in
                app.buttons["workout.addSection"].tap()
                nameIsBeingTyped(in: app)
                app.typeText("Later\n")
                XCTAssertTrue(app.keyboards.element.disappears(), "Return left the keyboard up")
                app.buttons["section.add"].tap()
                let pick = app.pickerRows["Arm circles backward"]
                XCTAssertTrue(pick.appears(), "The card's Add exercise opened no picker")
                pick.tap()
                expect(Self.crossed + ["Later", "Arm circles backward"], in: app)
                attach(named: "sections-added")
            }
    }

    /// The first card's one set logged, the next card's first exercise is current with that
    /// card's name in view above it, under the bar.
    @MainActor
    private func aLogLandsTheNextCard(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A log out of a card lands on the next one's name") { _ in
            app.buttons["Start"].tap()
            app.tapWorkoutKey(reading: "Log set")
            let current = app.exerciseRows.element(boundBy: 1)
            let label = reading(current.label, until: { $0.contains("Set 1 of 1") }, within: 4)
            XCTAssertTrue(
                label.hasPrefix("Bodyweight squat, Set 1 of 1"),
                "The next card's first exercise isn't the current one: \(label)",
            )
            XCTAssertTrue(current.settles(), "The list kept moving")
            let head = heading(Self.second, in: app).frame
            XCTAssertGreaterThanOrEqual(
                head.minY,
                app.navigationBars.firstMatch.frame.maxY,
                "The next card's name is under the bar",
            )
            XCTAssertLessThanOrEqual(
                head.maxY,
                current.frame.minY,
                "The next card's name isn't above its exercise",
            )
            XCTAssertFalse(app.buttons["section.more"].exists, "A card has its menu in a workout")
            attach(named: "sections-next-card")
        }
    }

    /// A section's name has the caret, and is in view over the keyboard.
    @MainActor
    private func nameIsBeingTyped(in app: XCUIApplication) {
        let keyboard = app.keyboards.element
        XCTAssertTrue(keyboard.appears(within: 3), "The new section brought no keyboard")
        // In the tree only while it is typed in.
        let name = app.descendants(matching: .any).matching(identifier: "section.name").firstMatch
        XCTAssertTrue(name.appears(), "The keyboard isn't the new section's name's")
        XCTAssertTrue(name.settles(), "The name kept moving")
        XCTAssertLessThan(name.frame.maxY, keyboard.frame.minY, "The name is under the keyboard")
    }

    @MainActor
    private func heading(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label == %@", Self.headingID, name))
            .firstMatch
    }

    private static let headingID = "section.heading"

    /// Waits for the sections' names and the exercises', top to bottom, to be `expected`, each
    /// read up to its first comma.
    @MainActor
    private func expect(
        _ expected: [String],
        in app: XCUIApplication,
        line: UInt = #line,
    ) {
        func order() -> [String] {
            app.snapshots {
                [XCUIApplication.exerciseRowID, Self.headingID].contains($0.identifier)
            }
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { String($0.label.prefix { $0 != "," }) }
        }
        XCTAssertEqual(
            reading(order(), becoming: expected, within: AddTiming.landed + 2),
            expected,
            line: line,
        )
    }
}
