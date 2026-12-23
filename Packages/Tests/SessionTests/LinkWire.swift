import Foundation
import Health
import Synchronization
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
    /// The Watch app a wire version behind the phone's, as between the two installs of an
    /// update: each side's sends arrive under a version the other does not read.
    let watchIsBehind = Mutex(false)
    /// Whether the Watch's workout session is paused, and how often it was ended.
    let isSessionPaused = Mutex(false)
    let sessionEnds = Mutex(0)
    let watchAppOpens = Mutex(0)
    /// What the phone sent that arrived.
    let fromPhone = Mutex<[LinkMessage]>([])
    /// What the phone sent that failed, so a test can wait for a loss to have happened.
    let lostFromPhone = Mutex<[LinkMessage]>([])

    var phoneMirror: WorkoutMirror {
        WorkoutMirror(
            events: phone.withLock { $0.events },
            openWatchApp: { self.watchAppOpens.withLock { $0 += 1 } },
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
                let data = self.asSentAcrossVersions(data)
                _ = self.watch.withLock { $0.feed.yield(.received(data)) }
            },
        )
    }

    var watchMirror: WorkoutMirror {
        WorkoutMirror(
            events: watch.withLock { $0.events },
            end: { self.sessionEnds.withLock { $0 += 1 } },
            pause: { self.setSession(paused: true) },
            resume: { self.setSession(paused: false) },
            send: { data in
                guard !self.isCut.withLock({ $0 }) else { throw MirrorError.unavailable }
                guard !self.dropsWatchSends.withLock({ $0 }) else { return }
                let data = self.asSentAcrossVersions(data)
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

    /// `data` as it arrives: while the Watch is a version behind, under the version before this
    /// build's, which neither end reads, as the older end does not read this build's.
    private func asSentAcrossVersions(_ data: Data) -> Data {
        guard watchIsBehind.withLock({ $0 }),
              var message = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return data }
        message["wire"] = LinkMessage.version - 1
        return (try? JSONSerialization.data(withJSONObject: message)) ?? data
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
            _ = watch.withLock { $0.feed.yield(paused ? .paused : .resumed) }
        }
        return changed
    }
}
