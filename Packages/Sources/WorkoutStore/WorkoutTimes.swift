import Foundation

/// When in the day a week plan's workouts start: one time for every training day, or one for
/// each. Times are minutes after midnight on the clock wherever the person is, so 6:00 PM stays
/// 6:00 PM in another time zone and through a clock change.
///
/// A day without a time of its own takes the usual one, so a training day just turned on needs no
/// rule. Which way the times are set is a choice of its own, not read from whether they match, and
/// the days' own times are kept while one time serves every day, and while a day is off, for when
/// they come back.
public struct WorkoutTimes: Equatable, Sendable {
    /// The time for every training day, or, with `isByDay`, for each without its own; nil for none.
    public private(set) var usual: Int?
    /// Each day's own time, by calendar weekday number, 1 (Sunday) to 7; read only with `isByDay`.
    public private(set) var byDay: [Int: Int]
    /// Whether each training day has its own time, or one serves them all.
    public var isByDay: Bool

    /// A time outside the day, or for no weekday, is none.
    public init(usual: Int? = nil, byDay: [Int: Int] = [:], isByDay: Bool = false) {
        self.usual = usual.flatMap(Self.valid)
        self.byDay = byDay.filter { Self.weekdays.contains($0.key) && Self.valid($0.value) != nil }
        self.isByDay = isByDay
    }

    /// The time on the weekday `day`, training day or not; nil for none.
    public func time(on day: Int) -> Int? {
        isByDay ? byDay[day] ?? usual : usual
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
