import XCTest

/// The app at the largest accessibility text size, in two tests of one launch each, so each
/// fits the UI test budget: a seeded workout, the drawer, Workouts, Log, and the filters, and
/// a new workout's title, rows, and picker.
///
/// The title wraps here. VoiceOver frames the field,
/// so every line it shows, the default drawn behind an empty field included, has to sit inside
/// the field's frame. Lines are read from the pixels between the bar and a line's height below
/// the field, where nothing else is drawn on a new workout. Where
/// the `_` draws on a wrapped name is snapshot-tested.
///
/// `nonisolated` because XCTestCase's initializers are; the tests drive the UI on the main actor.
final nonisolated class TitleWrappingUITests: XCTestCase {
    /// Three lines at AX5.
    private static let threeLines = "Hot beat drills and abs"

    static let largestTextSize = "UICTContentSizeCategoryAccessibilityXXXL"
    /// How far below the field the lines are read: more than a line of the title at AX5.
    private static let spill: CGFloat = 80

    /// A seeded workout started and relaunched, with the drawer and Workouts audited on the way
    /// to it and Log on the way back, then Add exercise's filters on a new workout pushed from
    /// Workouts.
    @MainActor
    func testWorkoutAndFiltersAtLargestTextSize() throws {
        let app = XCUIApplication()
        try liveWorkoutAtAX5(in: app)
        try logAtAX5(in: app)
        app.pushNewWorkout()
        _ = app.openPicker()
        try filterAtAX5(in: app)
        try offersAtAX5(in: app)
    }

    @MainActor
    func testWrappedTitleAtLargestTextSize() throws {
        let app = XCUIApplication()
        let title = app.launchNewWorkout(textSize: Self.largestTextSize)
        let keyboard = app.keyboards.element

        try XCTContext.runActivity(named: "The field covers the wrapped default") { _ in
            try assertLinesInsideField(title, lines: 2, "default at rest")
            title.tap()
            XCTAssertTrue(keyboard.appears())
            try assertLinesInsideField(title, lines: 2, "default, editing")
        }

        try XCTContext.runActivity(named: "The field covers a long name while editing") { _ in
            title.typeText(Self.threeLines)
            XCTAssertEqual(title.value(becoming: Self.threeLines), Self.threeLines)
            try assertLinesInsideField(title, lines: 3, "long name, editing")
        }
        XCTContext.runActivity(named: "A tap on line 2 puts the caret there") { _ in
            // "Hot beat" / "drills and" / "abs": a tap at the start of line 2 is before drills.
            let field = title.frame
            title.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 4, dy: field.height / 2)).tap()
            title.typeText("X")
            let moved = "Hot beat Xdrills and abs"
            XCTAssertEqual(title.value(becoming: moved), moved)
            title.typeText(XCUIKeyboardKey.delete.rawValue)
            XCTAssertEqual(title.value(becoming: Self.threeLines), Self.threeLines)
        }

        try XCTContext.runActivity(named: "The field covers a long name") { _ in
            returnLeavesEverythingInPlace(title, keyboard: keyboard)
            XCTAssertEqual(title.value as? String, Self.threeLines)
            try assertLinesInsideField(title, lines: 3, "long name at rest")
        }

        try XCTContext.runActivity(named: "A cleared name restores the wrapped default") { _ in
            title.tap()
            XCTAssertTrue(keyboard.appears())
            // The app moves the caret to the end after focus lands, which can come after keys
            // sent at once.
            let field = title.frame
            _ = try Ink.withCursor { try read(field) } until: { ink, cursor in
                ink.missAtEnd(cursor)
            }
            // Deleting from the end, not ⌘A: on Xcode Cloud, ⌘A sent here hid the keyboard and
            // selected nothing.
            let delete = XCUIKeyboardKey.delete.rawValue
            title.typeText(String(repeating: delete, count: Self.threeLines.count))
            XCTAssertEqual(title.value(becoming: "New workout"), "New workout")
            try assertLinesInsideField(title, lines: 2, "cleared, editing")
            returnLeavesEverythingInPlace(title, keyboard: keyboard)
            XCTAssertEqual(title.value as? String, "New workout")
            try assertLinesInsideField(title, lines: 2, "cleared, at rest")
        }

        try auditRowsAndPicker(in: app)
        assertLastRowClearsAddAtTheEnd(in: app)
        dragARowAtAX5(in: app)
        try supersetAtAX5(in: app)
    }

    /// The last row held and dragged above the one before it moves there at this size: the
    /// rows are the stretch, the exercise Create made in the picker, and the bench press, and
    /// the list rests at its end, the first row under the bar.
    @MainActor
    private func dragARowAtAX5(in app: XCUIApplication) {
        XCTContext.runActivity(named: "A row drags at the largest text size") { _ in
            let rows = app.exerciseRows
            let (first, last) = (rows.element(boundBy: 1), rows.element(boundBy: 2))
            // Its card's top, half the held row's height above the finger, clears the first
            // row's middle. Kept below the bar, where a release would put it back.
            let bar = app.navigationBars.firstMatch.frame.maxY
            let target = app.point(x: last.frame.midX, y: max(first.frame.midY, bar + 70))
            last.center.holdAndDrag(to: target)
            let moved = ["Kneeling hip flexor stretch", "Dumbbell bench press", "Curlz"]
            XCTAssertEqual(reading(app.exerciseNames, becoming: moved, within: 2), moved)
            attach(named: "reorder-ax5")
        }
    }

    /// Two rows joined by a node's drag at this size, and the audit with a superset on screen.
    @MainActor
    private func supersetAtAX5(in app: XCUIApplication) throws {
        let name = "A node joins two rows at AX5, and passes the audit"
        try XCTContext.runActivity(named: name) { _ in
            let rows = app.exerciseRows
            let (first, last) = (rows.element(boundBy: 1), rows.element(boundBy: 2))
            // The upper row's middle can be under the bar here, so the drag goes up from the
            // last.
            let bar = app.navigationBars.firstMatch.frame.maxY
            last.nodePoint.holdAndDrag(to: app.point(x: 22, y: max(first.frame.midY, bar + 40)))
            XCTAssertEqual(app.supersets(becoming: ".AA"), ".AA")
            // Back at the top, as the rows' audit above was: the bar's small title, shown only
            // scrolled, doesn't scale, which the audit reports.
            app.scrollToTop(titled: app.workoutTitle.value as? String ?? "")
            attach(named: "superset-ax5")
            try app.performAccessibilityAudit(for: [.dynamicType, .textClipped])
        }
    }

    /// The audit, passing over what is in the navigation bar: the bar caps its text, End and
    /// the small title, at a size of its own, and shows the large content viewer on a long press
    /// instead. In a workout the list lands with the title under the bar, where its small copy
    /// shows cut short.
    /// Passed over as well, any text labeled one of `systemTexts`, such as a dialog's title,
    /// which the system caps the same way, and with `unnamedChrome`, the fixed size the audit
    /// flags with no element named, which Add exercise's glass buttons draw once its bar shows,
    /// and End's alert its buttons.
    /// A flagged element gone by the time it is read, or one XCTest cannot find at all, fails
    /// the test, saying so (`failUnread`).
    @MainActor
    func auditBelowTheBar(
        in app: XCUIApplication,
        systemTexts: [String] = [],
        unnamedChrome: Bool = false,
    ) throws {
        // The small title on two lines is 1.5 pt taller than the bar on each side, still in view.
        let bar = app.navigationBars.firstMatch.frame.insetBy(dx: 0, dy: -2)
        try app.performAccessibilityAudit(for: [.dynamicType, .textClipped]) { issue in
            guard let element = issue.element else {
                if unnamedChrome {
                    return issue.auditType == .dynamicType
                }
                self.failUnread(issue, in: app, "an element XCTest could not find")
                return true // Failed once already, by failUnread.
            }
            // Existence is read first: a frame read on a gone element fails on its own, with
            // XCTest's lookup message, which does not say the audit flagged it.
            guard element.exists else {
                self.failUnread(issue, in: app, "an element that was gone when read")
                return true // Failed once already, by failUnread.
            }
            return bar.contains(element.frame) || systemTexts.contains(element.label)
        }
    }

    /// Fails for an issue whose element, as `what` says, could not be read, with the audit's
    /// description, the app's tree, and a screenshot.
    @MainActor
    private func failUnread(
        _ issue: XCUIAccessibilityAuditIssue,
        in app: XCUIApplication,
        _ what: String,
    ) {
        XCTFail(
            "The audit flagged \(what): "
                + "\(issue.compactDescription); \(issue.detailedDescription)",
        )
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "audit-gone-tree"
        add(tree)
        attach(named: "audit-gone")
    }

    /// Rows, a row's sheet with a stepper open, and the picker, with results and narrowed down
    /// to its one Create row, pass the audit at this text size.
    @MainActor
    private func auditRowsAndPicker(in app: XCUIApplication) throws {
        let name = "A sheet and the picker at AX5 pass the audit"
        try XCTContext.runActivity(named: name) { _ in
            app.addExercise("Kneeling hip flexor stretch", searching: "kneel")
            XCTAssertTrue(app.buttons["Start"].appears())
            attach(named: "rail-ax5")
            // The rows are audited at AX5 later, once a node has joined two.
            app.exerciseRows.firstMatch.tap()
            let time = app.buttons["Time"]
            XCTAssertTrue(time.appears(), "Tapping a row opened no sheet")
            // Expanded before the row opens: in a sheet below its large height, a grown one
            // included, the audit reports the open row's value as clipped, though it draws in
            // full. Opened first, the row grows the sheet, and a tap on the grabber after it
            // races the growth, or takes the grown sheet back to half.
            attach(named: "sheet-ax5")
            let grabber = app.buttons["Sheet Grabber"]
            grabber.tap()
            XCTAssertEqual(grabber.value(becoming: "Expanded"), "Expanded")
            time.tap()
            XCTAssertTrue(app.buttons["Increase"].appears(), "Tapping Time opened no stepper")
            app.buttons["Variable"].tap()
            let first = app.descendants(matching: .any)["Set 1"]
            XCTAssertTrue(first.appears(), "Variable opened no line for each set")
            attach(named: "sheet-expanded-ax5")
            // The sheet's title is in its bar, which caps it as it does the system's.
            try auditBelowTheBar(in: app, systemTexts: ["Kneeling hip flexor stretch"])
            app.buttons["Close"].tap()
            XCTAssertTrue(time.disappears(), "Close left the sheet up")
            _ = app.openPicker()
            attach(named: "picker-ax5")
            // Its filters at this size are `testWorkoutAndFiltersAtLargestTextSize`'.
            app.search(for: "curl")
            XCTAssertTrue(app.pickerRows["Biceps curl, Dumbbells"].appears())
            let created = app.searchForNothing(extending: "curl")
            attach(named: "picker-create-only-ax5")
            try app.performAccessibilityAudit(for: [.dynamicType, .textClipped])
            // The open search's field covers Close, out of VoiceOver's reach.
            XCTAssertFalse(app.buttons["Close"].exists, "VoiceOver reaches Close under the search")
            try auditCustomizeForm(in: app, named: created)
        }
    }

    /// Customize, which the created row's sheet opens on after Create, passes the audit at this
    /// text size, where the name wraps under its label; back and Close then leave the workout
    /// with the row in, as the next check expects it. No cheaper tier reaches the form: it is
    /// the app's, composed of system rows on the sheet's stack. Its checklists are not audited
    /// here, to keep the UI tests in their budget.
    @MainActor
    private func auditCustomizeForm(in app: XCUIApplication, named created: String) throws {
        let create = app.buttons["picker.create"]
        XCTAssertTrue(create.settles(), "Create is still moving")
        create.tap()
        let name = app.descendants(matching: .any)["customize.name"]
        XCTAssertTrue(app.createdSheetOpens(), "The created row's sheet isn't on Customize")
        XCTAssertEqual(name.value as? String, created, "Create's name isn't the search capitalized")
        attach(named: "customize-form-ax5")
        try auditBelowTheBar(in: app)
        // The sheet's: the workout, pushed from Workouts, has a back button of its own.
        app.navigationBars["Customize"].buttons["BackButton"].tap()
        let sets = app.buttons["Sets"]
        XCTAssertTrue(sets.appears(), "Back did not come to the row's values")
        app.buttons["Close"].tap()
        XCTAssertTrue(sets.disappears(), "Close left the sheet up")
    }

    /// At this size the second row goes in under Add exercise's +, so an add has to scroll to
    /// the end of the list, where the last row clears the + with the screen's spacing to spare.
    @MainActor
    private func assertLastRowClearsAddAtTheEnd(in app: XCUIApplication) {
        let name = "At the end of a long list, the last row clears Add exercise's +"
        XCTContext.runActivity(named: name) { _ in
            app.addExercise("Dumbbell bench press, Bench, dumbbells", searching: "bench")
            XCTAssertTrue(app.lastRowClearsAddExercise(), "The add left the row under the +")
            attach(named: "rail-after-add-ax5")
            // The last row: the first, its plan making it taller, has its middle under the bar.
            app.lastExerciseRow.swipeOpen()
            XCTAssertTrue(app.buttons["Remove"].appears(), "A swipe did not open the row")
            app.swipeUp()
            XCTAssertTrue(app.buttons["Remove"].disappears(), "A scroll left the row open")
            app.swipeUp()
            XCTAssertTrue(app.buttons["Start"].appears())
            attach(named: "rail-end-ax5")
            // 16pt, the screen's spacing, give or take rounding.
            XCTAssertGreaterThanOrEqual(
                app.buttons["Add exercise"].frame.minY - app.lastExerciseRow.frame.maxY,
                15.5,
                "The last row does not clear the + with room to spare",
            )
        }
    }

    /// Return ends the edit, and the title stays where it was: only the keyboard moves.
    @MainActor
    private func returnLeavesEverythingInPlace(
        _ title: XCUIElement,
        keyboard: XCUIElement,
        line: UInt = #line,
    ) {
        let before = [title.frame]
        title.typeText("\n")
        XCTAssertTrue(keyboard.disappears(), "Return did not end the edit", line: line)
        XCTAssertEqual(
            watchFrames(of: [title], for: RenameUITests.endedEditWindow),
            before,
            "Ending the edit moved the title",
            line: line,
        )
    }

    /// Every line of text read around the field lies inside it.
    @MainActor
    private func assertLinesInsideField(
        _ title: XCUIElement,
        lines expected: Int,
        _ label: String,
        line: UInt = #line,
    ) throws {
        let field = title.frame
        // The value can change a frame before the lines are drawn.
        let ink = try reading(read(field), until: { $0.lines.count == expected }, within: 2)
        defer { attach(ink.shot.screenshot, named: label) }
        // The strip was placed by the frame read before the shot.
        XCTAssertEqual(title.frame, field, "\(label): the field moved while read", line: line)
        XCTAssertEqual(ink.lines.count, expected, "\(label): line count", line: line)
        for (index, text) in ink.lines.enumerated() {
            XCTAssertGreaterThanOrEqual(
                text.points.lowerBound,
                field.minY - 1,
                "\(label): line \(index + 1) starts above the field \(field)",
                line: line,
            )
            XCTAssertLessThanOrEqual(
                text.points.upperBound,
                field.maxY + 1,
                "\(label): line \(index + 1) ends below the field \(field)",
                line: line,
            )
        }
    }

    /// The ink in the field's column, from just under the bar down to `spill` below the field,
    /// far enough to take in a line drawn past its bottom. The strip starts above the field, on
    /// plain background.
    @MainActor
    private func read(_ field: CGRect) throws -> Ink {
        let top = field.minY - 16
        let bottom = field.maxY + Self.spill
        let strip = CGRect(x: field.minX, y: top, width: field.width, height: bottom - top)
        return try TitleShot().ink(in: strip, background: strip.origin)
    }
}
