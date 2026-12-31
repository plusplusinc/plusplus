import XCTest

@MainActor
extension WorkoutDrawerUITests {
    /// Settings over the drawer, a sheet as tall as its rows: Reminders opens where it is and the
    /// sheet grows with it, its switch takes a tap the row behind it doesn't, another row closes
    /// it, a choice of Appearance reaches its row, and About pushes at the height the sheet stands
    /// at. The sheet's heights are the system's, and the switch lies over the row's own tap, so
    /// both show only in the running app; how each row looks is `SettingRowSnapshotTests`', and
    /// what a reminder does `WorkoutRemindersTests`'. The test's reminders have no phone behind
    /// them, so the switch goes back off.
    func settingsOpenInPlace(in app: XCUIApplication) {
        let close = app.buttons["Close"]
        let reminders = app.buttons["Reminders"]
        let appearance = app.buttons["Appearance"]
        XCTContext.runActivity(named: "Reminders opens in place, and Settings grows") { _ in
            openDrawer(in: app)
            let settings = app.buttons["Settings"]
            XCTAssertTrue(settings.settles(), "Settings kept moving")
            settings.tap()
            XCTAssertTrue(close.settles(), "Settings didn't open, or kept moving")
            let shut = close.frame.minY
            XCTAssertGreaterThan(shut, app.frame.height / 3, "Settings is taller than its rows")
            let names = ["Reminders", "Calendar sync", "Appearance", "Weight", "About"]
            let rows = app.snapshots { $0.elementType == .button && names.contains($0.label) }
            XCTAssertEqual(rows.map(\.label), names)
            XCTAssertEqual(reminders.value as? String, "Off, collapsed")
            reminders.tap()
            XCTAssertEqual(reminders.value(becoming: "Off, expanded"), "Off, expanded")
            XCTAssertTrue(close.settles(), "The sheet kept moving after Reminders opened")
            XCTAssertLessThan(close.frame.minY, shut, "The sheet did not grow with its row")
            app.switches["Reminders"].tap()
            XCTAssertEqual(reminders.value as? String, "Off, expanded", "The switch shut its row")
            attach(named: "settings-reminders")
        }
        XCTContext.runActivity(named: "Appearance closes Reminders, and takes a choice") { _ in
            appearance.tap()
            XCTAssertEqual(reminders.value(becoming: "Off, collapsed"), "Off, collapsed")
            // XCTest lists the picture's button under the element that reads for it.
            let automatic = app.buttons["Automatic"].firstMatch
            XCTAssertTrue(automatic.settles(), "The pictures kept moving after Appearance opened")
            automatic.tap()
            XCTAssertEqual(appearance.value(becoming: "Automatic, expanded"), "Automatic, expanded")
            attach(named: "settings-appearance")
        }
        XCTContext.runActivity(named: "About pushes without moving the sheet") { _ in
            XCTAssertTrue(close.settles(), "The sheet kept moving after the choice")
            let bar = close.frame.midY
            app.buttons["About"].tap()
            XCTAssertTrue(app.buttons["Privacy policy"].appears(), "About pushed no screen")
            let back = app.buttons["BackButton"]
            XCTAssertTrue(back.settles(), "About kept moving")
            XCTAssertEqual(back.frame.midY, bar, accuracy: 2, "The sheet moved as About pushed")
            app.tapBack()
            close.tap()
            XCTAssertTrue(close.disappears(), "Close left Settings up")
        }
    }

    func openDrawer(in app: XCUIApplication) {
        app.buttons["Menu"].tap()
        XCTAssertTrue(app.drawerTitle.appears(), "++ did not open the drawer")
        // The bars are hosted apart from the screen, and their controls leave the tree on their
        // own, so the drawer's buttons are read only once they have.
        XCTAssertTrue(app.buttons["Menu"].disappears(), "VoiceOver reaches ++ behind the drawer")
    }
}
