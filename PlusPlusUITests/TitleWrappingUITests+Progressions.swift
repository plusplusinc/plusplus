import XCTest

@MainActor
extension TitleWrappingUITests {
    /// An exercise's progressions at the largest text size pass the audit, from its hold menu in
    /// Add exercise, whose search is open on `typed`. The card's look at AX5 is
    /// `ProgressionCardSnapshotTests`'; the screen around it is the app's.
    func progressionsAtAX5(in app: XCUIApplication, after typed: String) throws {
        app.typeIntoSearch(
            String(repeating: XCUIKeyboardKey.delete.rawValue, count: typed.count) + "ring push",
        )
        let row = app.pickerRows["Ring push-up, Rings"]
        XCTAssertTrue(row.appears() && row.settles(), "Ring push-up isn't in the list")
        row.holdForMenu()
        let customize = app.buttons["Customize…"]
        XCTAssertTrue(customize.appears(), "Holding the row opened no menu")
        customize.tap()
        let progressions = app.buttons["Progressions, Push-ups"]
        XCTAssertTrue(app.textFields["customize.name"].appears(), "Customize… opened no form")
        app.swipeUp()
        XCTAssertTrue(progressions.appears() && progressions.settles(), "No Progressions row")
        progressions.tap()
        XCTAssertTrue(app.otherElements["1, Incline push-up"].appears(), "It opened no card")
        attach(named: "progressions-ax5")
        try auditBelowTheBar(in: app)
    }
}
