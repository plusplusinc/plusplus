import XCTest

@MainActor
extension LiveWorkoutUITests {
    /// Relaunches with the launch read and Try again's first read failing
    /// (`-failLaunchReads 2`): each shows Try again in place of the workout, opening none, and
    /// the second Try again reads the workout in progress back, which the caller then checks is
    /// whole. What only the running app shows: the screen in the workout's place and its key's
    /// wire to a read again; that nothing is saved over the workout is the caller's check of it.
    func relaunchThroughFailedReads(in app: XCUIApplication) {
        app.launchArguments += ["-failLaunchReads", "2"]
        let tryAgain = app.buttons["Try again"]
        app.relaunch(landingOn: tryAgain)
        XCTAssertFalse(app.workoutTitle.exists, "A failed read opened a workout")
        tryAgain.tap()
        XCTAssertTrue(app.workoutTitle.staysAway(), "A failed Try again opened a workout")
        XCTAssertTrue(tryAgain.exists, "Try again went after a failed read")
        tryAgain.tap()
    }
}
