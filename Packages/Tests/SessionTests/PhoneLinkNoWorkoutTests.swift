import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// A Watch connecting while the phone runs no workout hears one stated "no workout" end, under
/// the id no workout has, each second until it answers: never an end for a made-up workout.
@MainActor
@Suite("Phone link, no workout running")
struct PhoneLinkNoWorkoutTests {
    private let defaults = UserDefaults(suiteName: "PhoneLinkNoWorkoutTests.\(UUID())")!

    @Test("A connect with no workout running sends only the no-workout end")
    func connectWithNone() async {
        let session = AppSession(
            workout: WatchFixture.benchWorkout,
            store: nil,
            namer: .muscleGroupsOnly,
        )
        let fake = PhoneLinkTests.FakeMirror()
        let link = PhoneLink(session: session, mirror: fake.mirror, defaults: defaults)
        fake.watch.yield(.connected)
        #expect(await eventually { fake.sent.withLock { $0.count } >= 2 })
        let sent = fake.sent.withLock { $0 }
        let none = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))
        #expect(sent.allSatisfy { $0.session == none })
        #expect(fake.ends().allSatisfy { !$0.finished })
        _ = link
    }
}
