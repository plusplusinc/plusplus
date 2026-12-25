import Foundation

/// The times as the Time sheet sets them.
extension WorkoutTimes {
    public enum Choice: Sendable {
        case none
        /// One time for every training day.
        case constant
        /// A time for each.
        case variable
    }

    public var choice: Choice {
        if isByDay, usual != nil || !byDay.isEmpty {
            return .variable
        }
        return usual == nil ? .none : .constant
    }

    /// Makes the choice. Going from none, the usual time is `start`; the days' own come back as
    /// they were.
    public mutating func choose(_ choice: Choice, startingAt start: Int = Self.start) {
        setUsual(choice == .none ? nil : usual ?? start)
        isByDay = choice == .variable
    }

    /// 6:00 PM, where a time begins when none was set.
    public static let start = 18 * 60

    /// The minutes a − or + steps by, and the ruler's ticks.
    public static let step = 5
    /// The first time in the day and the last, on the steps.
    public static let range = 0 ... 24 * 60 - step

    /// The next time a step on, or back, from `time`; nil past the day's end.
    public static func stepped(_ time: Int, by direction: StepDirection) -> Int? {
        let next = switch direction {
        case .up: (time / step + 1) * step
        case .down: ((time + step - 1) / step - 1) * step
        }
        return range.contains(next) ? next : nil
    }

    /// The time to show for the training `days` as one: the usual, or, where every one of them has
    /// another, the one most have, the earliest where as many have two.
    public func usual(among days: Set<Int>) -> Int? {
        let times = days.compactMap(time(on:))
        guard isByDay, !times.isEmpty, !times.contains(where: { $0 == usual }) else { return usual }
        return Dictionary(grouping: times, by: \.self)
            .max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }?.key
    }

    /// A time as the person's clock reads it: "6:00 PM", or "18:00". Its space is a whole one, not
    /// the system's narrow one, which all but closes beside SF Mono's digits.
    public static func text(of time: Int, locale: Locale) -> String {
        date(at: time).formatted(style(locale).hour().minute())
            .replacing("\u{202F}", with: "\u{A0}")
    }

    /// An hour as the ruler's narrow labels have it: "6PM", or "18:00".
    public static func rulerText(of hour: Int, locale: Locale) -> String {
        switch locale.hourCycle {
        case .zeroToTwentyThree, .oneToTwentyFour:
            text(of: hour, locale: locale)
        default:
            date(at: hour).formatted(style(locale).hour()).filter { !$0.isWhitespace }
        }
    }

    /// `time` on a day in GMT, which no clock change shortens.
    private static func date(at time: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: Double(time * 60))
    }

    private static func style(_ locale: Locale) -> Date.FormatStyle {
        Date.FormatStyle(locale: locale, timeZone: .gmt)
    }
}
