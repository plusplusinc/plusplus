import Foundation
import Testing
@testable import WorkoutStore

/// Pauses and a Finish heard out of order, as from two devices out of reach of each other: the
/// workout keeps its whole time, counts a moment paused on both devices once, and still goes
/// to Apple Health.
@Suite("Workout session, pauses heard late")
struct WorkoutSessionLatePauseTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private static let started = WorkoutSession(
        workoutID: UUID(),
        workoutName: "Upper",
        startedAt: start,
    )

    private static func paused(
        _ workoutSession: WorkoutSession,
        from start: Double,
        to end: Double,
    ) -> WorkoutSession {
        workoutSession.pausing(at: at(start)).resuming(at: at(end))
    }

    @Test("A Finish timed before a pause that is over ends at that pause's end")
    func finishBeforePauseEnd() {
        let finished = Self.paused(Self.started, from: 700, to: 760).finishing(at: Self.at(600))
        #expect(finished.endedAt == Self.at(760))
        #expect(finished.elapsed(at: Self.at(9000)) == .seconds(700))
        #expect(finished.healthWithheld == nil)
        // Dated half a second before the resume, as from a clock running behind.
        let justBefore = Self.paused(Self.started, from: 10, to: 40).finishing(at: Self.at(39.5))
        #expect(justBefore.endedAt == Self.at(40))
        #expect(justBefore.healthWithheld == nil)
    }

    @Test("A pause heard after a later one goes in its place, and both count")
    func earlierPauseHeardLate() {
        let both = Self.paused(Self.paused(Self.started, from: 120, to: 180), from: 60, to: 90)
        #expect(both.pausedSeconds == 90)
        #expect(both.pauses == [
            DateInterval(start: Self.at(60), end: Self.at(90)),
            DateInterval(start: Self.at(120), end: Self.at(180)),
        ])
        let finished = both.finishing(at: Self.at(300))
        #expect(finished.healthWithheld == nil)
        #expect(finished.elapsed(at: Self.at(300)) == .seconds(210))
    }

    @Test("Pauses that overlap count the time they share once, as one pause")
    func overlappingPauses() {
        let both = Self.paused(Self.paused(Self.started, from: 120, to: 180), from: 100, to: 150)
        #expect(both.pausedSeconds == 80)
        #expect(both.pauses == [DateInterval(start: Self.at(100), end: Self.at(180))])
        let inside = Self.paused(Self.paused(Self.started, from: 100, to: 180), from: 120, to: 150)
        #expect(inside.pausedSeconds == 80)
        #expect(inside.pauses == [DateInterval(start: Self.at(100), end: Self.at(180))])
        // A pause still open at Finish that reaches over a later one heard first.
        let open = Self.paused(Self.started, from: 120, to: 180).pausing(at: Self.at(60))
            .finishing(at: Self.at(100))
        #expect(open.endedAt == Self.at(180))
        #expect(open.pauses == [DateInterval(start: Self.at(60), end: Self.at(180))])
        #expect(open.healthWithheld == nil)
    }

    @Test("Before pauses kept their times, the time paused then still counts, with the new pauses")
    func timeBeforeTimesKept() {
        let early = WorkoutSession(
            workoutID: UUID(),
            workoutName: "Upper",
            startedAt: Self.start,
            pausedSeconds: 30,
        )
        let both = Self.paused(Self.paused(early, from: 120, to: 180), from: 100, to: 150)
        #expect(both.pausedSeconds == 30 + 80)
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

    /// Up to four pauses in order on one device, whole seconds between 10 and 500.
    private static func devicePauses(using generator: inout Seeded) -> [(Int, Int)] {
        var pauses: [(Int, Int)] = []
        var earliest = 10
        for _ in 0 ..< Int.random(in: 0 ... 4, using: &generator) where earliest < 480 {
            let start = Int.random(in: earliest ..< 480, using: &generator)
            let end = Int.random(in: start ... min(start + 60, 500), using: &generator)
            pauses.append((start, end))
            earliest = end + 1
        }
        return pauses
    }

    @Test("Whole pauses from two devices, in any order, give the same time paused, and Health")
    func anyOrder() throws {
        let row = try WorkoutExercise.builtIn("Push-up")
        // A set logged at once, so the time has started before any pause.
        let logged = Self.started
            .logging(PlannedSet(row: row.id, round: 1, side: nil), of: row, at: Self.at(1))
        var generator = Seeded(state: 22)
        for _ in 0 ..< 300 {
            let pauses = (Self.devicePauses(using: &generator) + Self
                .devicePauses(using: &generator))
                .shuffled(using: &generator)
            // Seconds paused on either device, counted one by one.
            let covered = (0 ..< 600).count { second in
                pauses.contains { $0.0 <= second && second < $0.1 }
            }
            let heard = pauses.reduce(logged) {
                Self.paused($0, from: Double($1.0), to: Double($1.1))
            }
            let finished = heard.finishing(at: Self.at(600))
            #expect(finished.pausedSeconds == Double(covered), "heard in the order \(pauses)")
            #expect(finished.healthWithheld == nil, "heard in the order \(pauses)")
            #expect(
                finished.elapsed(at: Self.at(600)) == .seconds(600 - covered),
                "heard in the order \(pauses)",
            )
        }
    }
}
