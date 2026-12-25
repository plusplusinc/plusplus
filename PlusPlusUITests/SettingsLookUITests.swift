import XCTest

/// Settings, open with Automatic on, keeps to the phone's light or dark as the phone changes.
/// Only the running app shows it: the system tells the window's scene, and the sheet reads the
/// screen.
final nonisolated class SettingsLookUITests: XCTestCase {
    @MainActor
    func testAutomaticFollowsThePhoneWithSettingsOpen() {
        let device = XCUIDevice.shared
        let before = device.appearance
        defer { device.appearance = before }
        device.appearance = .light
        let app = XCUIApplication()
        _ = app.launchNewWorkout(arguments: ["-appearance-automatic", "YES"])
        app.buttons["Menu"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.settles(), "Settings kept moving")
        settings.tap()

        let (light, dark) = (app.buttons["Light"].firstMatch, app.buttons["Dark"].firstMatch)
        XCTAssertTrue(light.appears(), "Settings did not open")
        XCTAssertTrue(light.isSelected, "On a light phone, Light is not marked")
        // Dark, then back: one change behind, the sheet failed both ways.
        for (look, picture) in [(XCUIDevice.Appearance.dark, dark), (.light, light)] {
            device.appearance = look
            XCTAssertTrue(
                reading(picture.isSelected, becoming: true, within: 3),
                "The phone turned \(look == .dark ? "dark" : "light") and Settings did not",
            )
        }
        // Dark held on this light phone, then let go: the scene still says dark as Automatic turns
        // on.
        dark.tap()
        XCTAssertTrue(reading(dark.isSelected, becoming: true, within: 3), "Dark did not hold")
        app.switches["Automatic"].firstMatch.switches.firstMatch.tap()
        XCTAssertTrue(
            reading(light.isSelected, becoming: true, within: 3),
            "Automatic, turned on over Dark, did not go back to the phone's light",
        )
    }
}
