/// The part of the day a subroutine's workouts start in, whose name its card has: Morning before
/// noon, Afternoon from noon until 5:00 PM, Evening from then on.
public enum DayPart: Sendable {
    case morning
    case afternoon
    case evening

    /// The part `minutes` after midnight is in.
    public init(at minutes: Int) {
        self = switch minutes {
        case ..<(12 * 60): .morning
        case ..<(17 * 60): .afternoon
        default: .evening
        }
    }

    public var name: String {
        switch self {
        case .morning: "Morning"
        case .afternoon: "Afternoon"
        case .evening: "Evening"
        }
    }
}

extension Subroutine {
    /// The part of the day it is in, by its `mainTime`.
    public var dayPart: DayPart {
        DayPart(at: mainTime)
    }

    /// The time most of its training days have, the earliest of those that tie; with no day
    /// chosen, the usual one.
    var mainTime: Int {
        let days = Dictionary(grouping: usedTimes) { $0 }
        let most = days.max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }
        return most?.key ?? times.usual
    }

    /// Each training day's time; with no day chosen, the usual one alone.
    var usedTimes: [Int] {
        trainingDays.isEmpty ? [times.usual] : trainingDays.map(times.time(on:))
    }
}
