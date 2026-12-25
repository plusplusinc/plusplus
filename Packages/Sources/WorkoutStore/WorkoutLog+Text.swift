import Foundation

// How Log reads: its figures, changes, and lines, and the sentences VoiceOver reads for them. A
// time is a clock, "0:45", and a change in it, "15s". Every number keeps its unit beside it with a
// no-break space, so a line never breaks between them.

extension TopSet {
    /// "10 × 50 lb", "10 × 25 lb/side" on a pair, "10" with no weight, "0:45", "0:45 × 20 lb".
    public func figure(load: Load?, locale: Locale = .current) -> String {
        Self.figure(
            amount: numbers.target.figureText(locale: locale),
            weight: numbers.weight?.text(locale: locale),
            load: load,
        )
    }

    /// "10 reps at 50 pounds", "10 reps at 25 pounds per side", "45 seconds".
    public func spokenFigure(load: Load?, locale: Locale = .current) -> String {
        let amount = numbers.target.spokenText(locale: locale)
        guard let weight = numbers.weight else { return amount }
        let perSide = load == .pair ? " per side" : ""
        return "\(amount) at \(weight.spokenText(locale: locale))\(perSide)"
    }

    static func figure(amount: String, weight: String?, load: Load?) -> String {
        guard let weight else { return amount }
        let side = load == .pair ? wholeSide : ""
        return "\(amount)\(noBreakSpace)×\(noBreakSpace)\(weight)\(side)"
    }
}

extension LoggedRound {
    /// As its top set reads, but with sides that differ, both, left then right: "0:48/1:00",
    /// "10/8 × 30 lb", "10/8 × 30/25 lb".
    public func figure(load: Load?, locale: Locale = .current) -> String {
        let numbers = ordered.map(\.numbers)
        let weights = numbers.compactMap(\.weight)
        // The unit once, after the last.
        let texts = weights.dropLast().map { $0.number(locale: locale) }
            + weights.suffix(1).map { $0.text(locale: locale) }
        let isOneWeight = Set(weights.map { $0.number(locale: locale) }).count < 2
        return TopSet.figure(
            amount: bothSides(numbers.map { $0.target.figureText(locale: locale) }),
            weight: isOneWeight ? texts.last : texts.joined(separator: "/"),
            load: load,
        )
    }

    /// "left 10 reps at 30 pounds, right 8 reps at 30 pounds" where the sides differ, else as its
    /// top set reads.
    public func spokenFigure(load: Load?, locale: Locale = .current) -> String {
        spokenSides(ordered.map { set in
            (set.side, TopSet(set.numbers).spokenFigure(load: load, locale: locale))
        })
    }
}

/// What a set's sides each read, left then right, as one: "10/8", or "10" where they read alike.
func bothSides(_ texts: [String]) -> String {
    Set(texts).count > 1 ? texts.joined(separator: "/") : texts.first ?? ""
}

/// The same in words, each side named where they differ: "left 10 reps, right 8 reps".
func spokenSides(_ sides: [(side: Side?, words: String)]) -> String {
    guard Set(sides.map(\.words)).count > 1 else { return sides.first?.words ?? "" }
    return sides.map { "\($0.side?.rawValue ?? "") \($0.words)" }.joined(separator: ", ")
}

extension SetTarget {
    /// "10" for reps, "0:45" for a time, "1.5 mi" for a distance.
    func figureText(locale: Locale) -> String {
        switch self {
        case let .reps(reps): reps.localized(locale)
        case let .time(seconds): Self.clock(seconds, locale: locale)
        case let .distance(distance): distance.text(locale: locale)
        }
    }

    /// "0:45", "1:00", "12:30".
    static func clock(_ seconds: Int, locale: Locale) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond).locale(locale))
    }
}

extension Change {
    /// "up 15 lb", "down 2 reps"; nil with neither.
    public func note(locale: Locale = .current) -> StandingNote? {
        switch self {
        case let .up(gain): .init(text: "up " + gain.text(locale: locale), against: .more)
        case let .down(gain): .init(text: "down " + gain.text(locale: locale), against: .less)
        case .first, .same, .changed: nil
        }
    }

    /// "15 lb more than last time", "2 reps fewer than last time", "Same as last time", "First
    /// time"; nil for `.changed`.
    func sentence(locale: Locale) -> String? {
        switch self {
        case .first: "First time"
        case .same: "Same as last time"
        case let .up(gain): gain.text(locale: locale) + " more than last time"
        case let .down(gain):
            gain.text(locale: locale) + (gain.isCounted ? " fewer" : " less") + " than last time"
        case .changed: nil
        }
    }

    /// "Up 15 pounds", "Same as last time", "First time", "Down 10 pounds"; nil for `.changed`.
    public func spokenText(locale: Locale = .current) -> String? {
        switch self {
        case .first: "First time"
        case .same: "Same as last time"
        case let .up(gain): "Up " + gain.spokenText(locale: locale)
        case let .down(gain): "Down " + gain.spokenText(locale: locale)
        case .changed: nil
        }
    }
}

extension Gain {
    func text(locale: Locale) -> String {
        switch self {
        case let .weight(weight): weight.text(locale: locale)
        case let .reps(reps):
            counted(reps, "rep", "reps", locale: locale).replacing(" ", with: noBreakSpace)
        case let .seconds(seconds): TimeText.text(seconds: seconds, locale: locale)
        case let .distance(distance): distance.text(locale: locale)
        }
    }

    fileprivate var isCounted: Bool {
        if case .reps = self { true } else { false }
    }

    func spokenText(locale: Locale) -> String {
        switch self {
        case let .weight(weight): weight.spokenText(locale: locale)
        case let .reps(reps): counted(reps, "rep", "reps", locale: locale)
        case let .seconds(seconds): TimeText.spoken(seconds: seconds, locale: locale)
        case let .distance(distance): distance.spokenText(locale: locale)
        }
    }
}

extension WorkoutSession {
    /// "Thu, Nov 19 · 51 min".
    public func logLine(
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        "\(dayText(locale: locale, calendar: calendar)) · \(lengthText(locale: locale))"
    }

    /// "Thursday, November 19, 51 minutes", for VoiceOver.
    public func spokenLogLine(
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        let length = elapsed(at: endedAt ?? startedAt)
            .formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(locale))
        return "\(spokenDay(locale: locale, calendar: calendar)), \(length)"
    }

    private func spokenDay(locale: Locale, calendar: Calendar) -> String {
        startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day(),
        )
    }

    /// "Thu, Dec 24 · 8:34 to 9:16 AM", when it was, from start to finish; with `isSpoken`,
    /// "Thursday, December 24, 8:34 to 9:16 AM".
    public func whenText(
        isSpoken: Bool = false,
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        let end = endedAt ?? startedAt
        let time = dateStyle(locale: locale, calendar: calendar).hour().minute()
        // The system writes the interval in the locale's own way, "8:34 – 9:16 AM", but adds the
        // days to one past midnight, which the day before it makes plain enough.
        let times = calendar.isDate(startedAt, inSameDayAs: end)
            ? (startedAt ..< end).formatted(
                Date.IntervalFormatStyle(
                    locale: locale,
                    calendar: calendar,
                    timeZone: calendar.timeZone,
                )
                .hour().minute(),
            )
            .replacing(/\s*–\s*/, with: " to ")
            : "\(startedAt.formatted(time)) to \(end.formatted(time))"
        return isSpoken ? "\(spokenDay(locale: locale, calendar: calendar)), \(times)"
            : "\(dayText(locale: locale, calendar: calendar)) · \(times)"
    }

    /// "Sun, Nov 22", the day it was started: what tells one time through a workout from another.
    public func dayText(locale: Locale, calendar: Calendar) -> String {
        startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar)
                .weekday(.abbreviated).month(.abbreviated).day(),
        )
    }

    /// "51 min", "1 hr 5 min".
    private func lengthText(locale: Locale) -> String {
        elapsed(at: endedAt ?? startedAt)
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
            .replacing(",", with: "")
    }
}

extension WorkoutLog {
    /// "9 workouts", "1 workout": all there are.
    public func countText(locale: Locale = .current) -> String {
        counted(workoutSessions.count, "workout", "workouts", locale: locale)
    }
}

extension LogWeeks {
    /// The days `count` weeks from `start` cover, as the system writes a range: "Oct 25 –
    /// Nov 21", "Nov 1 – 21" within one month. Only days that end in a year other than today's
    /// say it, once: across the last New Year, "Dec 6 – Jan 2" is short enough for the bar.
    public func rangeText(
        from start: Date?,
        count: Int,
        locale: Locale = .current,
    ) -> String {
        let (first, last) = days(from: start, count: count)
        let isThisYear = calendar.isDate(last, equalTo: today, toGranularity: .year)
        guard calendar.isDate(first, equalTo: last, toGranularity: .year) else {
            let style = dateStyle(locale: locale, calendar: calendar).month(.abbreviated).day()
            let end = last.formatted(isThisYear ? style : style.year())
            return "\(first.formatted(style))\u{2009}\u{2013}\u{2009}\(end)"
        }
        let style = Date.IntervalFormatStyle(
            locale: locale,
            calendar: calendar,
            timeZone: calendar.timeZone,
        )
        .month(.abbreviated).day()
        return (first ..< last).formatted(isThisYear ? style : style.year())
    }

    /// "October 25 to November 21", for VoiceOver: the range in words, not a dash.
    public func spokenRange(
        from start: Date?,
        count: Int,
        locale: Locale = .current,
    ) -> String {
        let (first, last) = days(from: start, count: count)
        let isThisYear = calendar.isDate(last, equalTo: today, toGranularity: .year)
        let style = dateStyle(locale: locale, calendar: calendar).month(.wide).day()
        let end = last.formatted(isThisYear ? style : style.year())
        return "\(first.formatted(style)) to \(end)"
    }

    /// The month `count` weeks from `start` are in, "December", or the two they cross, "November –
    /// December", with the year they end in where it isn't today's: "October 2025".
    public func monthText(
        from start: Date?,
        count: Int,
        locale: Locale = .current,
    ) -> String {
        let (first, last) = days(from: start, count: count)
        let style = dateStyle(locale: locale, calendar: calendar).month(.wide)
        let isThisYear = calendar.isDate(last, equalTo: today, toGranularity: .year)
        let end = last.formatted(isThisYear ? style : style.year())
        guard !calendar.isDate(first, equalTo: last, toGranularity: .month) else { return end }
        return "\(first.formatted(style))\u{2009}\u{2013}\u{2009}\(end)"
    }

    /// The day of the month, "25", as its calendar square shows it.
    public func dayNumber(_ day: Day, locale: Locale = .current) -> String {
        day.date.formatted(dateStyle(locale: locale, calendar: calendar).day())
    }

    /// "Saturday, November 21, workout", "Friday, November 20, no workout", for VoiceOver.
    public func spokenDay(_ day: Day, locale: Locale = .current) -> String {
        let date = day.date.formatted(
            dateStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day(),
        )
        let today = day.isToday ? "Today, " : ""
        return "\(today)\(date), \(day.hasWorkoutSession ? "workout" : "no workout")"
    }
}

/// Dates in `calendar`'s own time zone, so a day reads as the calendar marks it.
func dateStyle(locale: Locale, calendar: Calendar) -> Date.FormatStyle {
    Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
}
