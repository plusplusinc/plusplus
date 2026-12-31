import Reminders
import Synchronization
import WorkoutStore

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
    /// What the next set waits on before it is taken or refused.
    let sendHold = Mutex<Hold?>(nil)
    /// What the next reads of the permission wait on, one each, answering as it was when asked.
    let holds = Mutex<[Hold]>([])
    private let taps: AsyncStream<Subroutine.ID?>
    private let tapped: AsyncStream<Subroutine.ID?>.Continuation

    init(_ access: ReminderAccess) {
        self.access = Mutex(access)
        (taps, tapped) = AsyncStream.makeStream()
    }

    var waiting: [Reminder]? {
        sets.withLock { $0.last }
    }

    /// Taps a reminder of `subroutine`'s, or with none, one from before a reminder had any.
    func tap(_ subroutine: Subroutine.ID? = nil) {
        tapped.yield(subroutine)
    }

    var client: ReminderClient {
        ReminderClient(
            access: {
                let answer = self.access.withLock { $0 }
                await self.holds.withLock { $0.isEmpty ? nil : $0.removeFirst() }?.waited()
                return answer
            },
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
                await self.sendHold.withLock { $0.take() }?.waited()
                guard !fails else { throw Refused() }
                self.sets.withLock { $0.append(reminders) }
            },
            taps: taps,
        )
    }
}
