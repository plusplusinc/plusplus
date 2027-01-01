import Foundation

/// A `LiveWorkoutAction` on the wire. Each field but `kind` is optional and left out when nil, so
/// a field added later leaves what an older build sends, and reads, as it was.
public struct WireAction: Codable, Equatable, Sendable {
    var kind: String
    var set: WireSet?
    /// A jump's.
    var row: UUID?
    var seconds: Int?
    var count: WireCount?
    /// A set's numbers: a log's own, when it has them, and a change's.
    var target: WireTarget?
    var weight: WireWeight?
    /// A Continue's: when the pause it ends began, as the device that tapped it saw it, so the
    /// other keeps a pause it heard late as one (`WorkoutSession.resuming(at:since:)`).
    public internal(set) var since: Date?
    /// A log's: the set as the wrist logged it, its exercise's id and name with it, for a phone
    /// whose workout no longer holds its row (`LiveWorkout.loggedInRowGone(_:)`), or holds
    /// another exercise in it (`LiveWorkout.loggedAsAnother(_:)`). A phone build without the
    /// field ignores it, and drops a set of a row gone.
    var logged: WireLogged?
    /// A change's: the one value it changes, a `PlanPart`'s raw value; nil for both. A build
    /// without the field takes both, as the wrist showed them.
    var only: String?

    init(_ action: LiveWorkoutAction) {
        switch action {
        case let .log(set, done): kind = "log"
            self.set = WireSet(set)
            numbers = done
        case let .change(set, to, part): kind = "change"
            self.set = WireSet(set)
            numbers = to
            only = part?.rawValue
        case let .jump(row): kind = "jump"
            self.row = row
        case let .unlog(set): kind = "unlog"
            self.set = WireSet(set)
        case .skipRest: kind = "skipRest"
        case let .extendRest(seconds): kind = "extendRest"
            self.seconds = seconds
        case let .extendCount(seconds): kind = "extendCount"
            self.seconds = seconds
        case let .beginCount(count): kind = "beginCount"
            self.count = WireCount(count)
        case .pause: kind = "pause"
        case .resume: kind = "resume"
        case .finish: kind = "finish"
        case .discard: kind = "discard"
        }
    }

    /// The action, or nil for a kind this build does not know.
    public var action: LiveWorkoutAction? {
        switch kind {
        case "log": set.map { .log($0.planned, done: numbers) }
        case "change":
            if let set, let numbers {
                .change(set.planned, to: numbers, only: only.flatMap(PlanPart.init(rawValue:)))
            } else {
                nil
            }
        case "jump": row.map { .jump(to: $0) }
        case "unlog": set.map { .unlog($0.planned) }
        case "skipRest": .skipRest
        case "extendRest": seconds.map { .extendRest(by: $0) }
        case "extendCount": seconds.map { .extendCount(by: $0) }
        case "beginCount": count.map { .beginCount($0.count) }
        case "pause": .pause
        case "resume": .resume
        case "finish": .finish
        case "discard": .discard
        default: nil
        }
    }

    /// Whether both change the same value or values of the same set, so this one, later, says all
    /// `earlier` did.
    func replaces(_ earlier: Self) -> Bool {
        kind == "change" && earlier.kind == kind && earlier.set == set && earlier.only == only
    }

    /// `target` and `weight` as a set's numbers; nil with no `target`.
    private var numbers: SetNumbers? {
        get { target.map { SetNumbers($0, weight) } }
        set {
            target = newValue.map { WireTarget($0.target) }
            weight = newValue?.weight.map(WireWeight.init)
        }
    }
}
