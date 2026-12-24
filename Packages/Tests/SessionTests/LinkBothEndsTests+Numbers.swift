import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// A set's own numbers across the two devices: stepped on the phone before its log, read on the
/// wrist, and logged from there.
extension LinkBothEndsTests {
    @Test("A set stepped on the phone reads so on the wrist, and a log there logs it at that")
    func steppedOnPhoneLoggedOnWrist() async throws {
        let link = try await start()
        let first = try #require(watch.live?.currentSet)
        let plan = try #require(watch.live?.numbers(of: first))
        var own = plan
        own.target = .reps(3)

        session.change(first, to: own, at: .now)
        #expect(session.workoutSession?.ownNumbers == SetOwnNumbers(set: first, target: .reps(3)))
        #expect(await eventually { watch.live?.numbers(of: first) == own })

        watch.tap(.log(first))
        #expect(await eventually { session.workoutSession?.sets.count == 1 })
        let logged = try #require(session.workoutSession?.sets.first)
        #expect(logged.numbers == own)
        #expect(logged.plannedNumbers == plan)
        #expect(session.workoutSession?.ownNumbers == nil)
        #expect(session.current.exercises.first?.plannedNumbers(round: 1) == plan)
        #expect(await eventually { agree() })
        _ = link
    }
}

// MARK: Changed on the wrist

extension LinkBothEndsTests {
    /// Turns `part` of the wrist's current set by `steps`, one at a time, as the crown does.
    private func turn(_ part: PlanPart, by steps: Int) throws {
        for _ in 0 ..< abs(steps) {
            let live = try #require(watch.live)
            let set = try #require(live.currentSet)
            try watch.tap(#require(live.turning(part, of: set, by: steps.signum())))
        }
    }

    @Test("A set's reps turned on the wrist read so on the phone, the plan as it was")
    func turnedOnWrist() async throws {
        let link = try await start()
        let set = try #require(watch.live?.currentSet)
        try turn(.target, by: -2)
        let turned = try #require(watch.live?.numbers(of: set))
        #expect(turned.target == .reps(3))
        #expect(await eventually { session.live?.numbers(of: set) == turned })
        #expect(await eventually { agree() })
        #expect(session.current == workout)
        _ = link
    }

    @Test("Out of reach, the wrist's reps and the phone's weight both stand once they rejoin")
    func changedOnBoth() async throws {
        let link = try await start()
        let set = try #require(watch.live?.currentSet)
        wire.cut()
        try turn(.target, by: -2)
        session.change(
            set,
            to: SetNumbers(target: .reps(5), weight: Weight(60, .pounds)),
            at: .now,
        )
        wire.connect()
        #expect(await eventually { agree() })
        #expect(session.live?.numbers(of: set)
            == SetNumbers(target: .reps(3), weight: Weight(60, .pounds)))
        _ = link
    }

    @Test("A turn the phone app took and dropped goes again on the timer")
    func turnResent() async throws {
        let link = try await start()
        let set = try #require(watch.live?.currentSet)
        wire.dropsWatchSends.withLock { $0 = true }
        try turn(.weight, by: 4)
        try await resendWaits()
        wire.dropsWatchSends.withLock { $0 = false }
        try await resend()
        #expect(await eventually { agree() })
        #expect(session.live?.numbers(of: set)?.weight == Weight(65, .pounds))
        _ = link
    }
}
