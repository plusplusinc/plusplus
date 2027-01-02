import XCTest

@MainActor
extension WorkoutDrawerUITests {
    /// From Customize of an exercise in no progression: its row opens Add to progression, where New
    /// progression's pick comes back to the card it made, in that screen's place, which once left
    /// the list it was picked from up; in that list again, the progression it is now in takes no
    /// tap; a row held and dragged there moves it, and the sheet
    /// stays where it is; a row swiped shows Remove, which takes the exercise's card with it. Back
    /// at the form, the row reads what it is in. Where an add lands, what a drop keeps, and the
    /// row's words are the package's (`ProgressionTests`); this holds the screens in the sheet's
    /// stack, and the drag and the swipe against the scroll view and the sheet they are in, which
    /// only the running app has.
    func progressionsEdit(in app: XCUIApplication) {
        let none = app.buttons["Progressions, None"]
        let rows = { (labels: [String]) in
            reading(app.progressionRowLabels, becoming: labels, within: 3)
        }
        XCTContext.runActivity(named: "In none, Progressions opens on what it can join") { _ in
            app.exerciseRows.element(boundBy: 0).tap()
            let more = app.buttons["exerciseSheet.more"]
            XCTAssertTrue(more.appears(), "Tapping a row opened no sheet")
            more.tap()
            app.buttons["Customize…"].tap()
            XCTAssertTrue(none.appears(), "The form doesn't say it is in no progression")
            none.tap()
            let new = app.buttons["New progression"]
            XCTAssertTrue(new.appears() && new.settles(), "It didn't open on Add to progression")
            new.tap()
            let other = app.pickerRows["Push-up"]
            XCTAssertTrue(other.appears() && other.settles(), "New progression opened no list")
            other.tap()
            let started = ["1, Push-up", "2, Barbell bench press"]
            XCTAssertEqual(rows(started), started, "The pick didn't come back to its card")
        }
        XCTContext.runActivity(named: "The one it is in, checked in the list, takes no tap") { _ in
            // Which are checked is the package's (`ProgressionListTests`); that a checked row
            // takes no tap is the list's own hit testing, which only the running app has.
            app.buttons["Add to progression"].tap()
            let list = app.navigationBars["Add to progression"]
            let checked = app.otherElements.matching(identifier: "progressions.row").firstMatch
            XCTAssertTrue(list.appears() && checked.settles(), "The pill opened no list")
            XCTAssertTrue(checked.isSelected, "The one it is in isn't checked")
            checked.tap()
            XCTAssertTrue(
                app.navigationBars["Progressions"].staysAway(),
                "A tap on the one it is in left the list",
            )
            // Back by hand where the list stayed, as it should; the tap has left it otherwise.
            if list.exists { list.buttons["BackButton"].tap() }
            XCTAssertTrue(app.buttons["Add to progression"].appears(), "Back didn't show the cards")
        }
        XCTContext
            .runActivity(named: "Held and dragged up the card, it moves, not the sheet") { _ in
                let grabber = app.buttons["Sheet Grabber"]
                let bench = app.otherElements["2, Barbell bench press"]
                XCTAssertTrue(bench.settles() && grabber.settles(), "The card kept moving")
                let top = grabber.frame.minY
                bench.press(forDuration: 0.8, thenDragTo: app.otherElements["1, Push-up"])
                let dropped = ["1, Barbell bench press", "2, Push-up"]
                XCTAssertEqual(rows(dropped), dropped, "The drop didn't move it")
                XCTAssertEqual(grabber.frame.minY, top, accuracy: 0.5, "The drag moved the sheet")
            }
        XCTContext.runActivity(named: "Swiped, Remove takes it out, and its card with it") { _ in
            app.otherElements["1, Barbell bench press"].swipeOpen()
            let remove = app.buttons["Remove"]
            XCTAssertTrue(remove.appears(), "The swipe showed no Remove")
            remove.tap()
            XCTAssertEqual(rows([]), [], "Its card stayed once it was out")
            XCTAssertTrue(app.buttons["Add to progression"].exists, "Nothing offers another")
            app.navigationBars["Progressions"].buttons["BackButton"].tap()
            XCTAssertTrue(none.appears(), "The form doesn't read it is in none again")
            app.navigationBars["Customize"].buttons["BackButton"].tap()
            app.buttons["Close"].tap()
            XCTAssertTrue(app.buttons["Close"].disappears(), "Close left the sheet up")
        }
    }
}

extension XCUIApplication {
    /// The labels of the rows in a page of progressions' cards, top to bottom.
    fileprivate var progressionRowLabels: [String] {
        snapshots(identified: "exercises.row").map(\.label)
    }
}
