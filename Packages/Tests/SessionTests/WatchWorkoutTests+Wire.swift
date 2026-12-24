import Foundation
import Health
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

extension LinkedWorkout {
    /// The Watch's copy of `live`, as the phone's first state brings it.
    init(copying live: LiveWorkout) {
        self.init()
        take(
            LinkState(rev: 1, watchSeq: 0, plan: live.workout, session: live.workoutSession),
            for: live.workoutSession.id,
        )
    }
}

extension WatchWorkoutTests {
    /// The link from the phone's side: what it sends the Watch, and what the Watch sends back,
    /// every send failing with `sendsFail`, as out of reach. The Watch's waits run on `timer`,
    /// and `recovers` is whether the system kept a workout session through a relaunch. With
    /// `late`, the system's recovery and a Start's begin each take that many seconds of `slow`.
    /// With `heartRatesHang`, a send of them never returns.
    final class Wire: Sendable {
        private let sent = Mutex<[LinkMessage]>([])
        private let events: AsyncStream<MirrorEvent>
        private let phone: AsyncStream<MirrorEvent>.Continuation
        private let sendsFail: Bool
        private let recovers: Bool
        private let heartRatesHang: Bool
        private let late: (recover: Int, begin: Int)?
        /// How often the Watch ended its workout session, and what it last kept for a relaunch.
        let ends = Mutex(0)
        let kept = Mutex<Data?>(nil)
        /// When the Watch ran its workout session from, each time it did.
        let runs = Mutex<[Date]>([])
        /// The Watch's time, where a test moves it.
        let moment = Mutex<Date?>(nil)
        let timer = StepClock()
        let slow = StepClock()

        init(
            sendsFail: Bool = false,
            recovers: Bool = false,
            late: (recover: Int, begin: Int)? = nil,
            heartRatesHang: Bool = false,
        ) {
            (events, phone) = AsyncStream.makeStream(of: MirrorEvent.self)
            self.sendsFail = sendsFail
            self.recovers = recovers
            self.late = late
            self.heartRatesHang = heartRatesHang
        }

        @MainActor func watch(saved: Data? = nil, now: Date? = nil) -> WatchWorkout {
            let mirror = WorkoutMirror(
                events: events,
                begin: { [slow, late] in
                    if let late { try? await slow.sleep(for: .seconds(late.begin)) }
                },
                run: { [self] start in runs.withLock { $0.append(start) } },
                end: { [self] in ends.withLock { $0 += 1 } },
                recover: { [recovers, slow, late] in
                    if let late { try? await slow.sleep(for: .seconds(late.recover)) }
                    return recovers
                },
                send: { [self] data in
                    if let message = LinkMessage.decoded(from: data) {
                        sent.withLock { $0.append(message) }
                        if heartRatesHang, case .heartRates = message.body {
                            // Nothing moves `slow` on, and a cancel doesn't end it either.
                            await Task { try? await slow.sleep(for: .seconds(1)) }.value
                        }
                    }
                    if sendsFail {
                        throw MirrorError.unavailable
                    }
                },
            )
            let watch = WatchWorkout(
                mirror: mirror,
                saved: saved,
                write: { [self] data in kept.withLock { $0 = data } },
                haptic: { _ in },
                now: { [self] in moment.withLock { $0 } ?? now ?? .now },
                timer: timer,
            )
            watch.listen()
            return watch
        }

        func phoneSends(_ body: LinkMessage.Body, session: UUID) throws {
            try phone.yield(.received(LinkMessage(session: session, body: body).encoded()))
        }

        /// Another app's workout begins, which ends ours.
        func takeOver() {
            phone.yield(.takenOver)
        }

        /// The workout session reads a heart rate.
        func beat(_ reading: HeartRate) {
            phone.yield(.heartRate(reading))
        }

        /// The phone's first state of `live`, with its plan; its workout session's id.
        @discardableResult
        func phoneSendsState(of live: LiveWorkout) throws -> UUID {
            let id = live.workoutSession.id
            let state = LinkState(
                rev: 1,
                watchSeq: 0,
                plan: live.workout,
                session: live.workoutSession,
            )
            try phoneSends(.state(state), session: id)
            return id
        }

        /// How many times the Watch sent `body` for `session`.
        func sent(_ body: LinkMessage.Body, session: UUID) -> Int {
            sent.withLock { $0.count { $0.body == body && $0.session == session } }
        }

        /// Whether the Watch has handled all the phone sent: it takes the phone's messages in
        /// order, so once it answers a hello sent last, it has handled those before it.
        @MainActor func handledAll(session: UUID) async throws -> Bool {
            let answers = sent(.hello, session: session)
            try phoneSends(.hello, session: session)
            return await eventually { sent(.hello, session: session) > answers }
        }
    }
}
