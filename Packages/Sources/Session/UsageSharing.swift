import Foundation
import Observation
import OSLog
import Usage

/// Sharing usage data: whether the person chose to, what waits to be sent, and their request to
/// delete what was. Nothing is made, kept, or sent before they choose to share
/// (`AppSession.shareUsage()`), and a build with no client never asks.
///
/// Everything it keeps is on the device and not in the store, as the choice is this phone's.
@Observable
public final class UsageSharing {
    /// The finished workouts there are as sharing starts, so what is sent counts from the
    /// person's first one, not from the day they agreed.
    struct History {
        var count = 0
        var first: Date?
        var latest: Finish?

        struct Finish {
            let id: UUID
            let startedAt: Date
            let endedAt: Date
        }
    }

    public enum Answer: String, Codable {
        case shares
        case declined
    }

    /// All that is kept, under one key.
    private struct Kept: Codable {
        var answer: Answer?
        /// The random number what is sent goes under, from the first time they share until they
        /// have it deleted.
        var person: UUID?
        var firstFinish: Date?
        var finishes = 0
        /// The last finish told, so turning sharing off and on tells none twice.
        var lastFinish: UUID?
        var lastOpened: Date?
        var hasSent = false
        var deleteAskedAt: Date?
        var waiting: [UsageMessage] = []
    }

    /// What the person chose, on Log or in Settings; nil until then.
    public private(set) var answer: Answer?
    /// Whether anything may have reached PostHog under the current number, so there is something
    /// to delete.
    public private(set) var hasSent: Bool
    private var deleteAskedAt: Date?
    /// The thanks that takes the ask's place on Log for a moment. In memory only.
    private(set) var isThanking = false

    @ObservationIgnored private var kept: Kept
    @ObservationIgnored private var sending: Task<Void, Never>?
    @ObservationIgnored private let client: UsageClient?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let calendar: Calendar

    /// The key everything is kept under, for a reset.
    public static let key = "usageSharing"
    /// How long a delete may take, as Settings says: PostHog clears events at weekends, and its
    /// backups about two weeks later.
    static let deleteDays = 30

    public init(
        client: UsageClient?,
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
    ) {
        self.client = client
        self.defaults = defaults
        self.calendar = calendar
        let kept = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(Kept.self, from: $0) } ?? Kept()
        self.kept = kept
        answer = kept.answer
        hasSent = kept.hasSent
        deleteAskedAt = kept.deleteAskedAt
    }

    public var isShared: Bool {
        answer == .shares
    }

    /// Whether this build can send any, so whether Log asks and Settings has the card.
    public var isAvailable: Bool {
        client != nil
    }

    /// When the person asked for a delete that may still be under way at `now`; nil otherwise.
    public func deleteUnderWay(at now: Date) -> Date? {
        guard let deleteAskedAt, days(from: deleteAskedAt, to: now) < Self.deleteDays else {
            return nil
        }
        return deleteAskedAt
    }

    /// Starts sharing, with the start and finish of the latest workout and nothing before it.
    func share(_ history: History) {
        guard isAvailable, !isShared else { return }
        keep {
            $0.answer = .shares
            $0.person = $0.person ?? UUID()
            $0.firstFinish = $0.firstFinish ?? history.first
            $0.finishes = history.count
        }
        if let latest = history.latest, latest.id != kept.lastFinish {
            tell(.workoutStarted(day: day(of: latest.startedAt)), at: latest.startedAt)
            tellFinish(latest.id, at: latest.endedAt)
        }
        send()
    }

    /// Log's ×, or Settings' switch turned off: nothing more is sent, not even what waits, but
    /// for a delete asked for before.
    public func stop() {
        isThanking = false
        let person = kept.person
        keep {
            $0.answer = .declined
            $0.waiting.removeAll { $0.person == person }
        }
    }

    /// Asks for everything sent so far to be deleted, and stops sharing. The number is forgotten
    /// here, so sharing again starts as someone new. With no connection, the request waits.
    public func requestDelete(at now: Date) {
        guard hasSent, let person = kept.person else { return }
        stop()
        keep {
            let waiting = $0.waiting + [UsageMessage(.deleteRequested, of: person, at: now)]
            $0 = Kept(answer: .declined, deleteAskedAt: now, waiting: waiting)
        }
        send()
    }

    func thank() {
        isThanking = true
    }

    /// The thanks' OK, its fill run out, or Log left: it goes.
    public func endThanks() {
        isThanking = false
    }

    /// The app is open at `now`: told the first time each day. Whatever waits is tried again.
    func opened(workoutsSaved: Int, hasRoutine: Bool, at now: Date) {
        if isShared,
           kept.lastOpened.map({ calendar.isDate($0, inSameDayAs: now) }) != true
        {
            keep { $0.lastOpened = now }
            tell(
                .appOpened(
                    day: day(of: now),
                    workoutsSaved: workoutsSaved,
                    hasRoutine: hasRoutine,
                ),
                at: now,
            )
        }
        send()
    }

    func started(at date: Date) {
        guard isShared else { return }
        tell(.workoutStarted(day: day(of: date)), at: date)
        send()
    }

    func finished(_ id: UUID, at date: Date) {
        guard isShared else { return }
        keep {
            $0.firstFinish = $0.firstFinish ?? date
            $0.finishes += 1
        }
        tellFinish(id, at: date)
        send()
    }

    private func tellFinish(_ id: UUID, at date: Date) {
        keep { $0.lastFinish = id }
        tell(.workoutFinished(day: day(of: date) ?? 0, number: kept.finishes), at: date)
    }

    private func tell(_ event: UsageEvent, at date: Date) {
        guard let person = kept.person else { return }
        keep { $0.waiting.append(UsageMessage(event, of: person, at: date)) }
    }

    /// Sends what waits, one request at a time, and keeps it all until PostHog has taken it: what
    /// it didn't take goes with the next thing told, or the next time the app is opened.
    private func send() {
        guard let client, sending == nil, !kept.waiting.isEmpty else { return }
        sending = Task {
            while !kept.waiting.isEmpty {
                let batch = kept.waiting
                // From before it goes: one whose answer is lost may have arrived.
                if !hasSent, batch.contains(where: { $0.person == kept.person }) {
                    keep { $0.hasSent = true }
                }
                do {
                    try await client.send(batch)
                } catch {
                    Logger.session.error("Usage data didn't send: \(error)")
                    break
                }
                let sent = Set(batch.map(\.id))
                keep { $0.waiting.removeAll { sent.contains($0.id) } }
            }
            sending = nil
        }
    }

    /// Returns once nothing is being sent. For tests.
    func sendingEnded() async {
        await sending?.value
    }

    /// Days on the calendar from the first finished workout to `date`; nil before one.
    private func day(of date: Date) -> Int? {
        kept.firstFinish.map { max(0, days(from: $0, to: date)) }
    }

    private func days(from start: Date, to end: Date) -> Int {
        calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: start),
            to: calendar.startOfDay(for: end),
        ).day ?? 0
    }

    /// Changes what is kept, and stores it in the same turn. What Log and Settings read is written
    /// only when it changes, so an event waiting redraws neither.
    private func keep(_ change: (inout Kept) -> Void) {
        change(&kept)
        defaults.set(try? JSONEncoder().encode(kept), forKey: Self.key)
        if answer != kept.answer {
            answer = kept.answer
        }
        if hasSent != kept.hasSent {
            hasSent = kept.hasSent
        }
        if deleteAskedAt != kept.deleteAskedAt {
            deleteAskedAt = kept.deleteAskedAt
        }
    }
}
