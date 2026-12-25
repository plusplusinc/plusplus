import Foundation

/// When in the day a week plan's workouts start: one time for every training day, or one for each
/// (`Choice`), 6:00 AM until set. Times are minutes after midnight on the clock wherever the
/// person is, so 6:00 PM stays 6:00 PM in another time zone and through a clock change.
///
/// A day without a time of its own takes the usual one, so a training day just turned on needs no
/// rule. The choice is stored as made, not read from the times: they are all kept whichever is
/// chosen, and while a day is off, for when they come back.
public struct WorkoutTimes: Equatable, Sendable {
    public enum Choice: String, Sendable {
        /// One time for every training day.
        case constant
        /// A time for each.
        case variable
    }

    /// The usual time until one is set, 6:00 AM.
    public static let start = 6 * 60
    /// The minutes between the times to choose from.
    public static let step = 5

    public var choice: Choice
    /// The time for every training day while Constant, and for each without its own while
    /// Variable.
    public private(set) var usual: Int
    /// Each day's own time, by calendar weekday number, 1 (Sunday) to 7; read only while Variable.
    public private(set) var byDay: [Int: Int]

    /// A usual time outside the day is `start`, and a day's own, or one for no weekday, is left
    /// out.
    public init(
        _ choice: Choice = .constant,
        usual: Int = Self.start,
        byDay: [Int: Int] = [:],
    ) {
        self.choice = choice
        self.usual = Self.isInDay(usual) ? usual : Self.start
        self.byDay = byDay.filter { Self.weekdays.contains($0.key) && Self.isInDay($0.value) }
    }

    /// The time on the weekday `day`, training day or not.
    public func time(on day: Int) -> Int {
        switch choice {
        case .constant: usual
        case .variable: byDay[day] ?? usual
        }
    }

    /// Sets the usual time; one outside the day changes nothing.
    public mutating func setUsual(_ time: Int) {
        guard Self.isInDay(time) else { return }
        usual = time
    }

    /// Gives the weekday `day` its own time; one outside the day, or for no weekday, changes
    /// nothing.
    public mutating func set(_ time: Int, on day: Int) {
        guard Self.weekdays.contains(day), Self.isInDay(time) else { return }
        byDay[day] = time
    }

    private static let weekdays = 1 ... 7

    private static func isInDay(_ time: Int) -> Bool {
        (0 ..< 24 * 60).contains(time)
    }
}
