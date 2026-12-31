import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

@Suite("Heart rate status")
struct HeartRateStatusTests {
    private nonisolated static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    /// A Watch that can read one, in a workout just started.
    private static func signals(
        _ change: (inout HeartRateSignals) -> Void = { _ in },
    ) -> HeartRateSignals {
        var signals = HeartRateSignals(
            hasWatch: true,
            access: .on,
            start: start,
            soughtAt: .distantPast,
        )
        change(&signals)
        return signals
    }

    private nonisolated static func reading(_ second: Double) -> HeartRate {
        HeartRate(beatsPerMinute: 120, at: start + second)
    }

    private func status(
        _ second: Double,
        _ change: (inout HeartRateSignals) -> Void = { _ in },
    ) -> HeartRateStatus {
        Self.signals(change).status(at: Self.start + second)
    }

    @Test("No button with no Watch, or with Apple Health off or not there")
    func none() {
        for second in [0.0, 60] {
            #expect(status(second) { $0.hasWatch = false } == .none)
            #expect(status(second) { $0.access = .off } == .none)
            #expect(status(second) { $0.access = .unavailable } == .none)
        }
        #expect(Self.signals { $0.hasWatch = false }.nextChange(after: Self.start) == nil)
    }

    @Test("Looked for from Start for 30 seconds, then not coming, by whether the Watch joined")
    func looksThenMisses() {
        for isConnected in [false, true] {
            let change = { (signals: inout HeartRateSignals) in signals.isConnected = isConnected }
            #expect(status(0, change) == .looking(isConnected: isConnected))
            #expect(status(29.9, change) == .looking(isConnected: isConnected))
            #expect(status(30, change) == .missing(isConnected: isConnected))
        }
        let signals = Self.signals()
        #expect(signals.nextChange(after: Self.start) == Self.start + 30)
        #expect(signals.nextChange(after: Self.start + 30) == nil)
        // Before the access is first read, too.
        #expect(status(0) { $0.access = nil } == .looking(isConnected: false))
    }

    @Test("Looked for again, it has another 30 seconds")
    func looksAgain() {
        let again = { (signals: inout HeartRateSignals) in signals.soughtAt = Self.start + 100 }
        #expect(status(129, again) == .looking(isConnected: false))
        #expect(status(130, again) == .missing(isConnected: false))
    }

    @Test("Never asked for Health: set up at once; never asked for heart rate: once none came")
    func notSetUp() {
        #expect(status(0) { $0.access = .notAsked } == .notSetUp)
        #expect(status(29) { $0.asksForHeartRate = true } == .looking(isConnected: false))
        #expect(status(30) { $0.asksForHeartRate = true } == .notSetUp)
    }

    @Test("A reading is live for 30 seconds, then stopped, and the next one is live again")
    func liveThenStopped() {
        let first = Self.reading(10)
        let signals = Self.signals { $0.reading = first }
        #expect(signals.status(at: Self.start + 10) == .live(first))
        #expect(signals.status(at: Self.start + 40) == .live(first))
        #expect(signals.status(at: Self.start + 40.01) == .stopped(first))
        #expect(signals.nextChange(after: Self.start + 10) == first.stale)
        // Each minute since changes what it says.
        #expect(signals.nextChange(after: Self.start + 45) == Self.start + 70)
        #expect(signals.nextChange(after: Self.start + 70) == Self.start + 130)
        let next = Self.reading(200)
        #expect(status(200) { $0.reading = next } == .live(next))
    }

    @Test(
        "What VoiceOver reads of the button, and the card's title",
        arguments: [
            (HeartRateStatus.none, "", "Heart rate"),
            (.looking(isConnected: false), "connecting", "Connecting to your Watch"),
            (.looking(isConnected: true), "connecting", "Waiting for your heart rate"),
            (.live(reading(0)), "120 beats per minute", "Heart rate"),
            (.stopped(reading(61)), "no reading for under a minute", "Heart rate"),
            (.stopped(reading(1)), "no reading for 1 minute", "Heart rate"),
            (.stopped(reading(0)), "no reading for 2 minutes", "Heart rate"),
            (.missing(isConnected: true), "not available", "Heart rate"),
            (.notSetUp, "set up", "Heart rate"),
        ],
    )
    func text(status: HeartRateStatus, spoken: String, title: String) {
        let locale = Locale(identifier: "en_US")
        #expect(status.spoken(at: Self.start + 120, locale: locale) == spoken)
        #expect(status.title == title)
    }

    @Test("A reading of this workout beats everything; one from before it counts for nothing")
    func readingWins() {
        let changes: [(inout HeartRateSignals) -> Void] = [
            { $0.hasWatch = false }, { $0.access = .off }, { $0.access = .notAsked },
            { $0.access = .unavailable }, { $0.asksForHeartRate = true },
        ]
        for change in changes {
            let own = Self.signals { change(&$0)
                $0.reading = Self.reading(5)
            }
            #expect(own.status(at: Self.start + 5) == .live(Self.reading(5)))
            #expect(own.status(at: Self.start + 90) == .stopped(Self.reading(5)))
        }
        #expect(status(0) { $0.reading = Self.reading(-5) } == .looking(isConnected: false))
    }

    @Test("After a relaunch, an old reading from Apple Health waits while the Watch's is sought")
    func relaunched() {
        let old = Self.reading(500)
        let change = { (signals: inout HeartRateSignals) in
            signals.soughtAt = Self.start + 600
            signals.kept = old
        }
        #expect(status(601, change) == .looking(isConnected: false))
        #expect(status(630, change) == .stopped(old))
        #expect(status(601) { change(&$0)
            $0.kept = Self.reading(590)
        }
            == .live(Self.reading(590)))
    }
}

/// What the status is worked out from, as the session and the link hear of it.
extension PhoneLinkTests {
    @Test("Started right after another, a workout looks for its own reading, not the last one's")
    func notTheLastOnes() throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let now = Date.now
        session.start(on: workout.id, at: now - 600)
        let read = HeartRate(beatsPerMinute: 120, at: now - 2)
        session.take(read, for: session.workoutSession?.id)
        #expect(session.heartRateSignals?.status(at: now) == .live(read))
        session.discard()
        session.start(on: workout.id, at: now)
        #expect(try #require(session.heartRateSignals).start < read.at)
        #expect(session.heartRateSignals?.reading == nil)
        #expect(session.heartRate == nil)
    }

    @Test("The Watch paired, then joining, then gone, and a joining Watch's first reading's wait")
    func heartRateSource() async {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let (hasWatch, told) = AsyncStream.makeStream(of: Bool.self)
        var queue = WatchQueue.unavailable
        queue.hasWatch = hasWatch
        let joinedAt = Date.now + 100
        let link = PhoneLink(
            session: session,
            mirror: fake.mirror,
            queue: queue,
            defaults: defaults,
            now: { joinedAt },
        )
        #expect(session.heartRateSignals == nil)
        session.start(on: workout.id, at: .now)
        #expect(session.heartRateSignals?.hasWatch == false)
        told.yield(true)
        #expect(await eventually { session.heartRateSignals?.hasWatch == true })
        fake.watch.yield(.connected)
        #expect(await eventually { session.heartRateSignals?.isConnected == true })
        #expect(session.heartRateSignals?.soughtAt == joinedAt)
        fake.watch.yield(.disconnected)
        #expect(await eventually { session.heartRateSignals?.isConnected == false })
        _ = link
    }

    @Test(
        "Looked for again, the Watch is asked, and its app opened only if it never had the workout",
    )
    func looksAgain() async throws {
        let workout = WatchFixture.benchWorkout
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let fake = FakeMirror()
        let queued = Mutex<[LinkMessage]>([])
        let queue = WatchQueue(received: AsyncStream { $0.finish() }, send: { data in
            if let message = LinkMessage.decoded(from: data) {
                queued.withLock { $0.append(message) }
            }
        })
        let clock = Mutex(Date.now)
        let link = PhoneLink(
            session: session,
            mirror: fake.mirror,
            queue: queue,
            defaults: defaults,
            now: { clock.withLock { $0 } },
        )
        session.start(on: workout.id, at: .now)
        let id = try #require(session.workoutSession?.id)
        #expect(await eventually { fake.opened.withLock { $0 } == 1 })
        clock.withLock { $0 += PhoneLink.openWait }
        session.lookForHeartRate(at: clock.withLock { $0 })
        let hellos = { queued.withLock { $0 }.filter { $0.body == .hello && $0.session == id } }
        #expect(hellos().count == 1)
        // Once: the first still waits for its answer.
        session.lookForHeartRate(at: clock.withLock { $0 })
        #expect(hellos().count == 1)
        #expect(fake.opened.withLock { $0 } == 1)
        try link.openForOneNeverHad(id, answering: #require(hellos().first?.ask))
        #expect(await eventually { fake.opened.withLock { $0 } == 2 })
    }
}

extension HeartRatesKeptTests {
    @Test("Set up from the button: the sheet is asked once, and Log's prompt goes with its answer")
    func setsUp() async throws {
        for answer in [HealthAccess.on, .off] {
            let fixture = try HealthFixture()
            let health = FakeHealth(.notAsked)
            health.answer.withLock { $0 = answer }
            let session = fixture.launched(health)
            session.health.refresh()
            session.health.offerAtFinish()
            #expect(session.health.prompt(logHoldsWorkout: true) == .offered)
            var sought: [Bool] = []
            session.onHeartRateSought = { sought.append($0) }
            await session.setUpHeartRate()
            #expect(session.health.access == answer)
            #expect(session.health.prompt(logHoldsWorkout: true) == .nothing)
            #expect(sought == (answer == .on ? [true] : []))
        }
    }
}
