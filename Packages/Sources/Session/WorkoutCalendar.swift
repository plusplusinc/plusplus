import Calendars
import Foundation
import Observation
import OSLog

/// Whether the workouts coming are kept in Calendar, as the screen shows it.
public enum CalendarStatus: Sendable {
    /// Not turned on, or iOS never asked.
    case off
    case on
    /// Turned on, without the full access that iOS Settings alone can now give.
    case refused
}

/// The workouts coming, kept in a calendar of the app's own: whether they are, chosen on this
/// device and kept on it with the calendar's id and its events', as iOS's permission is; the ask
/// for that permission; and the calendar, kept to the plan the session hands over
/// (`AppSession.followUpcoming()`). Nothing here asks for permission but `choose(_:)`.
///
/// What was chosen and the calendar's id say all there is to do: on, the calendar is written; off
/// with an id still kept, it is still to be deleted. So a write or a delete that fails, or that
/// waits for access, is made at the next `refresh()`. The id is kept while the calendar can't be
/// found, as it may only be late to sync.
@Observable
public final class WorkoutCalendar {
    /// As chosen, whatever iOS allows and whether or not the calendar is there (`status`).
    private var isOn: Bool
    /// Whether the last look didn't find the calendar made before. It reads off until a look does,
    /// or it is turned on again, which makes another.
    private var isMissing = false
    /// As of the last read; nil until the first.
    private var access: CalendarAccess?
    /// How many choices to turn it on are waiting on iOS's prompt.
    private var asking = 0

    @ObservationIgnored private let client: CalendarClient
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date
    /// Nil until the session knows it, and the calendar stays as it is until then.
    @ObservationIgnored private var plan: CalendarPlan?
    /// Counts the choices, so one made during a write isn't undone by what the write found.
    @ObservationIgnored private var choices = 0
    /// Whether it was turned on since the calendar was last found, so another may be made.
    @ObservationIgnored private var makesAnother = false
    /// Whether something changed since the write under way began.
    @ObservationIgnored private var isStale = false
    @ObservationIgnored private var writing: Task<Void, Never>?

    static let isOnKey = "calendarIsOn"
    static let idKey = "calendarID"
    static let writtenKey = "calendarEventIDs"
    /// Every key this keeps on the device, for a reset.
    public static let keys = [isOnKey, idKey, writtenKey]

    /// `now` is the phone's clock, not the session's day.
    public init(
        client: CalendarClient,
        defaults: UserDefaults = .standard,
        now: @escaping () -> Date = { .now },
    ) {
        self.client = client
        self.defaults = defaults
        self.now = now
        isOn = defaults.bool(forKey: Self.isOnKey)
    }

    public var status: CalendarStatus {
        guard isOn else { return .off }
        return switch access {
        case .allowed: isMissing ? .off : .on
        case .refused: .refused
        case .notAsked, nil: .off
        }
    }

    /// Whether a switch shows it on: only while it is, or while iOS's prompt is up for it, so the
    /// switch doesn't go back under the prompt.
    public var isShownOn: Bool {
        asking > 0 || status == .on
    }

    /// Turns it on or off. The one place iOS is asked for permission: turned on without it, its
    /// prompt comes up, and this returns once it is answered. Refused, the choice is kept, so the
    /// calendar starts once access is given in iOS Settings. Off, the calendar is deleted.
    public func choose(_ isOn: Bool) async {
        choices += 1
        let choice = choices
        if isOn, client.access() != .allowed {
            asking += 1
            defer { asking -= 1 }
            do {
                try await client.ask()
            } catch {
                Logger.session.error("Calendar access wasn't asked for: \(error)")
            }
            guard choice == choices else { return }
        }
        keep(isOn)
        makesAnother = isOn
        isMissing = false
        refresh()
    }

    /// Reads iOS's answer again, and brings the calendar to the plan, at launch and as the app
    /// comes back to the front: access may have changed in iOS Settings, and the calendar in
    /// Calendar.
    public func refresh() {
        let answer = client.access()
        if access != answer {
            access = answer
        }
        write()
    }

    /// Takes what the calendar should hold, as the session hands it over at each change to what
    /// it is worked out from.
    func follow(_ plan: CalendarPlan) {
        guard plan != self.plan else { return }
        self.plan = plan
        write()
    }

    /// Returns once every change so far has reached the calendar.
    func landed() async {
        await writing?.value
    }

    private var id: String? {
        get { defaults.string(forKey: Self.idKey) }
        set { defaults.set(newValue, forKey: Self.idKey) }
    }

    /// The events this install wrote. Kept when the calendar can't be found, to find it by later.
    private var written: [PlacedEvent] {
        get {
            defaults.data(forKey: Self.writtenKey)
                .flatMap { try? JSONDecoder().decode([PlacedEvent].self, from: $0) } ?? []
        }
        set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.writtenKey) }
    }

    private func keep(_ isOn: Bool) {
        self.isOn = isOn
        defaults.set(isOn, forKey: Self.isOnKey)
    }

    /// Writes the calendar as everything stands: one write at a time, and changes that come
    /// during one share the next.
    private func write() {
        isStale = true
        guard writing == nil else { return }
        writing = Task {
            while isStale {
                isStale = false
                await writeOnce()
            }
            writing = nil
        }
    }

    private func writeOnce() async {
        guard access == .allowed else { return }
        let writer = WorkoutCalendarWriter(client: client)
        do {
            if !isOn {
                guard let id else { return }
                if try await writer.remove(id, written: written, now: now()) {
                    self.id = nil
                    written = []
                }
            } else if let plan {
                try await write(plan, with: writer)
            }
        } catch {
            Logger.session.error("The calendar wasn't written: \(error)")
        }
    }

    private func write(_ plan: CalendarPlan, with writer: WorkoutCalendarWriter) async throws {
        let choice = choices
        let place = await writer.place(
            for: plan,
            id: id,
            makesAnother: makesAnother,
            written: written,
            now: now(),
        )
        if case let .found(found) = place {
            id = found
        }
        if choice == choices {
            switch place {
            case .found:
                makesAnother = false
                isMissing = false
            case .notNeeded: break
            case .missing: isMissing = true
            case .refused: keep(false)
            }
        }
        guard case let .found(found) = place else { return }
        try await writer
            .write(plan, in: found, written: written, now: now()) { @MainActor [weak self] in
                self?.written = $0
            }
    }
}
