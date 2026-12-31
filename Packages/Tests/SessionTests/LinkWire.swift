import Foundation
import Health
import Synchronization
@testable import WorkoutRules
@testable import WorkoutStore

/// The mirrored workout session between a phone and a Watch, as a fake a test can cut, hold
/// back, and hand to a relaunched phone app.
final nonisolated class LinkWire: Sendable {
    private struct End {
        var events: AsyncStream<MirrorEvent>
        var feed: AsyncStream<MirrorEvent>.Continuation

        init() {
            (events, feed) = AsyncStream.makeStream(of: MirrorEvent.self)
        }
    }

    private let phone = Mutex(End())
    private let watch = Mutex(End())
    /// Out of reach: every send fails at once, as the link test saw.
    let isCut = Mutex(false)
    /// The phone's sends fail, the Watch's arrive: the phone's answers lost on the way.
    let losesPhoneSends = Mutex(false)
    /// The phone app in the background: the Watch's sends return as sent, and wait here.
    private let held = Mutex<[Data]?>(nil)
    /// The Watch's sends return as sent and never arrive, as one to a phone app that took it
    /// and did nothing with it.
    let dropsWatchSends = Mutex(false)
    /// The Watch app from before a plan carried each set's numbers, as between the two installs
    /// of an update: it reads the phone's plan without them.
    let watchIsBehind = Mutex(false)
    /// Whether the Watch's workout session is paused, and how often it was ended.
    let isSessionPaused = Mutex(false)
    let sessionEnds = Mutex(0)
    let sessionBegins = Mutex(0)
    /// How many sends the Watch made, arrived or not.
    let watchSends = Mutex(0)
    /// How often the Watch mirrored its running workout session again.
    let mirrorsAgain = Mutex(0)
    let watchAppOpens = Mutex(0)
    /// The phone's calls to open the Watch app count, and fail, as one out of reach.
    let opensFail = Mutex(false)
    /// What the phone sent that arrived.
    let fromPhone = Mutex<[LinkMessage]>([])
    /// What the phone sent that failed, so a test can wait for a loss to have happened.
    let lostFromPhone = Mutex<[LinkMessage]>([])

    /// The queued way (`WatchQueue`): what each side queued and the other has yet to take,
    /// delivered only when a test says, in order, however long after, and only to an app that
    /// opened its end, as the system holds it until then.
    private let phoneQueue = Mutex(QueueEnd())
    private let watchQueue = Mutex(QueueEnd())
    /// The phone's Health access as told the Watch: the last one waits for it, as the system's
    /// application context does.
    private let health = AsyncStream.makeStream(
        of: HealthAccess.self,
        bufferingPolicy: .bufferingNewest(1),
    )

    private struct QueueEnd {
        var received: AsyncStream<Data>
        var feed: AsyncStream<Data>.Continuation
        var isOpen = false
        /// What the other side queued for this one, not yet taken.
        var waiting: [Data] = []

        init() {
            (received, feed) = AsyncStream.makeStream(of: Data.self)
        }
    }

    var phoneQueued: WatchQueue {
        queued(onPhone: true)
    }

    var watchQueued: WatchQueue {
        queued(onPhone: false)
    }

    /// The phone's end of the queue, or the Watch's.
    private func queueEnd<R>(onPhone: Bool, _ body: (inout QueueEnd) -> R) -> R {
        onPhone ? phoneQueue.withLock { body(&$0) } : watchQueue.withLock { body(&$0) }
    }

    private func queued(onPhone: Bool) -> WatchQueue {
        WatchQueue(
            received: queueEnd(onPhone: onPhone) { $0.received },
            health: health.stream,
            tellHealth: { access in _ = self.health.continuation.yield(access) },
            open: { self.queueEnd(onPhone: onPhone) { $0.isOpen = true } },
            send: { data in self.queueEnd(onPhone: !onPhone) { $0.waiting.append(data) } },
        )
    }

    /// The messages each side queued that the other has yet to take.
    var waitingForPhone: [LinkMessage] {
        queueEnd(onPhone: true) { $0.waiting }.compactMap { LinkMessage.decoded(from: $0) }
    }

    var waitingForWatch: [LinkMessage] {
        queueEnd(onPhone: false) { $0.waiting }.compactMap { LinkMessage.decoded(from: $0) }
    }

    /// `message` waits for the Watch as if the phone queued it: a copy queued long ago.
    func queueToWatch(_ message: LinkMessage) throws {
        let data = try message.encoded()
        queueEnd(onPhone: false) { $0.waiting.append(data) }
    }

    /// `message` waits for the phone as if the Watch queued it.
    func queueToPhone(_ message: LinkMessage) throws {
        let data = try message.encoded()
        queueEnd(onPhone: true) { $0.waiting.append(data) }
    }

    /// Delivers what the Watch queued to the phone app running now, if it opened its end.
    func deliverToPhone() {
        deliver(onPhone: true)
    }

    func deliverToWatch() {
        deliver(onPhone: false)
    }

    /// The phone app took what the Watch queued and quit before applying it: the system
    /// counts it delivered, and the next launch never sees it.
    func losePhoneQueued() {
        queueEnd(onPhone: true) { $0.waiting = [] }
    }

    private func deliver(onPhone: Bool) {
        queueEnd(onPhone: onPhone) { end in
            guard end.isOpen else { return }
            for data in end.waiting {
                end.feed.yield(data)
            }
            end.waiting = []
        }
    }

    var phoneMirror: WorkoutMirror {
        WorkoutMirror(
            events: phone.withLock { $0.events },
            openWatchApp: {
                self.watchAppOpens.withLock { $0 += 1 }
                if self.opensFail.withLock({ $0 }) {
                    throw MirrorError.unavailable
                }
            },
            send: { data in
                let message = LinkMessage.decoded(from: data)
                guard !self.isCut.withLock({ $0 }), !self.losesPhoneSends.withLock({ $0 })
                else {
                    if let message {
                        self.lostFromPhone.withLock { $0.append(message) }
                    }
                    throw MirrorError.unavailable
                }
                if let message {
                    self.fromPhone.withLock { $0.append(message) }
                }
                let data = self.asOlderWatchReads(data)
                _ = self.watch.withLock { $0.feed.yield(.received(data)) }
            },
        )
    }

    var watchMirror: WorkoutMirror {
        WorkoutMirror(
            events: watch.withLock { $0.events },
            begin: { self.sessionBegins.withLock { $0 += 1 } },
            end: { self.sessionEnds.withLock { $0 += 1 } },
            mirrorAgain: {
                self.mirrorsAgain.withLock { $0 += 1 }
                self.dropsWatchSends.withLock { $0 = false }
                self.losesPhoneSends.withLock { $0 = false }
                self.connect()
            },
            pause: { self.setSession(paused: true) },
            resume: { self.setSession(paused: false) },
            send: { data in
                self.watchSends.withLock { $0 += 1 }
                guard !self.isCut.withLock({ $0 }) else { throw MirrorError.unavailable }
                guard !self.dropsWatchSends.withLock({ $0 }) else { return }
                let isHeld = self.held.withLock { held in
                    held?.append(data)
                    return held != nil
                }
                if !isHeld {
                    _ = self.phone.withLock { $0.feed.yield(.received(data)) }
                }
            },
        )
    }

    /// `data` as the Watch reads it: while it is behind, with no set's own numbers in the plan,
    /// keys its decoder ignores.
    private func asOlderWatchReads(_ data: Data) -> Data {
        guard watchIsBehind.withLock({ $0 }),
              var message = LinkMessage.decoded(from: data),
              case var .state(state) = message.body, var plan = state.plan
        else { return data }
        for index in plan.rows.indices {
            plan.rows[index].setTargets = nil
            plan.rows[index].setWeights = nil
        }
        state.plan = plan
        message.body = .state(state)
        return (try? message.encoded()) ?? data
    }

    /// The link comes up: each side hears of it.
    func connect() {
        isCut.withLock { $0 = false }
        _ = phone.withLock { $0.feed.yield(.connected) }
        _ = watch.withLock { $0.feed.yield(.connected) }
    }

    func cut() {
        isCut.withLock { $0 = true }
        _ = phone.withLock { $0.feed.yield(.disconnected) }
        _ = watch.withLock { $0.feed.yield(.disconnected) }
    }

    /// Another app's workout begins on the Watch, which ends ours, and the link with it, as
    /// Apple documents (`HKError.Code.errorAnotherWorkoutSessionStarted`): the session's
    /// failure, then its end.
    func takeOver() {
        isCut.withLock { $0 = true }
        _ = phone.withLock { $0.feed.yield(.disconnected) }
        _ = watch.withLock { $0.feed.yield(.takenOver) }
        _ = watch.withLock { $0.feed.yield(.ended) }
    }

    /// The Watch's workout session ends with no reason given, as any end the app did not ask
    /// for.
    func stopSession() {
        isCut.withLock { $0 = true }
        _ = phone.withLock { $0.feed.yield(.disconnected) }
        _ = watch.withLock { $0.feed.yield(.ended) }
    }

    /// `message` reaches the Watch as if the phone sent it: one sent earlier and overtaken, or
    /// one a test makes.
    func toWatch(_ message: LinkMessage) throws {
        let data = try message.encoded()
        _ = watch.withLock { $0.feed.yield(.received(data)) }
    }

    /// A heart rate reading on the Watch: once the Watch shows it, it has handled every event
    /// before it.
    func beat(_ reading: HeartRate) {
        _ = watch.withLock { $0.feed.yield(.heartRate(reading)) }
    }

    /// The phone app goes to the background: what the Watch sends waits for `wakePhone()`.
    func sleepPhone() {
        held.withLock { $0 = [] }
    }

    func wakePhone() {
        let waiting = held.withLock { held in
            defer { held = nil }
            return held ?? []
        }
        for data in waiting {
            _ = phone.withLock { $0.feed.yield(.received(data)) }
        }
    }

    /// The phone app quit: a new launch listens on a new stream, read through `phoneMirror`.
    func quitPhone() {
        phone.withLock { end in
            end.feed.finish()
            end = End()
        }
        phoneQueue.withLock { end in
            end.feed.finish()
            let waiting = end.waiting
            end = QueueEnd()
            end.waiting = waiting
        }
    }

    /// The phone app is quit while the Watch's workout session runs on: the mirrored session goes
    /// with it, so neither side's sends arrive until the Watch mirrors again.
    func quitPhoneWithSession() {
        quitPhone()
        dropsWatchSends.withLock { $0 = true }
        losesPhoneSends.withLock { $0 = true }
    }

    /// The Smart Stack's workout card: the system pauses or runs the session by itself.
    func pressCard(paused: Bool) {
        setSession(paused: paused)
    }

    @discardableResult
    private func setSession(paused: Bool) -> Bool {
        let changed = isSessionPaused.withLock { isPaused in
            defer { isPaused = paused }
            return isPaused != paused
        }
        if changed {
            _ = watch.withLock { $0.feed.yield(paused ? .paused(at: .now) : .resumed(at: .now)) }
        }
        return changed
    }
}
