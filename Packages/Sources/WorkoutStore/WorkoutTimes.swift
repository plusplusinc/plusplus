import Foundation

/// When in the day a week plan's workouts start: at no time, one time for every training day, or
/// one for each (`Choice`). Times are minutes after midnight on the clock wherever the person is,
/// so 6:00 PM stays 6:00 PM in another time zone and through a clock change.
///
/// A day without a time of its own takes the usual one, so a training day just turned on needs no
/// rule. The choice is stored as made, not read from the times: they are all kept whichever is
/// chosen, and while a day is off, for when they come back.
public struct WorkoutTimes: Equatable, Sendable {
    public enum Choice: String, Sendable {
        case none
        /// One time for every training day.
        case constant
        /// A time for each.
        case variable
    }

    public private(set) var choice: Choice
    /// The time for every training day while Constant, and for each without its own while
    /// Variable.
    public private(set) var usual: Int?
    /// Each day's own time, by calendar weekday number, 1 (Sunday) to 7; read only while Variable.
    public private(set) var byDay: [Int: Int]

    /// A time outside the day, or for no weekday, is none.
    public init(_ choice: Choice = .none, usual: Int? = nil, byDay: [Int: Int] = [:]) {
        self.choice = choice
        self.usual = usual.flatMap(Self.valid)
        self.byDay = byDay.filter { Self.weekdays.contains($0.key) && Self.valid($0.value) != nil }
    }

    /// The time on the weekday `day`, training day or not; nil for none.
    public func time(on day: Int) -> Int? {
        switch choice {
        case .none: nil
        case .constant: usual
        case .variable: byDay[day] ?? usual
        }
    }

    /// Makes the choice, at the times last set, the usual one `start` where none ever was.
    public mutating func choose(_ choice: Choice) {
        self.choice = choice
        if choice != .none, usual == nil {
            usual = Self.start
        }
    }

    /// Sets the usual time, or none.
    public mutating func setUsual(_ time: Int?) {
        usual = time.flatMap(Self.valid)
    }

    /// Gives the weekday `day` its own time, or, with nil, the usual one again.
    public mutating func set(_ time: Int?, on day: Int) {
        guard Self.weekdays.contains(day) else { return }
        byDay[day] = time.flatMap(Self.valid)
    }

    private static let weekdays = 1 ... 7

    private static func valid(_ time: Int) -> Int? {
        (0 ..< 24 * 60).contains(time) ? time : nil
    }
}
