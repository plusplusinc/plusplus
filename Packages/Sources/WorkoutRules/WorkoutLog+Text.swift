import Foundation

// How Log reads: its figures and lines, and the sentences VoiceOver reads for them. Every
// number keeps its unit beside it with a no-break space, so a line never breaks between them.

extension SetNumbers {
    /// "10 reps at 50 pounds", "10 reps at 25 pounds per side", "45 seconds".
    public func spokenFigure(load: Load?, locale: Locale = .current) -> String {
        let amount = target.spokenText(locale: locale)
        guard let weight else { return amount }
        let perSide = load == .pair ? " per side" : ""
        return "\(amount) at \(weight.spokenText(locale: locale))\(perSide)"
    }
}

extension LoggedRound {
    /// "10 × 50 lb", "10 × 25 lb/side" on a pair, "10 reps" with no weight, "45s", "45s × 20 lb";
    /// with sides that differ, both, left then right: "48s/1m", "10/8 reps", "10/8 × 30/25 lb".
    public func figure(load: Load?, locale: Locale = .current) -> String {
        let numbers = ordered.map(\.numbers)
        let weights = numbers.compactMap(\.weight)
        // The unit once, after the last.
        let texts = weights.dropLast().map { $0.number(locale: locale) }
            + weights.suffix(1).map { $0.text(locale: locale) }
        guard let last = texts.last else {
            let targets = numbers.map(\.target)
            let whole = targets.map { $0.text(locale: locale) }
            // The unit once here too, "10/8 reps".
            return Set(whole).count == 1 ? bothSides(whole)
                : (targets.dropLast().map { $0.recordText(locale: locale) } + whole.suffix(1))
                .joined(separator: "/")
        }
        let isOneWeight = Set(weights.map { $0.number(locale: locale) }).count < 2
        return bothSides(numbers.map { $0.target.recordText(locale: locale) })
            + "\(noBreakSpace)×\(noBreakSpace)" +
            (isOneWeight ? last : texts.joined(separator: "/"))
            + (load == .pair ? wholeSide : "")
    }

    /// "left 10 reps at 30 pounds, right 8 reps at 30 pounds" where the sides differ, else as one
    /// set reads.
    public func spokenFigure(load: Load?, locale: Locale = .current) -> String {
        spokenSides(ordered.map { set in
            (set.side, set.numbers.spokenFigure(load: load, locale: locale))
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

    /// "10" for reps, "45s" for a time, "1.5 mi" for a distance.
    fileprivate func recordText(locale: Locale) -> String {
        if case let .reps(reps) = self { reps.localized(locale) } else { text(locale: locale) }
    }

    /// "0:45", "1:00", "12:30".
    static func clock(_ seconds: Int, locale: Locale) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond).locale(locale))
    }
}

extension WorkoutSession {
    /// Whether it was started on `now`'s day.
    public func isToday(_ now: Date, calendar: Calendar = .current) -> Bool {
        calendar.isDate(startedAt, inSameDayAs: now)
    }

    /// Its row's line in Log, in parts: "Thu, Nov 19", "51 min"; the day it was done, "Today",
    /// "51 min".
    public func logParts(
        now: Date,
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> [String] {
        let day = isToday(now, calendar: calendar)
            ? "Today" : dayText(locale: locale, calendar: calendar)
        return [day, lengthText(locale: locale)]
    }

    /// "Thursday, November 19, 51 minutes", for VoiceOver; the day it was done, "Today, 51
    /// minutes".
    public func spokenLogLine(
        now: Date,
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        let day = isToday(now, calendar: calendar)
            ? "Today" : spokenDay(locale: locale, calendar: calendar)
        return "\(day), \(length.spokenLength(locale: locale))"
    }

    /// "Thursday, November 19", for VoiceOver.
    public func spokenDay(
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar).weekday(.wide).month(.wide).day(),
        )
    }

    /// "Sun, Nov 22", the day it was started: what tells one time through a workout from another.
    public func dayText(
        locale: Locale = .current,
        calendar: Calendar = .current,
    ) -> String {
        startedAt.formatted(
            dateStyle(locale: locale, calendar: calendar)
                .weekday(.abbreviated).month(.abbreviated).day(),
        )
    }

    /// How long it took.
    public var length: Duration {
        elapsed(at: endedAt ?? startedAt)
    }

    /// "65 min": how long it took, as a workout's estimate reads.
    public func minutesText(locale: Locale = .current) -> String {
        length
            .formatted(.units(allowed: [.minutes], width: .abbreviated).locale(locale))
    }

    /// "51 min", "1 hr 5 min": how long it took.
    public func lengthText(locale: Locale = .current) -> String {
        length
            .formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
            .replacing(",", with: "")
    }
}

extension Duration {
    /// "40m", "1h", "1h 5m": a workout's length where room is short.
    public func shortLength(locale: Locale = .current) -> String {
        formatted(.units(allowed: [.hours, .minutes], width: .narrow).locale(locale))
            .replacing(",", with: "")
    }

    /// "1 hour, 5 minutes", for VoiceOver.
    public func spokenLength(locale: Locale = .current) -> String {
        formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(locale))
    }
}

extension WorkoutLog {
    /// "9 workouts", "1 workout": all there are.
    public func countText(locale: Locale = .current) -> String {
        counted(workoutSessions.count, "workout", "workouts", locale: locale)
    }
}

extension LogWeeks {
    /// The days `count` weeks from `start` cover, in words for VoiceOver: "October 25 to
    /// November 21". Only days that end in a year other than today's say it, once.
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
