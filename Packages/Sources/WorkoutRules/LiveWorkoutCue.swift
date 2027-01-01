import Foundation

/// What VoiceOver is told in a workout as something becomes yours to do: one short line, and
/// nothing for what you just did yourself (decided 2026-12-23). Worked out from the workout as
/// stored just after the moment (`LiveWorkout.cue(for:at:)`), never stored.
public enum LiveWorkoutCue: Equatable, Sendable {
    /// The set up, as its row's own label reads it: "Dumbbell row, Set 2 of 3, Left, 10 reps,
    /// 25 pounds".
    case set(PlannedSet)
    /// "Go": a set's "Start in" has run out and the set is up.
    case go
    /// "Rest, 1 minute": a rest of `seconds` running, or, back from time away, with `seconds`
    /// left.
    case rest(seconds: Int)
    /// "Finish workout": every set is logged.
    case finish
    /// "Logged", then what follows it: a timed set's count ran out and logged it.
    indirect case logged(then: Self?)

    /// The line VoiceOver speaks. `label`, a set's row label.
    public func text(label: (PlannedSet) -> String, locale: Locale) -> String {
        switch self {
        case let .set(set): label(set)
        case .go: String(localized: "Go")
        case let .rest(seconds):
            String(localized: "Rest, \(TimeText.spoken(seconds: seconds, locale: locale))")
        case .finish: String(localized: "Finish workout")
        case let .logged(then):
            [String(localized: "Logged"), then?.text(label: label, locale: locale)]
                .compactMap(\.self).joined(separator: ". ")
        }
    }
}

/// A moment in a workout that may give VoiceOver a line (`LiveWorkoutCue`).
public enum LiveWorkoutMoment: Equatable, Sendable {
    /// Start has landed on the first set.
    case startLanded
    /// `set` logged: by the key, or, `byTime`, by its count running out.
    case logged(PlannedSet, byTime: Bool)
    /// A rest ran out, or a Skip rest's hold did, and the screen moved on.
    case restEnded
    /// A set's "Start in" ran out.
    case countBegan
}

extension LiveWorkout {
    /// The line for `moment`, the workout as stored just after it, at `now`:
    ///
    /// - Start landing, or a rest ending: the set up.
    /// - "Start in" running out: "Go".
    /// - A log by the key: the rest it begins, "Finish workout" after the last set, or the set
    ///   up where it is another exercise's or has a count due before it, as a set's other side,
    ///   a superset's next member, or a timed set does; nothing for the same exercise's next set
    ///   up at once, which the key still logs.
    /// - A count running out: "Logged", then what a log by the key would say, or the set up
    ///   where that is nothing, since its count began by itself.
    public func cue(for moment: LiveWorkoutMoment, at now: Date) -> LiveWorkoutCue? {
        switch moment {
        case .startLanded, .restEnded:
            return currentSet.map(LiveWorkoutCue.set)
        case .countBegan:
            return .go
        case let .logged(set, byTime):
            let follows: LiveWorkoutCue? = switch situation(at: now) {
            case let .resting(rest): .rest(seconds: rest.length)
            case .allLogged: .finish
            // A count due before it, "Start in" as a side or another exercise comes up, or a
            // timed set's: the key goes until it is up.
            case let .comingUp(next): .set(next)
            case let .countingIn(count): .set(count.set)
            case let .doing(next, _): byTime || next.row != set.row ? .set(next) : nil
            case .notStarted, .nothingToDo: nil
            }
            return byTime ? .logged(then: follows) : follows
        }
    }

    /// What is up at `now`, as a screen catching up after time away finds it
    /// (`catchingUp(at:)`): the set up, the rest running with its time left, or "Finish workout".
    public func upNow(at now: Date) -> LiveWorkoutCue? {
        // Caught up on the workout's own sets, then shown again.
        let own = origin?.live ?? self
        let caughtUp = own.catchingUp(at: now).map { origin == nil ? $0 : $0.parts.shown } ?? self
        switch caughtUp.situation(at: now) {
        case let .comingUp(set), let .doing(set, _): return .set(set)
        case let .countingIn(count): return .set(count.set)
        case let .resting(rest):
            let left = rest.shownLeft(atClock: caughtUp.workoutSession.clock(at: now))
            return .rest(seconds: Int(left.rounded(.up)))
        case .allLogged: return .finish
        case .notStarted, .nothingToDo: return nil
        }
    }

    /// Whether a moment due at `due` on the workout's clock, noticed at `now`, came after time
    /// away: later than a screen noticing it a moment late (`missedBy`).
    public func isLate(due: Double, at now: Date) -> Bool {
        workoutSession.clock(at: now) - due > Self.missedBy
    }
}

/// Which lines reach VoiceOver, given where the app is. Away from the front (locked, in the
/// background, under Notification Center), nothing is said, and back at the front only what is
/// up now, once (`comesBack(upNow:)`). A moment noticed late, as a sleep waking on the return
/// does, says what is up now in its place, and nothing where that was just said: several
/// moments passed while away give one line.
public struct CueGate: Sendable {
    /// Whether a moment passed while the app was away from the front.
    private var missed = false
    /// What is up now, as last said for time away, until a moment on time is said.
    private var lastCaughtUp: LiveWorkoutCue?

    public init() { }

    /// The line to say for `cue`, a moment's, if any. `isActive`, the app at the front;
    /// `isLate`, the moment noticed after time away (`LiveWorkout.isLate(due:at:)`); `upNow`,
    /// what is up now.
    public mutating func pass(
        _ cue: LiveWorkoutCue?,
        isActive: Bool,
        isLate: Bool,
        upNow: () -> LiveWorkoutCue?,
    ) -> LiveWorkoutCue? {
        guard isActive else {
            // Away again: what is up now is owed anew, even if it was said on the last return.
            missed = true
            lastCaughtUp = nil
            return nil
        }
        guard isLate else {
            lastCaughtUp = nil
            return cue
        }
        return caughtUp(upNow())
    }

    /// The line to say as the app comes back to the front: what is up now, where a moment
    /// passed while it was away; else nothing.
    public mutating func comesBack(upNow: () -> LiveWorkoutCue?) -> LiveWorkoutCue? {
        guard missed else { return nil }
        missed = false
        return caughtUp(upNow())
    }

    private mutating func caughtUp(_ now: LiveWorkoutCue?) -> LiveWorkoutCue? {
        guard let now, now != lastCaughtUp else { return nil }
        lastCaughtUp = now
        return now
    }
}
