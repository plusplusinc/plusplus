import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// Relaunches with the store not opening at launch or at the first Try again
    /// (`-failLaunches 2`): each shows Try again in place of the workout, opening none, and
    /// coming back to the app opens the store on the workout in progress, which the caller then
    /// checks
    /// is whole. What only the running app shows: the screen in the workout's place and its key's
    /// wire to opening again; that nothing is saved over the workout is the caller's check of it.
    func relaunchThroughFailedOpens(in app: XCUIApplication) {
        app.launchArguments += ["-failLaunches", "2"]
        let tryAgain = app.buttons["Try again"]
        app.relaunch(landingOn: tryAgain)
        XCTAssertFalse(app.workoutTitle.exists, "A store that didn't open opened a workout")
        tryAgain.tap()
        XCTAssertTrue(app.workoutTitle.staysAway(), "A failed Try again opened a workout")
        XCTAssertTrue(tryAgain.exists, "Try again went after a failed try")
        // Leaving the app and coming back tries again with no tap.
        XCUIDevice.shared.press(.home)
        app.activate()
    }
}
