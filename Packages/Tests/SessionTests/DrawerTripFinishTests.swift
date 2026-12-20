import Foundation
import Observation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// A finish's trip to Log (`DrawerTrip`), interrupted at each of its steps by Workouts, Back,
/// the drawer asked for, or the drawer closed, on a workout pushed from the Workouts list. When
/// each beat comes is `AppSessionDrawerWayTests`'. The durations are this test's own, not the
/// app's.
@Suite("Workout session: a finish's trip to Log, interrupted at each step")
struct DrawerTripFinishTests {
    private let clock = StepClock()
    private let opening = AppSession.DrawerOpening(
        arrival: .seconds(1),
        holdBefore: .seconds(2),
        holdAfter: .seconds(3),
    )
    private let markWait = Duration.seconds(4)
    private let lead = Duration.seconds(5)

    /// A session that has just finished a workout pushed from the Workouts list, its trip to
    /// Log played up to `step`: in its lead, with the drawer open, or landed on Log.
    private func finished(at step: DrawerTrip.Step) async throws -> AppSession {
        let exercise = try #require(Exercise.builtIn(id: "barbell-bench-press"))
        let session = AppSession(workout: Workout(), store: nil, namer: .muscleGroupsOnly)
        session.beatClock = clock
        session.showWorkouts()
        await session.startNew()
        var workout = session.current
        workout.exercises = [WorkoutExercise(exercise: exercise, weightUnit: .pounds)]
        session.save(workout)
        session.start(on: workout.id)
        session.finish()
        session.show(.log, after: lead, throughDrawer: opening, markWait: markWait)
        await clock.sleeper()
        if step != .lead {
            clock.advance(by: lead)
            await clock.sleeper()
        }
        if step == .awaitingLog {
            let beats = try #require(session.trip?.beats)
            clock.advance(by: .seconds(10))
            await beats.value
            #expect(session.screen == .log)
        }
        #expect(session.trip?.step == step)
        return session
    }

    @Test(
        "Workouts at any step shows Workouts, ends the trip, and leaves no workout for Log",
        arguments: DrawerTrip.Step.allCases,
    )
    func workouts(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        let beats = session.trip?.beats
        session.showWorkouts()
        await beats?.value
        #expect(session.screen == .workouts)
        #expect(!session.isDrawerOpen)
        #expect(session.trip == nil)
        #expect(session.justFinished == nil, "a later Log would leave it out, then bring it in")
        #expect(!session.isHeldStill)
        #expect(!clock.hasSleeper, "no beat is left to land on Log")
    }

    @Test(
        "Back is refused through the lead; with the drawer open it pops, and the trip lands on Log",
        arguments: DrawerTrip.Step.allCases,
    )
    func back(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        session.popWorkout()
        switch step {
        case .lead:
            #expect(session.screen == .pushedWorkout, "the screen holds still")
            #expect(session.isHeldStill)
        case .drawer:
            #expect(session.screen == .workouts)
            let beats = try #require(session.trip?.beats)
            clock.advance(by: .seconds(10))
            await beats.value
            #expect(session.screen == .log)
        case .awaitingLog:
            #expect(session.screen == .log, "Log has nothing to pop")
        }
        #expect(session.justFinished != nil, "Log still brings the workout in")
    }

    @Test(
        "++ or a swipe is refused through the lead, and opens the drawer after it, the trip on",
        arguments: DrawerTrip.Step.allCases,
    )
    func drawerAskedFor(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        #expect(session.isDrawerLocked == (step == .lead))
        session.openDrawer()
        session.holdDrawer(true)
        session.holdDrawer(false)
        #expect(session.isDrawerOpen == (step != .lead))
        #expect(session.trip?.step == step, "the trip goes on at its step")
        #expect(session.justFinished != nil, "Log still brings the workout in")
    }

    @Test(
        """
        A tap beside the drawer or the app leaving lands on Log at once, closed, through the lead \
        and the drawer; on Log it only closes the drawer
        """,
        arguments: DrawerTrip.Step.allCases,
    )
    func drawerClosed(at step: DrawerTrip.Step) async throws {
        for close in [AppSession.closeDrawer, AppSession.finishThroughDrawer] {
            let session = try await finished(at: step)
            if step == .awaitingLog {
                session.openDrawer()
            }
            let beats = session.trip?.beats
            close(session)()
            if step == .awaitingLog {
                // The app leaving leaves a drawer the person opened open.
                session.closeDrawer()
            }
            await beats?.value
            #expect(session.screen == .log)
            #expect(!session.isDrawerOpen)
            #expect(session.trip?.step == .awaitingLog)
            #expect(session.justFinished != nil, "Log still brings the workout in")
            #expect(!session.isHeldStill)
            #expect(!clock.hasSleeper, "no beat is left to open or close the drawer")
        }
    }

    /// The window's touches and the drawer's swipe follow `isHeldStill`; Log taking the workout
    /// changes nothing they draw, and observed, it redrew the drawer's content as it closed.
    @Test(
        "What is drawn hears of the lead as it starts and ends, and not of Log taking the workout",
    )
    func heldStillObserved() async throws {
        let session = try await finished(at: .awaitingLog)
        let told = Mutex(0)
        func track() {
            withObservationTracking { _ = session.isHeldStill } onChange: {
                told.withLock { $0 += 1 }
            }
        }
        track()
        session.takeJustFinished()
        #expect(told.withLock(\.self) == 0, "Log taking the workout redrew what reads the lead")
        #expect(session.justFinished == nil, "taken, it comes in once only")

        // Still tracked: nothing has told it of a change yet.
        session.showWorkouts()
        session.show(.log, after: lead, throughDrawer: opening, markWait: markWait)
        #expect(told.withLock(\.self) == 1, "the lead's start went unheard")
        track()
        await clock.sleeper()
        clock.advance(by: lead)
        await clock.sleeper()
        #expect(told.withLock(\.self) == 2, "the lead's end went unheard")
    }
}
