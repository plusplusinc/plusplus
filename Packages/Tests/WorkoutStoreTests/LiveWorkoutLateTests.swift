import Foundation
import Testing
@testable import WorkoutStore

/// The Watch's taps heard late by the phone, as from out of reach: a Continue ends only the
/// pause its device saw, and what the wrist did before the phone's Finish joins the finished
/// workout at its own time.
@Suite("Live workout, the Watch heard late")
struct LiveWorkoutLateTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)
    private static let workout = WatchFixture.benchWorkout
    private static let row = workout.exercises[0]

    /// A tap on the wrist, seconds from the start; a Continue names the pause it ends.
    private struct Tap {
        var action: WorkoutAction
        var at: Double
        var since: Double?
    }

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private static func set(_ round: Int) -> PlannedSet {
        PlannedSet(row: row.id, round: round, side: nil)
    }

    /// Started, the first set logged at 10 s, and finished on the phone at `end`.
    private static func finished(at end: Double = 600) -> LiveWorkout {
        let started = WorkoutSession(
            workoutID: workout.id,
            workoutName: "Push day",
            startedAt: start,
        )
        let logged = started.logging(set(1), of: row, at: at(10)).finishing(at: at(end))
        return LiveWorkout(workout: workout, workoutSession: logged)
    }

    /// The wrist's taps as it sends them, numbered in order.
    private static func wrist(_ taps: [Tap]) -> [LinkAction] {
        taps.enumerated().map { index, tap in
            var action = LinkAction(seq: index + 1, at: at(tap.at), action: tap.action)
            action.action.since = tap.since.map(at)
            return action
        }
    }

    @Test("A set the wrist logged before the phone's Finish joins at its time; one after, not")
    func setsJoinBeforeFinish() {
        let late = Self.wrist([Tap(action: .log(Self.set(2)), at: 300), Tap(
            action: .log(Self.set(3)),
            at: 700,
        )])
        let joined = Self.finished().joining(late)
        #expect(joined.sets.map(\.planned) == [Self.set(1), Self.set(2)])
        #expect(joined.sets.last?.loggedAt == Self.at(300))
        #expect(joined.endedAt == Self.at(600))
        #expect(joined.healthWithheld == nil)
        // Heard again, as a resend is: nothing more.
        let again = LiveWorkout(workout: Self.workout, workoutSession: joined).joining(late)
        #expect(again == joined)
    }

    @Test("A wrist pause before the Finish counts, and the Finish keeps its time")
    func pauseJoinsBeforeFinish() {
        let late = Self.wrist([
            Tap(action: .pause, at: 200),
            Tap(action: .resume, at: 260, since: 200),
        ])
        let joined = Self.finished().joining(late)
        #expect(joined.pauses == [DateInterval(start: Self.at(200), end: Self.at(260))])
        #expect(joined.pausedSeconds == 60)
        #expect(joined.endedAt == Self.at(600))
        #expect(joined.elapsed(at: Self.at(9000)) == .seconds(540))
        #expect(joined.healthWithheld == nil)
    }

    @Test("An older Watch's Continue, naming no pause, ends the one before it in its batch")
    func olderContinueEndsItsPause() {
        let late = Self.wrist([
            Tap(action: .pause, at: 200),
            Tap(action: .resume, at: 260),
            Tap(action: .pause, at: 300),
            Tap(action: .resume, at: 330),
        ])
        let joined = Self.finished().joining(late)
        #expect(joined.pauses == [
            DateInterval(start: Self.at(200), end: Self.at(260)),
            DateInterval(start: Self.at(300), end: Self.at(330)),
        ])
        #expect(joined.endedAt == Self.at(600))
    }

    @Test("A timed set the wrist had counting at the phone's Finish joins at the time done")
    func countingSetJoinsAtTimeDone() {
        let plank = WatchFixture.plankWorkout
        let set = PlannedSet(row: plank.exercises[0].id, round: 1, side: nil)
        let started = WorkoutSession(workoutID: plank.id, workoutName: "", startedAt: Self.start)
        let live = LiveWorkout(workout: plank, workoutSession: started)
        let count = WorkoutAction.beginCount(SetCount(set: set, startClock: 5))
        let late = Self.wrist([Tap(action: count, at: 5)])

        let inTime = live.applying(late[0]).flatMap {
            LiveWorkout(workout: plank, workoutSession: $0)
                .handling(.did(.finish), at: Self.at(45))?.workoutSession
        }
        let joined = LiveWorkout(workout: plank, workoutSession: started.finishing(at: Self.at(45)))
            .joining(late)
        #expect(joined.sets.map(\.numbers.target) == [.time(seconds: 40)])
        #expect(joined.sets.map(\.numbers) == inTime?.sets.map(\.numbers))
        #expect(joined.endedAt == Self.at(45))
    }

    @Test("A wrist Continue ends there a pause the phone's Finish found open")
    func continueEndsPauseOpenAtFinish() {
        // The wrist's pause reached the phone, its Continue did not, and the phone finished.
        let paused = Self.finished(at: 200).workoutSession.reopening().pausing(at: Self.at(100))
        let finished = LiveWorkout(workout: Self.workout, workoutSession: paused)
            .handling(.did(.finish), at: Self.at(600))
        let late = Self.wrist([
            Tap(action: .pause, at: 100),
            Tap(action: .resume, at: 150, since: 100),
        ])
        let joined = finished.map { $0.joining(late) }
        #expect(joined?.pauses == [DateInterval(start: Self.at(100), end: Self.at(150))])
        #expect(joined?.endedAt == Self.at(600))
    }

    @Test("A set joined under pauses keeps the clock it had at its log: those before it left out")
    func lateSetClockAtItsLog() throws {
        let running = Self.finished(at: 200).workoutSession.reopening()
            .pausing(at: Self.at(20)).resuming(at: Self.at(30))
            .pausing(at: Self.at(60)).resuming(at: Self.at(70))
            .pausing(at: Self.at(100))
        let finished = try #require(LiveWorkout(workout: Self.workout, workoutSession: running)
            .handling(.did(.finish), at: Self.at(200)))
        let joined = finished.joining(Self.wrist([Tap(action: .log(Self.set(2)), at: 40)]))
        // 40 s in, 10 of them paused before it.
        #expect(joined.sets.last?.clockWhenLogged == 30)
    }

    @Test("A wrist set whose row the phone's plan no longer holds still joins")
    func setOfRowGoneJoins() {
        let finished = Self.finished()
        // Logged on the wrist, whose copy still holds the row, as it sends it.
        var linked = LinkedWorkout()
        linked.take(
            LinkState(
                rev: 1,
                watchSeq: 0,
                plan: Self.workout,
                session: finished.workoutSession.reopening(),
            ),
            for: finished.workoutSession.id,
        )
        linked.act(.log(Self.set(2)), at: Self.at(300))
        // The row taken out of the workout after its Finish, before the wrist's set came in.
        var edited = LiveWorkout(
            workout: Workout(id: Self.workout.id),
            workoutSession: finished.workoutSession,
        )
        let joined = edited.joining(linked.pending)
        #expect(joined.sets.map(\.planned) == [Self.set(1), Self.set(2)])
        #expect(joined.sets.last?.exerciseID == Self.row.exercise.id)
        #expect(joined.sets.last?.exerciseName == Self.row.exercise.name)
        #expect(joined.sets.last?.loggedAt == Self.at(300))
        // Heard again, as a resend is: nothing more.
        edited.workoutSession = joined
        #expect(edited.joining(linked.pending) == joined)
    }

    @Test("A wrist Finish or Discard heard after the phone's Finish changes nothing")
    func endsAfterFinishChangeNothing() {
        let finished = Self.finished()
        for end in [WorkoutAction.finish, .discard] {
            #expect(finished.joining(Self.wrist([Tap(action: end, at: 300)]))
                == finished.workoutSession)
        }
    }

    @Test("A Continue from the other device for its own pause leaves the pause here going on")
    func continueEndsOnlyItsOwnPause() {
        let paused = Self.finished().workoutSession.reopening().pausing(at: Self.at(100))
        // The wrist paused at 50 out of reach, and continued at 80.
        let heard = paused.resuming(at: Self.at(80), since: Self.at(50))
        #expect(heard.pausedAt == Self.at(100))
        let resumed = heard.resuming(at: Self.at(120))
        #expect(resumed.pausedSeconds == 50)
        #expect(resumed.pauses.count == 2)
        // The pause it saw is ended as any Continue ends it.
        #expect(paused.resuming(at: Self.at(130), since: Self.at(100))
            == paused.resuming(at: Self.at(130)))
    }

    /// The same numbers every run, so a failure fails the same way each time.
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            // SplitMix64.
            state &+= 0x9E37_79B9_7F4A_7C15
            var mixed = state
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    /// Up to three pauses in order on one device, whole seconds between 20 and 500.
    private static func pauses(using generator: inout Seeded) -> [ClosedRange<Int>] {
        var pauses: [ClosedRange<Int>] = []
        var earliest = 20
        for _ in 0 ..< Int.random(in: 0 ... 3, using: &generator) where earliest < 480 {
            let start = Int.random(in: earliest ..< 480, using: &generator)
            let end = Int.random(in: start + 1 ... min(start + 60, 500), using: &generator)
            pauses.append(start ... end)
            earliest = end + 1
        }
        return pauses
    }

    /// The wrist's taps for `pauses`, the last one's Continue left out when `open`.
    private static func taps(_ pauses: [ClosedRange<Int>], open: Bool) -> [Tap] {
        var taps = pauses.flatMap { pause in
            [
                Tap(action: .pause, at: Double(pause.lowerBound)),
                Tap(
                    action: .resume,
                    at: Double(pause.upperBound),
                    since: Double(pause.lowerBound),
                ),
            ]
        }
        if open, !taps.isEmpty {
            taps.removeLast()
        }
        return taps
    }

    @Test("""
    Separate pause and Continue taps on the wrist, heard in chunks around the phone's own \
    pauses and its Finish, give the same time paused
    """)
    func anyOrder() {
        var generator = Seeded(state: 23)
        for _ in 0 ..< 300 {
            let phone = Self.pauses(using: &generator)
            let phoneOpen = Bool.random(using: &generator) && !phone.isEmpty
            let wrist = Self.pauses(using: &generator)
            let wristOpen = Bool.random(using: &generator) && !wrist.isEmpty
            // After the phone's own taps, as the phone makes them.
            let finish = Int.random(
                in: max(400, (phone.last?.upperBound ?? 0) + 1) ... 560,
                using: &generator,
            )
            let late = Self.wrist(Self.taps(wrist, open: wristOpen))
            // Heard in two chunks: one before the phone's Finish, the rest after. Not covered:
            // a wrist pause heard alone before the Finish, its Continue after, with pauses on
            // the phone in between, which the Finish keeps with it as one pause that the
            // Continue then ends whole. With the phone running then, the chunk ends after a
            // Continue.
            var heardBefore = Int.random(in: 0 ... late.count, using: &generator)
            if !phoneOpen, heardBefore > 0, late[heardBefore - 1].action.action == .pause {
                heardBefore -= 1
            }
            // Not covered: a wrist pause heard still open while the phone is paused already
            // is dropped, as a second Pause is, so the time between their starts is lost.
            if phoneOpen, wristOpen {
                heardBefore = min(heardBefore, late.count - 1)
            }
            var live = Self.finished().workoutSession.reopening()
            for (index, pause) in phone.enumerated() {
                live = live.pausing(at: Self.at(Double(pause.lowerBound)))
                if !(phoneOpen && index == phone.count - 1) {
                    live = live.resuming(at: Self.at(Double(pause.upperBound)))
                }
            }
            var running = LiveWorkout(workout: Self.workout, workoutSession: live)
            for action in late.prefix(heardBefore) where action.at <= Self.at(Double(finish)) {
                running.workoutSession = running.applying(action) ?? running.workoutSession
            }
            let finished = running.handling(.did(.finish), at: Self.at(Double(finish)))
            let joined = finished.map { $0.joining(Array(late.dropFirst(heardBefore))) }
            // Seconds paused on either device before the Finish, counted one by one.
            let covered = (10 ..< finish).count { second in
                phone.enumerated().contains { index, pause in
                    let end = phoneOpen && index == phone.count - 1 ? finish : pause.upperBound
                    return pause.lowerBound <= second && second < end
                } || wrist.enumerated().contains { index, pause in
                    let end = wristOpen && index == wrist.count - 1 ? finish : pause.upperBound
                    return pause.lowerBound <= second && second < end
                }
            }
            let order = "phone \(phone) \(phoneOpen), wrist \(wrist) \(wristOpen), "
                + "\(heardBefore) heard before \(finish)"
            #expect(joined?.pausedSeconds == Double(covered), "\(order)")
            #expect(joined?.endedAt == Self.at(Double(finish)), "\(order)")
            #expect(joined?.healthWithheld == nil, "\(order)")
        }
    }
}
