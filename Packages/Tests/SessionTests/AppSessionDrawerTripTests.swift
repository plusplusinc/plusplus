import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A trip to a place by way of the drawer (`show(_:after:throughDrawer:markWait:)`): its beats in
/// order on a stepped clock, and what ends it early. The durations are this test's own, not the
/// app's.
@Suite("Workout session: a trip through the drawer")
struct AppSessionDrawerTripTests {
    let clock = StepClock()
    let opening = AppSession.DrawerOpening(
        arrival: .seconds(1),
        holdBefore: .seconds(2),
        holdAfter: .seconds(3),
    )
    let markWait = Duration.seconds(4)

    /// A session showing Log, its beats on the stepped clock.
    private func session() -> AppSession {
        let session = AppSession(
            workout: Workout(name: "Upper"),
            store: nil,
            namer: .muscleGroupsOnly,
        )
        session.beatClock = clock
        session.showLog()
        return session
    }

    @Test("From a closed drawer: it opens, holds, the mark moves, it holds, then lands closed")
    func fromClosedDrawer() async throws {
        let session = session()
        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)
        #expect(session.isDrawerOpen)
        #expect(session.drawerMark == nil)
        #expect(session.showing == .log)

        await clock.sleeper()
        clock.advance(by: .milliseconds(2999))
        #expect(clock.hasSleeper, "the mark waits for the opening and its hold")

        clock.advance(by: .milliseconds(1))
        await clock.sleeper()
        #expect(session.drawerMark == .workouts)
        #expect(session.isDrawerOpen)
        #expect(session.screen == .log, "the place swaps only as the drawer closes")

        clock.advance(by: .milliseconds(6999))
        #expect(clock.hasSleeper, "the drawer waits for the mark and the hold after it")
        clock.advance(by: .milliseconds(1))
        await beats.value
        #expect(session.screen == .workouts)
        #expect(!session.isDrawerOpen)
        #expect(session.drawerMark == .workouts, "the closing drawer keeps its mark")

        session.openDrawer()
        #expect(session.drawerMark == nil, "a drawer opened again marks what shows")
    }

    @Test("From an open drawer, as a row is tapped: the mark moves at once, the close follows it")
    func fromOpenDrawer() async throws {
        let session = session()
        session.openDrawer()
        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)

        await clock.sleeper()
        #expect(session.drawerMark == .workouts)
        #expect(session.isDrawerOpen)

        clock.advance(by: markWait)
        await beats.value
        #expect(session.screen == .workouts)
        #expect(!session.isDrawerOpen)
    }

    @Test("A second trip asked for while one plays is ignored")
    func secondAskIgnored() async throws {
        let session = session()
        session.openDrawer()
        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)
        session.show(.log, throughDrawer: opening, markWait: markWait)
        #expect(session.trip?.beats == beats)

        await clock.sleeper()
        clock.advance(by: markWait)
        await beats.value
        #expect(session.screen == .workouts)
    }

    @Test("A close mid-trip, a tap beside the drawer or a swipe, lands on the place at once")
    func closeMidTrip() async throws {
        let session = session()
        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)
        await clock.sleeper()

        session.closeDrawer()
        await beats.value
        #expect(session.screen == .workouts)
        #expect(!session.isDrawerOpen)
        #expect(session.drawerMark == nil)
        #expect(!clock.hasSleeper, "no beat is left to run")

        // The trip is over, so a new one plays.
        session.show(.log, throughDrawer: opening, markWait: markWait)
        #expect(session.trip?.beats != nil)
    }

    @Test("Leaving the app mid-trip lands on the place, closed; with no trip under way, nothing")
    func finishThroughDrawer() async throws {
        let session = session()
        session.openDrawer()
        session.finishThroughDrawer()
        #expect(session.isDrawerOpen, "a drawer the person opened stays open")
        session.closeDrawer()

        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)
        await clock.sleeper()
        clock.advance(by: .seconds(3))
        await clock.sleeper()
        session.finishThroughDrawer()
        await beats.value
        #expect(session.screen == .workouts)
        #expect(!session.isDrawerOpen)
    }

    @Test("A workout pushed mid-trip ends the trip, so no late close pops it")
    func workoutPushedMidTrip() async throws {
        let session = session()
        session.show(.workouts, throughDrawer: opening, markWait: markWait)
        let beats = try #require(session.trip?.beats)
        await clock.sleeper()

        await session.startNew()
        let lingering = clock.hasSleeper
        #expect(!lingering, "no beat is left to land on Workouts")
        if lingering {
            beats.cancel()
        }
        await beats.value
        #expect(session.screen == .pushedWorkout)
        #expect(session.trip?.beats == nil)
    }

    let lead = Duration.seconds(5)

    /// A session that has just finished a workout pushed from the Workouts list, its beats on
    /// the stepped clock.
    func finishedSession() async throws -> AppSession {
        let session = try await startedSession()
        session.finish()
        return session
    }

    /// The same, the workout still in progress.
    func startedSession() async throws -> AppSession {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let session = AppSession(workout: Workout(), store: nil, namer: .muscleGroupsOnly)
        session.beatClock = clock
        session.showWorkouts()
        await session.startNew()
        var workout = session.current
        workout.exercises = [WorkoutExercise(exercise: exercise, weightUnit: .pounds)]
        session.save(workout)
        session.start(on: workout.id)
        return session
    }

    @Test(
        "With a lead, as after a finish, the drawer stays shut until it passes, then plays to Log",
    )
    func lead() async throws {
        let session = try await finishedSession()
        let finished = try #require(session.justFinished)
        session.show(.log, after: lead, throughDrawer: opening, markWait: markWait)
        #expect(!session.isDrawerOpen, "the drawer waits out the lead")
        await clock.sleeper()
        clock.advance(by: lead - .milliseconds(1))
        #expect(!session.isDrawerOpen)
        #expect(session.screen == .pushedWorkout)

        clock.advance(by: .milliseconds(1))
        await clock.sleeper()
        #expect(session.isDrawerOpen)
        #expect(session.drawerMark == nil, "the drawer marks the workout showing, on Workouts")
        let beats = try #require(session.trip?.beats)
        clock.advance(by: .seconds(3))
        await clock.sleeper()
        #expect(session.drawerMark == .log)
        clock.advance(by: .seconds(7))
        await beats.value
        #expect(session.screen == .log)
        #expect(!session.screen.isPushed, "Log shows no back button")
        #expect(!session.isDrawerOpen)
        #expect(session.justFinished == finished, "Log has yet to bring the workout in")
    }

    @Test("Where the drawer is kept shut, as under a row's sheet, it goes straight there")
    func drawerKeptShut() throws {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let row = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        let session = AppSession(
            workout: Workout(name: "Upper", exercises: [row]),
            store: nil,
            namer: .muscleGroupsOnly,
        )
        session.beatClock = clock
        session.openRowSheet(RowSheet(id: row.id, opensCustomizing: false))
        session.show(.log, throughDrawer: opening, markWait: markWait)
        #expect(session.screen == .log)
        #expect(!session.isDrawerOpen)
        #expect(session.trip?.beats == nil)
        #expect(!clock.hasSleeper)
    }
}
