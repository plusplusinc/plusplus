import Foundation
import Observation
import OSLog
import Reminders
import WorkoutStore

/// Whether reminders come, as the screen shows it.
public enum ReminderStatus: Sendable {
    /// Not turned on, or iOS never asked.
    case off
    case on
    /// Turned on, with notifications off for the app in iOS Settings, where alone they can be
    /// turned on.
    case refused
}

/// Reminders before the workouts coming: whether they come and how long before, chosen on this
/// device and kept on it, as iOS's permission is; the ask for that permission; and what the system
/// has scheduled, kept to the session's `upcoming` (`AppSession.upcoming`). Nothing here asks for
/// permission but `choose(_:)`.
@Observable
public final class WorkoutReminders {
    /// As chosen, whatever iOS allows (`status`).
    private var isOn: Bool
    /// How long before, as last chosen, kept while they are off.
    public private(set) var lead: ReminderLead
    /// As of the last read; nil until the first.
    private var access: ReminderAccess?
    /// How many choices are being made, iOS's prompt perhaps up for one.
    private var choosing = 0

    @ObservationIgnored let client: ReminderClient
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    /// The workouts coming; nil until the session knows them, and what an earlier launch
    /// scheduled stays until then.
    private var upcoming: [UpcomingWorkout]?
    /// Counts the reads begun, so one that comes back after a later one began is dropped.
    @ObservationIgnored private var readsBegun = 0
    /// The reminders last sent, so the same ones aren't sent again; nil before any, and after a
    /// send that failed.
    @ObservationIgnored private var sent: [Reminder]?
    /// Counts the sends, so each knows whether a later one follows, the same reminders' too.
    @ObservationIgnored private var sendsBegun = 0
    /// The sends, one after another, so an older set never lands last.
    @ObservationIgnored private var sending: Task<Void, Never>?

    static let isOnKey = "remindersAreOn"
    /// The minutes before.
    static let leadKey = "reminderLead"
    /// Every key this keeps on the device, for a reset.
    public static let keys = [isOnKey, leadKey]

    /// `now` is the phone's clock, which the system goes by, not the session's day.
    public init(
        client: ReminderClient,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now },
    ) {
        self.client = client
        self.defaults = defaults
        self.now = now
        let minutes = defaults.integer(forKey: Self.leadKey)
        if defaults.object(forKey: Self.isOnKey) != nil {
            isOn = defaults.bool(forKey: Self.isOnKey)
            lead = ReminderLead(minutes: minutes)
        } else {
            // From before the switch, when the minutes alone were stored, 5 or 10, and 0 was off.
            isOn = minutes > 0
            lead = minutes > 0 ? ReminderLead(minutes: minutes) : .initial
        }
    }

    /// Whether reminders come: what is chosen, as iOS allows it.
    public var status: ReminderStatus {
        guard isOn else { return .off }
        return switch access {
        case .allowed: .on
        case .refused: .refused
        case .notAsked, nil: .off
        }
    }

    /// Whether a switch shows them on: only while they are, or while iOS's prompt is up for them,
    /// so the switch doesn't go back under the prompt. Off on a new phone, where the choice came
    /// over and the permission didn't; and off refused, though a choice is being made.
    public var isShownOn: Bool {
        status == .on || (isOn && choosing > 0 && status != .refused)
    }

    /// The next reminder as it comes, or would with them on, as the system is handed it; nil with
    /// no workout coming.
    public var next: Reminder? {
        reminders?.first
    }

    /// Turns them on, `lead` before as last chosen, or off. The one place iOS is asked for
    /// permission: turned on without it, its prompt comes up, and this returns once it is
    /// answered. Refused, the choice is kept, so reminders start once notifications are turned on
    /// in iOS Settings.
    ///
    /// It reads iOS's answer itself, and goes by that whatever a `refresh()` meanwhile reads: the
    /// prompt coming up and going has the app come back to the front, which refreshes.
    public func choose(_ isOn: Bool) async {
        choosing += 1
        defer { choosing -= 1 }
        self.isOn = isOn
        keep()
        var answer = await client.access()
        if self.isOn, answer == .notAsked {
            do {
                try await client.ask()
            } catch {
                Logger.session.error("Notifications weren't asked for: \(error)")
            }
            answer = await client.access()
        }
        // One still being read may be from before the prompt was answered.
        readsBegun += 1
        take(answer)
    }

    /// Chooses how long before, at each minute a ruler passes too.
    public func choose(_ lead: ReminderLead) {
        guard lead != self.lead else { return }
        self.lead = lead
        keep()
        schedule()
    }

    /// Both, always: the minutes alone read as from before the switch.
    private func keep() {
        defaults.set(isOn, forKey: Self.isOnKey)
        defaults.set(lead.minutes, forKey: Self.leadKey)
    }

    /// Reads iOS's answer again, and brings what is scheduled to it, at launch and as the app
    /// comes back to the front: it may have changed in iOS Settings, as may the clock's 12 or 24
    /// hours.
    public func refresh() async {
        readsBegun += 1
        let read = readsBegun
        let answer = await client.access()
        guard read == readsBegun else { return }
        take(answer)
    }

    private func take(_ answer: ReminderAccess) {
        if access != answer {
            access = answer
        }
        schedule()
    }

    /// Takes the workouts to remind of, as the session hands them over at each change to what
    /// they are worked out from, an edit to the open workout too: the same ones as before, with
    /// their reminders sent, need nothing.
    func follow(_ upcoming: [UpcomingWorkout]) {
        guard upcoming != self.upcoming || sent == nil else { return }
        self.upcoming = upcoming
        schedule()
    }

    /// Returns once every change sent so far has reached the system.
    func landed() async {
        await sending?.value
    }

    /// Sends the system the reminders there should be, if they differ from the last sent. Ones
    /// that others have replaced by the time their turn comes, as at each minute a ruler passes,
    /// are skipped.
    private func schedule() {
        guard let wanted, wanted != sent else { return }
        sent = wanted
        sendsBegun += 1
        let send = sendsBegun
        let previous = sending
        sending = Task { [client] in
            await previous?.value
            guard send == sendsBegun else { return }
            do {
                try await client.replace(wanted)
            } catch {
                Logger.session.error("The reminders weren't scheduled: \(error)")
                // Unless others are to follow.
                if send == sendsBegun {
                    sent = nil
                }
            }
        }
    }

    /// The reminders there should be; nil while that isn't known.
    private var wanted: [Reminder]? {
        guard isOn else { return [] }
        guard let access else { return nil }
        guard access == .allowed else { return [] }
        return reminders
    }

    /// Those of the workouts coming, on or off; nil until they are known.
    private var reminders: [Reminder]? {
        upcoming.map {
            Reminder.reminders(
                of: $0,
                lead: lead,
                now: now(),
                calendar: .current,
                locale: .current,
            )
        }
    }
}
