import Foundation

/// Where a count stands: a rest, a set's "Start in", or a timed set's own count. One value, which
/// the figure (`RestBlock`, in the figures' slot `SlotCount`), the key's fill (`KeyFill`), and what
/// VoiceOver reads (`SpokenRest`) all take, so none of them works it out again from another.
///
/// A count standing still keeps the `ends` it was running to: the figure rolls as `ends` moves
/// (`RestBlock.countdown`), so letting go of it as a count stopped would read as a move.
public enum CountState: Equatable, Sendable {
    /// Not begun: its whole length, unseen.
    case waiting
    /// Running down to `ends`.
    case running(ends: Date)
    /// Held by a pause with `left` seconds to go, keeping its figure
    /// (`RestBlock.figureKey(skips:)`).
    case paused(left: Double, ends: Date = .distantPast)
    /// Standing still with `left` seconds to go, but not by a pause: cut by Skip rest, "Log early",
    /// the workout's end, or its own leaving, a new figure taking it; or full, its set still on the
    /// way.
    case held(left: Double, ends: Date = .distantPast)
    /// Over, and going: still showing what it last did, or 0:00 where it ran out.
    indirect case over(from: Self)

    /// A count to `ends`: running, or, with `left`, standing still there, by a pause or not.
    public init(ends: Date, left: Double?, isPaused: Bool) {
        self = switch left {
        case nil: .running(ends: ends)
        case let left? where isPaused: .paused(left: left, ends: ends)
        case let left?: .held(left: left, ends: ends)
        }
    }

    /// When it reaches 0:00, or would have.
    var ends: Date {
        switch self {
        case .waiting: .distantPast
        case let .running(ends), let .paused(_, ends), let .held(_, ends): ends
        case let .over(last): last.ends
        }
    }

    /// The seconds it stands still at; nil while it runs or waits.
    var stoodLeft: Double? {
        switch self {
        case .waiting, .running: nil
        case let .paused(left, _), let .held(left, _): left
        case let .over(last): last.stoodLeft ?? 0
        }
    }

    /// Whether a pause holds it, or held it as it went.
    var isPaused: Bool {
        switch self {
        case .paused: true
        case let .over(last): last.isPaused
        case .waiting, .running, .held: false
        }
    }

    /// Whether it has begun and is not over, running or standing still.
    var isUnderWay: Bool {
        switch self {
        case .waiting, .over: false
        case .running, .paused, .held: true
        }
    }

    var isOver: Bool {
        if case .over = self { true } else { false }
    }
}
