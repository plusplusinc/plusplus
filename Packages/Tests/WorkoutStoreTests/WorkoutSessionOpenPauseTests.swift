import Foundation
import Testing
@testable import WorkoutStore

/// A pause heard late, as from the other device out of reach, open while pauses after its start
/// are already kept: the clock stops where the open pause began, leaving out only the time
/// paused before then.
@Suite("Workout session, a late pause open")
struct WorkoutSessionOpenPauseTests {
    private static let start = Date(timeIntervalSinceReferenceDate: 1000)

    private static func at(_ seconds: Double) -> Date {
        start.addingTimeInterval(seconds)
    }

    private static let started = WorkoutSession(
        workoutID: UUID(),
        workoutName: "Upper",
        startedAt: start,
    )

    /// Started, with a set logged at once, so the time runs before any pause.
    private static func logged() throws -> WorkoutSession {
        let row = try WorkoutExercise.builtIn("Push-up")
        return started.logging(PlannedSet(row: row.id, round: 1, side: nil), of: row, at: at(1))
    }

    @Test("Open from before a pause already kept, the clock leaves that pause out")
    func openBeforeKept() throws {
        let kept = try Self.logged().pausing(at: Self.at(120)).resuming(at: Self.at(180))
        let open = kept.pausing(at: Self.at(60))
        #expect(open.clock(at: Self.at(300)) == 60)
        #expect(open.elapsed(at: Self.at(300)) == .seconds(60))
        // The clock's reading falls at the open pause's start, as a count run out is logged.
        #expect(open.date(ofClock: 60) == Self.at(60))
        // Open inside a pause kept: only its part before the open one's start is left out.
        let inside = kept.pausing(at: Self.at(150))
        #expect(inside.clock(at: Self.at(300)) == 120)
        let resumed = open.resuming(at: Self.at(90))
        #expect(resumed.clock(at: Self.at(300)) == 210)
    }

    @Test("Before the time starts, a late pause open over a kept one doesn't move the start")
    func openBeforeStartKept() {
        let kept = Self.started.pausing(at: Self.at(100)).resuming(at: Self.at(200))
        #expect(kept.startedAt == Self.start)
        let resumed = kept.pausing(at: Self.at(60)).resuming(at: Self.at(90))
        #expect(resumed.startedAt == Self.start)
        #expect(resumed.pausedSeconds == 130)
        #expect(resumed.clock(at: Self.at(300)) == 170)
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

    @Test("Whole pauses from two devices, in any order: the clock while each is open, and after")
    func clockWhileOpen() throws {
        let logged = try Self.logged()
        var generator = Seeded(state: 23)
        for _ in 0 ..< 300 {
            let pauses = (Self.devicePauses(using: &generator) + Self
                .devicePauses(using: &generator))
                .shuffled(using: &generator)
            var heard = logged
            var applied: [(Int, Int)] = []
            for pause in pauses {
                let open = heard.pausing(at: Self.at(Double(pause.0)))
                // Seconds worked before the open pause's start, the pauses heard so far left out.
                let worked = (0 ..< pause.0).count { second in
                    !applied.contains { $0.0 <= second && second < $0.1 }
                }
                #expect(
                    open.clock(at: Self.at(600)) == Double(worked),
                    "\(pause) open after \(applied)",
                )
                #expect(
                    open.date(ofClock: Double(worked)) == Self.at(Double(pause.0)),
                    "\(pause) open after \(applied)",
                )
                heard = open.resuming(at: Self.at(Double(pause.1)))
                applied.append(pause)
            }
            let covered = (0 ..< 600).count { second in
                pauses.contains { $0.0 <= second && second < $0.1 }
            }
            #expect(heard.clock(at: Self.at(600)) == Double(600 - covered), "heard \(pauses)")
        }
    }
}
