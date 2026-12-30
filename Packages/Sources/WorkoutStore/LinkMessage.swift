import Foundation

/// One message between the phone and the Watch over the mirrored workout session's link, as
/// JSON. The Watch sends what the wrist did, numbered (`LinkAction`); the phone, the one that
/// stores the workout, sends the workout as it stands (`LinkState`), so a state heard twice or
/// late changes nothing, and a reconnect needs only each side's "here is what I hold".
public struct LinkMessage: Codable, Equatable, Sendable {
    /// The wire's version: a message of another is dropped. The two apps install together, so
    /// a mismatch lasts only between two installs.
    public static let version = 1

    public enum Body: Codable, Equatable, Sendable {
        /// Sent by the phone as a mirrored session is handed to it, until the Watch answers;
        /// answered by the Watch with its own hello and the actions it holds, and by the phone
        /// with a full state, or its end for a session it does not hold. The Watch sends one too
        /// for the workout it holds when it hears another's end.
        case hello
        case actions([LinkAction])
        case state(LinkState)
        /// The phone's workout is over, or it runs none: its answer to a message for a session
        /// it does not hold.
        case ended(LinkEnd)
        /// The Watch's heart rate, for the phone to show, sent as the number the Watch shows
        /// changes. It asks and confirms nothing. A phone build before it can't read the message
        /// and drops it, and a Watch build before it sends none, so the wire's version stays.
        case heartRate(WireHeartRate)
        /// The Watch's heart rate through a workout the phone finished, sent once its end is
        /// heard. A phone build before it drops the message, and shows none.
        case heartRates(LinkHeartRates)
        /// The Watch's answer to a queued hello for a workout it never had, with the hello's
        /// `ask`: the phone opens the Watch app for it. Sent only to a hello with one, so a
        /// phone build before it gets none.
        case neverHad(ask: UUID)
    }

    /// The session the phone's end goes under when it runs no workout: all zeros, which no
    /// workout session's random id is. Older builds read it as another workout's end.
    public static let noWorkout = UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0))

    public var wire: Int
    /// The workout session it is about (`WorkoutSession.id`); one for another is dropped.
    public var session: UUID
    public var body: Body
    /// A queued hello's: which launch of the phone's app asks, for the Watch's `neverHad` to
    /// name. An answer to an earlier launch opens nothing, as the Watch may have taken the
    /// workout since. Nil on every other message, and from a phone build before it; a Watch build
    /// before it ignores it.
    public var ask: UUID?

    public init(session: UUID, body: Body, ask: UUID? = nil) {
        wire = Self.version
        self.session = session
        self.body = body
        self.ask = ask
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// The message in `data`, or nil for one that does not decode or is another version's.
    public static func decoded(from data: Data) -> Self? {
        guard let message = try? JSONDecoder().decode(Self.self, from: data),
              message.wire == version
        else { return nil }
        return message
    }
}

/// Something the wrist did, numbered from 1 within its workout session. The Watch keeps it until
/// a state confirms it (`LinkState.watchSeq`); the phone applies each above the highest it has
/// applied, in order, at its own `at`, so a rest starts where the wrist tapped however late the
/// phone hears.
public struct LinkAction: Codable, Equatable, Sendable {
    public var seq: Int
    public var at: Date
    public var action: WireAction

    public init(seq: Int, at: Date, action: LiveWorkoutAction) {
        self.seq = seq
        self.at = at
        self.action = WireAction(action)
    }
}

/// The phone's workout as it stands. `rev` rises with every one it sends, and the Watch keeps
/// only the highest; `watchSeq` is the highest Watch action in it. The plan rides along after a
/// (re)connect and after an edit to the workout; otherwise the Watch keeps the last one.
/// `planRev` names the plan it goes with, the `rev` of the state that last carried it, so a
/// Watch whose copy of that state was lost, or came after a later one, asks for it again.
/// Nil from a phone build before it, whose Watch never asks. `zones` are the person's, for the
/// heart rate each ride is held to.
public struct LinkState: Codable, Equatable, Sendable {
    public var rev: Int
    public var watchSeq: Int
    public var plan: WirePlan?
    public var planRev: Int?
    public var session: WireSession

    public init(
        rev: Int,
        watchSeq: Int,
        plan: Workout?,
        zones: [HeartRateRange] = [],
        planRev: Int? = nil,
        session: WorkoutSession,
    ) {
        self.rev = rev
        self.watchSeq = watchSeq
        self.plan = plan.map { WirePlan($0, zones: zones) }
        self.planRev = planRev
        self.session = WireSession(session)
    }
}

/// The heart rate through a workout, as the Watch read it: whole beats a minute, each with the
/// seconds since the first, so an hour of readings takes a few kilobytes.
public struct LinkHeartRates: Codable, Equatable, Sendable {
    var start: Date
    var seconds: [Int]
    var beats: [Int]

    /// Readings past this many are thinned evenly, well inside what a queued transfer carries.
    static let limit = 1500

    /// Nil with none to send.
    public init?(_ readings: [HeartRate]) {
        guard let first = readings.first else { return nil }
        let step = (readings.count + Self.limit - 1) / Self.limit
        let kept = stride(from: 0, to: readings.count, by: step).map { readings[$0] }
        start = first.at
        seconds = kept.map { Int($0.at.timeIntervalSince(first.at).rounded()) }
        beats = kept.map { Int($0.beatsPerMinute.rounded()) }
    }

    public var readings: [HeartRate] {
        zip(seconds, beats).map { second, beats in
            HeartRate(beatsPerMinute: Double(beats), at: start.addingTimeInterval(Double(second)))
        }
    }
}

/// How the phone's workout ended, for the Watch's last page.
public struct LinkEnd: Codable, Equatable, Sendable {
    /// Finished and kept; false for discarded, or none running.
    public var finished: Bool
    public var name: String
    /// The sets done, as Log counts them (`WorkoutSession.setsDone`).
    public var sets: Int
    public var elapsed: Double
    /// The highest Watch action the phone has applied to the finished workout, those the Watch
    /// did before its Finish joining it however late they are heard; the Watch sends again any
    /// above it. Nil from a phone build before it, and for a discard, which keeps none.
    public var watchSeq: Int?

    public init(finished: Bool, name: String, sets: Int, elapsed: Double, watchSeq: Int? = nil) {
        self.finished = finished
        self.name = name
        self.sets = sets
        self.elapsed = elapsed
        self.watchSeq = watchSeq
    }

    /// `session` as it ended at `date`, with the Watch's actions up to `watchSeq` applied; nil
    /// `session` for one discarded or not running.
    public init(_ session: WorkoutSession?, at date: Date, watchSeq: Int? = nil) {
        finished = session?.endedAt != nil
        name = session?.workoutName ?? ""
        sets = session?.setsDone ?? 0
        elapsed = session.map { Double($0.elapsed(at: date).components.seconds) } ?? 0
        self.watchSeq = finished ? watchSeq : nil
    }
}
