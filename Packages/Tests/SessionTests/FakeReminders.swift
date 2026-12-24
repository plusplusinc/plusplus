import Reminders
import Synchronization

/// Notifications whose permission is set by the test, and which record each ask and each set of
/// reminders.
final class FakeReminders: Sendable {
    struct Refused: Error { }

    let access: Mutex<ReminderAccess>
    /// What iOS's prompt is answered with.
    let answer = Mutex(ReminderAccess.allowed)
    let asks = Mutex(0)
    /// Each set of reminders taken, the last the one waiting.
    let sets = Mutex<[[Reminder]]>([])
    /// Whether the next set is refused.
    let failsNext = Mutex(false)
    private let taps: AsyncStream<Void>
    private let tapped: AsyncStream<Void>.Continuation

    init(_ access: ReminderAccess) {
        self.access = Mutex(access)
        (taps, tapped) = AsyncStream.makeStream()
    }

    var waiting: [Reminder]? {
        sets.withLock { $0.last }
    }

    func tap() {
        tapped.yield()
    }

    var client: ReminderClient {
        ReminderClient(
            access: { self.access.withLock { $0 } },
            ask: {
                self.asks.withLock { $0 += 1 }
                let answer = self.answer.withLock { $0 }
                self.access.withLock { $0 = answer }
            },
            replace: { reminders in
                let fails = self.failsNext.withLock { fails in
                    defer { fails = false }
                    return fails
                }
                guard !fails else { throw Refused() }
                self.sets.withLock { $0.append(reminders) }
            },
            taps: taps,
        )
    }
}
