import XCTest

@MainActor
extension WorkoutDrawerUITests {
    /// From Customize of an exercise in no progression: its row opens Add to progression, whose
    /// pick turns into the card it joined; a row held and dragged there moves it, and the sheet
    /// stays where it is; a row swiped shows Remove, which takes the exercise's card with it. Back
    /// at the form, the row reads what it is in. Where an add lands, what a drop keeps, and the
    /// row's words are the package's (`ProgressionTests`); this holds the drag and the swipe
    /// against the scroll view and the sheet they are in, which only the running app has.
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
            let pushUps = app.buttons.matching(identifier: "progressions.row").firstMatch
            XCTAssertTrue(pushUps.appears() && pushUps.settles(), "No progression to join")
            pushUps.tap()
            let joined = [
                "1, Incline push-up", "2, Push-up", "3, Decline push-up", "4, Barbell bench press",
                "5, Ring push-up",
            ]
            XCTAssertEqual(rows(joined), joined, "The pick didn't turn into its card")
        }
        XCTContext
            .runActivity(named: "Held and dragged up the card, it moves, not the sheet") { _ in
                let grabber = app.buttons["Sheet Grabber"]
                let bench = app.otherElements["4, Barbell bench press"]
                XCTAssertTrue(bench.settles() && grabber.settles(), "The card kept moving")
                let top = grabber.frame.minY
                bench.press(forDuration: 0.8, thenDragTo: app.otherElements["2, Push-up"])
                let dropped = [
                    "1, Incline push-up", "2, Barbell bench press", "3, Push-up",
                    "4, Decline push-up",
                    "5, Ring push-up",
                ]
                XCTAssertEqual(rows(dropped), dropped, "The drop didn't move it")
                XCTAssertEqual(grabber.frame.minY, top, accuracy: 0.5, "The drag moved the sheet")
            }
        XCTContext.runActivity(named: "Swiped, Remove takes it out, and its card with it") { _ in
            app.otherElements["2, Barbell bench press"].swipeOpen()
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
