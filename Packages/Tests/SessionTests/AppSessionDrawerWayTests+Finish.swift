import Foundation
import Observation
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// A finish's trip to Log (`DrawerTrip`), interrupted at each of its steps by Workouts or
/// another place, Back, the drawer asked for, or the drawer closed, on a workout pushed from the
/// Workouts list.
extension AppSessionDrawerWayTests {
    /// A session that has just finished a workout pushed from the Workouts list, its trip to
    /// Log played up to `step`: in its lead, with the drawer open, or landed on Log.
    private func finished(at step: DrawerTrip.Step) async throws -> AppSession {
        let session = try await finishedSession()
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
        """
        Workouts or Week at any step shows it, ends the trip, and leaves no workout for Log
        """,
        arguments: DrawerTrip.Step.allCases,
    )
    func elsewhere(at step: DrawerTrip.Step) async throws {
        for (show, screen) in [
            (AppSession.showWorkouts, AppSession.Screen.workouts),
            (AppSession.showWeek, .week),
        ] {
            try await shows(screen, at: step, by: show)
        }
    }

    private func shows(
        _ screen: AppSession.Screen,
        at step: DrawerTrip.Step,
        by show: (AppSession) -> () -> Void,
    ) async throws {
        let session = try await finished(at: step)
        let beats = session.trip?.beats
        show(session)()
        await beats?.value
        #expect(session.screen == screen)
        #expect(!session.isDrawerOpen)
        expectEndedForGood(session)
    }

    /// The trip over, its workout dropped, and nothing left to play.
    private func expectEndedForGood(_ session: AppSession) {
        #expect(session.trip == nil)
        #expect(session.justFinished == nil, "a later Log would leave it out, then bring it in")
        #expect(!session.isHeldStill)
        #expect(!clock.hasSleeper, "no beat is left to land on Log")
    }

    /// As from the drawer's New, where `workoutPushedMidWay` reads only the beats.
    @Test(
        "A workout opened at any step ends the trip and leaves no workout for Log",
        arguments: DrawerTrip.Step.allCases,
    )
    func workoutOpened(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        let finished = session.current.id
        let beats = session.trip?.beats
        await session.startNew()
        await beats?.value
        #expect(session.screen == .pushedWorkout)
        #expect(session.current.id != finished, "the new workout is up, not the finished one")
        expectEndedForGood(session)
    }

    /// As VoiceOver's finish does, and Log's own row in the drawer.
    @Test(
        "Log at any step shows it at once and keeps the workout for it, the lead let go",
        arguments: DrawerTrip.Step.allCases,
    )
    func logShown(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        let beats = session.trip?.beats
        session.showLog()
        await beats?.value
        #expect(session.screen == .log)
        #expect(!session.isDrawerOpen)
        #expect(session.trip?.step == .awaitingLog)
        #expect(session.justFinished != nil, "Log still brings the workout in")
        #expect(!session.isHeldStill)
        #expect(!session.isDrawerLocked)
        #expect(!clock.hasSleeper, "no beat is left to open or close the drawer")
    }

    @Test(
        "Back pops the workout and the trip still lands on Log; on Log it pops nothing",
        arguments: DrawerTrip.Step.allCases,
    )
    func back(at step: DrawerTrip.Step) async throws {
        let session = try await finished(at: step)
        session.popWorkout()
        switch step {
        case .lead, .drawer:
            #expect(session.screen == .workouts)
            #expect(session.trip?.step == step, "the trip goes on at its step")
            let beats = try #require(session.trip?.beats)
            if step == .lead {
                clock.advance(by: lead)
                await clock.sleeper()
            }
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

    /// As when the Watch's Finish reaches the phone mid-trip.
    @Test("A finish during a trip elsewhere leaves no workout for Log; during one to Log, it goes")
    func finishMidTrip() async throws {
        for place in [AppSession.Showing.workouts, .log] {
            let session = try await startedSession()
            session.show(place, after: lead, throughDrawer: opening, markWait: markWait)
            session.finish()
            #expect((session.justFinished != nil) == (place == .log))
            session.closeDrawer()
            #expect(session.showing == place)
            #expect((session.justFinished != nil) == (place == .log))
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
