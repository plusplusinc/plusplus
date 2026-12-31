import Foundation
import Observation
import OSLog
import Reminders
import WorkoutStore

/// Whether reminders come, as the screen shows it.
public enum ReminderStatus: Sendable {
    /// None chosen, or iOS never asked.
    case off
    case on
    /// Chosen, with notifications off for the app in iOS Settings, where alone they can be turned
    /// on.
    case refused
}

/// Reminders before the workouts coming: how long before, chosen on this device and kept on it,
/// as iOS's permission is; the ask for that permission; and what the system has scheduled, kept to
/// the session's `upcoming` (`AppSession.upcoming`). Nothing here asks for permission but
/// `choose(_:)`.
@Observable
public final class WorkoutReminders {
    /// How long before, as chosen, whatever iOS allows (`status`).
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
    /// The sends, one after another, so an older set never lands last.
    @ObservationIgnored private var sending: Task<Void, Never>?

    static let leadKey = "reminderLead"
    /// Every key this keeps on the device, for a reset.
    public static let keys = [leadKey]

    /// `now` is the phone's clock, which the system goes by, not the session's day.
    public init(
        client: ReminderClient,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now },
    ) {
        self.client = client
        self.defaults = defaults
        self.now = now
        lead = ReminderLead(rawValue: defaults.integer(forKey: Self.leadKey)) ?? .off
    }

    /// Whether reminders come: what is chosen, as iOS allows it.
    public var status: ReminderStatus {
        guard lead != .off else { return .off }
        return switch access {
        case .allowed: .on
        case .refused: .refused
        case .notAsked, nil: .off
        }
    }

    /// The choice as a screen shows it picked: off while none can come and nothing says so, as on
    /// a new phone, where the choice came over and the permission didn't.
    public var shownLead: ReminderLead {
        choosing > 0 || status != .off ? lead : .off
    }

    /// The next reminder to come, as the system is handed it; nil while none is.
    public var next: Reminder? {
        wanted?.first
    }

    /// Chooses how long before. The one place iOS is asked for permission: at the first choice
    /// but off, its prompt comes up, and this returns once it is answered. Refused, the choice is
    /// kept, so reminders start once notifications are turned on in iOS Settings.
    ///
    /// It reads iOS's answer itself, and goes by that whatever a `refresh()` meanwhile reads: the
    /// prompt coming up and going has the app come back to the front, which refreshes.
    public func choose(_ lead: ReminderLead) async {
        choosing += 1
        defer { choosing -= 1 }
        self.lead = lead
        defaults.set(lead.rawValue, forKey: Self.leadKey)
        var answer = await client.access()
        if self.lead != .off, answer == .notAsked {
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

    /// Sends the system the reminders there should be, if they differ from the last sent.
    private func schedule() {
        guard let wanted, wanted != sent else { return }
        sent = wanted
        let previous = sending
        sending = Task { [client] in
            await previous?.value
            do {
                try await client.replace(wanted)
            } catch {
                Logger.session.error("The reminders weren't scheduled: \(error)")
                sent = nil
            }
        }
    }

    /// The reminders there should be; nil while that isn't known.
    private var wanted: [Reminder]? {
        guard lead != .off else { return [] }
        guard let access else { return nil }
        guard access == .allowed else { return [] }
        return upcoming.map {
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
