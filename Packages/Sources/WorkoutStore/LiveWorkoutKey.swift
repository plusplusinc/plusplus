import Foundation

/// The workout screen's key at the bottom, from the workout, the phase, and where the current
/// exercise is: what it says (`role`) and what a tap on it does (`tap`), worked out in one place
/// so the two agree, except where they differ on purpose. A key that still says "Log set" while
/// the current exercise is scrolled away under a finger goes back to it, since the words change
/// only once the finger lifts; "Log last set" takes no tap while its row closes; and as a
/// workout ends, the key keeps its words while a tap is Start's, which does nothing until Start
/// is back. What a tap lands on (a sheet over the key, the key out in a swap) is the screen's.
/// During a rest the key is Skip rest and +15 s (`Role.rest`), whose taps are `skipRest`'s and
/// `extendRest(by:)`'s. While the workout is paused it is Continue, which resumes it, or after the
/// last set Finish workout, with End beside it (`Role.showsEnd`), whose tap is `end`'s, and no
/// other tap goes through (`continues`). Ended from there, it keeps its words and its End until it
/// is gone.
public struct LiveWorkoutKey: Sendable {
    /// The workout in progress as stored, every log in it: what a tap reads. Nil out of one, and
    /// from End's choice.
    public let stored: LiveWorkout?
    /// The workout as the screen draws it, less the sets logged and not yet shown: what the
    /// words read. Nil out of a workout.
    public let shown: LiveWorkout?
    public let phase: LiveWorkoutPhase
    /// Which way the key points back to the current exercise, as last settled: nil while it
    /// doesn't. Held while a finger is on the list.
    public let wayBack: WayBack?
    /// Whether the current exercise is scrolled away now, where a tap lands, settled or not.
    public let isScrolledAway: Bool

    public init(
        stored: LiveWorkout?,
        shown: LiveWorkout?,
        phase: LiveWorkoutPhase,
        wayBack: WayBack?,
        isScrolledAway: Bool,
    ) {
        self.stored = stored
        self.shown = shown
        self.phase = phase
        self.wayBack = wayBack
        self.isScrolledAway = isScrolledAway
        statusOfSet = phase.isOnWayIn
            ? nil : phase.statusOfSet(shown: shown, stored: stored, at: phase.drawnMoment)
    }

    /// The status of the set drawn as current (`LiveWorkoutPhase.statusOfSet(shown:stored:at:)`),
    /// at the moment the key is made, worked out once for its every reader. Nil through Start's
    /// beats, whose key is gone until the workout's comes up: read there, it sat waiting under
    /// Start's landing.
    public let statusOfSet: StatusOfSet?

    /// The timed set's count as the key draws it, from the set's status: a timed set just
    /// logged and still drawn, held full for its beat (held, as between a side plank's sides,
    /// moving on until the rows shift, or before its rest shows), as a count, so the key swaps
    /// once, from it to what follows; "Start in" while it runs or holds full, and the count once
    /// up. Ended mid-count, the count's keys stay as End found them until the workout goes:
    /// read from the stored workout alone, they turned to Log set under a finish's "++". Nil for
    /// a reps set, whose wait `waitsToStart` says.
    public var drawnCount: CountStage? {
        switch statusOfSet {
        case let .logged(count): count == nil ? nil : .counting
        case .comingUp, .countingIn: shown?.isOnTimedSet == true ? .startIn : nil
        case .doing: shown?.isOnTimedSet == true ? .counting : nil
        case nil: nil
        }
    }

    /// The workout, while it is paused: as stored, or ended while paused, as the ending took it,
    /// until the list leaves it. Read from the stored workout alone, Continue turned to "Log set"
    /// as the workout ended, under a finish's "++".
    private var paused: LiveWorkout? {
        let ended = shown.flatMap { shown in
            phase.drawnWorkoutSession
                .map { LiveWorkout(workout: shown.workout, workoutSession: $0) }
        }
        guard let live = stored ?? ended, live.workoutSession.isPaused else { return nil }
        return live
    }

    /// Whether the key is Continue: the workout paused with a set still to do, ahead of every
    /// role but Start and Finish workout, the current exercise scrolled away or not, in a rest,
    /// a count, or its "Start in" (decided 2026-11-24). Paused after the last set, the key stays
    /// Finish workout, with End beside it.
    private var continues: Bool {
        paused?.isDone == false
    }

    /// Whether a pause or a resume here brings the key in or takes it away, rather than changing
    /// its kind: where the key running would wait to start (`waitsToStart`), as through a set's
    /// "Start in", and Continue shows paused.
    public var pauseMovesKey: Bool {
        runningWaits
    }

    /// What the key is for, as the workout is drawn.
    public var role: Role {
        guard shown != nil, !phase.isStarting, paused != nil else { return runningRole }
        guard !continues else { return .continueWorkout }
        let running = runningRole
        return running == .finish ? .finishPaused : running
    }

    /// The key's role as if the workout ran, paused or not.
    private var runningRole: Role {
        guard let shown, !phase.isStarting else { return .start }
        // While the workout moves on from a set, the key is still that set's until the next row
        // shows its own, so it changes with the row: read from the workout, it said the next
        // exercise's set ("Log left") as the pulse set off. After the last set, through the close.
        // Its kind is that set's too, "Log early" for a timed one: read from the set drawn below
        // once the rows shift, a reps set's turned to a timed one's "Log early" before the roll.
        // No rest is drawn in these phases, so no rest's keys either.
        if let set = phase.keySet, let text = stored?.hiding([set]).logText {
            let isTimed = stored?.loggedCount(of: set) != nil
            return isTimed ? .logEarly : .log(text)
        }
        if shown.isDone {
            return .finish
        }
        if let wayBack, let current = shown.currentExercise {
            return .back(name: current.exercise.name, isAbove: wayBack == .up)
        }
        // As drawn, the held set until the line rolls on, so the key changes with the row, not
        // before it.
        return shown.logText.map(logRole) ?? .finish
    }

    /// The log key saying `text`, or during a rest Skip rest and +15 s in its place: from the log
    /// of a set with a rest after it until the rest ends or is skipped (`hasKeys(_:)`), and
    /// through End's leaving of a rest.
    private func logRole(_ text: String) -> Role {
        if let rest = phase.drawnRest, hasKeys(rest) {
            return .rest
        }
        return switch drawnCount {
        case .startIn, .counting: .logEarly
        case nil: .log(text)
        }
    }

    /// Whether the key is the next set's own, waiting on it: not shown, the + sitting low as with
    /// no key, and taking no tap (decided 2026-11-24). Through a set's "Start in" and its 0:00
    /// hold, in as the set is up, and ended there or on the way to it, until the workout goes, as
    /// under a finish's "++"; through a skipped
    /// rest's held time, and the move on from a
    /// rest to a set with a "Start in" due, until the screen comes to rest on it. A timed set's
    /// is "Log early" with +15 s; a reps set's, its log key. Only for the current set's key, not
    /// a set just logged still drawn, nor a rest's keys. Never while paused, whose Continue
    /// shows in its place.
    public var waitsToStart: Bool {
        !continues && runningWaits
    }

    /// Whether the key would wait to start if the workout ran, paused or not.
    private var runningWaits: Bool {
        guard shown?.currentSet != nil, phase.keySet == nil,
              phase.loggedAndDrawn == nil
        else { return false }
        switch runningRole {
        case .log, .count: break
        default: return false
        }
        if let rest = phase.drawnRest, rest.beat < .returning {
            return true
        }
        if case let .ending(ending) = phase, ending.isBetweenSets {
            return true
        }
        // In "Start in", running or held full, ended in one included: read from the stored
        // workout alone, a finish's "++" brought a reps set's log key in under it.
        switch statusOfSet {
        case .comingUp, .countingIn: return true
        default: return false
        }
    }

    /// Whether the set counts at rest: what +15 s, the count's end, and "Log early" act on.
    public var countsAtRest: Bool {
        guard phase.isAtRest, case .doing(.some) = statusOfSet else { return false }
        return true
    }

    /// What a tap on +15 s does: adds to the set counting, once it counts.
    public func countTap(by seconds: Int) -> Tap {
        countsAtRest && !continues ? .extendCount(by: seconds) : .nothing
    }

    /// What the count reaching zero does: logs the set, with the heavy tap, as a tap on the key
    /// would, whether or not the exercise is scrolled away or a sheet covers the key. Nothing
    /// unless the set counts at rest.
    public var runOut: Tap {
        guard countsAtRest, !continues, let stored,
              let current = stored.currentExercise,
              let set = stored.currentSet
        else { return .nothing }
        return .log(set, of: current, impact: .runOut, leadingTo: stored.step(logging: set))
    }

    /// What a tap on Skip rest does: ends the rest running, once it has come in (between
    /// exercises, once the pulse has landed at it; between sets, once the swap is over), so a
    /// double tap's second on Log set, landing on Skip rest as it swaps in, skips nothing;
    /// nothing once the rest is over.
    public var skipRest: Tap {
        isRestIn ? .skipRest : .nothing
    }

    /// What a tap on +15 s during a rest does: makes the rest running `seconds` longer, on
    /// `skipRest`'s terms.
    public func extendRest(by seconds: Int) -> Tap {
        isRestIn ? .extendRest(by: seconds) : .nothing
    }

    /// Not while paused, whose key is Continue in the rest's keys' place.
    private var isRestIn: Bool {
        guard !continues, let rest = phase.resting else { return false }
        return hasKeys(rest) && rest.beat >= (rest.isWithinExercise ? .settled : .landed)
    }

    /// Whether Skip rest and +15 s are `rest`'s keys: until it ends, or is skipped, where they
    /// go at the tap, for the moment its count holds.
    private func hasKeys(_ rest: LiveWorkoutPhase.Resting) -> Bool {
        rest.beat < .returning && !isSkipped(rest)
    }

    private func isSkipped(_ rest: LiveWorkoutPhase.Resting) -> Bool {
        phase.isSkipped(rest, stored: stored)
    }

    /// What a tap on End does: asks how to end the workout. Only while it is paused, where End
    /// shows, and nothing once it has ended.
    public var end: Tap {
        role.showsEnd && stored != nil ? .end : .nothing
    }

    /// What a tap on the key does, as the workout is stored. Out of a workout, Start. After the
    /// last set, Finish workout. Paused, Continue, which resumes it, nothing logged. Otherwise,
    /// where the current exercise is scrolled away when the tap lands, back to it, nothing
    /// logged. Nothing while the workout moves on, and nothing while a set just logged is held,
    /// or while "Log early" fills its key, paused or scrolled away then or not, as a double tap's
    /// second tap would land.
    public var tap: Tap {
        guard let stored, !phase.isStarting else { return .start }
        guard phase.loggedEarly == nil else { return .nothing }
        if continues {
            return .continueWorkout
        }
        guard !phase.isMovingOn else { return .nothing }
        if stored.isDone {
            return .finish
        }
        guard let current = stored.currentExercise, let set = stored.currentSet else {
            return .nothing
        }
        if wayBack != nil || isScrolledAway {
            return .back
        }
        // Nothing through "Start in", on a reps set or a timed one.
        guard phase.takesLog else { return .nothing }
        return .log(
            set,
            of: current,
            impact: set.side == nil ? .set : .side,
            leadingTo: stored.step(logging: set),
        )
    }
}

extension LiveWorkoutKey {
    /// Which way the current exercise is, scrolled away: above the part of the list showing, or
    /// below it.
    public enum WayBack: Equatable, Sendable {
        case up
        case down
    }

    /// What the key is for now.
    public enum Role: Equatable, Identifiable, Sendable {
        case start
        /// Logs the current set, saying which ("Log set", "Log left", "Log last set"). After the
        /// last set, as its row closes, it still says "Log last set", and takes no tap.
        case log(String)
        /// The current exercise is scrolled away, above it or not: the key goes back to it.
        case back(name: String, isAbove: Bool)
        case finish
        /// Finish workout with the workout paused: another key than `finish`, with End beside it,
        /// so a workout with every set logged can still be discarded.
        case finishPaused
        /// The workout finished: Finish workout's own key, its words changed, which goes on to Log.
        case done
        /// During a rest, Skip rest and +15 s in the log key's place: another key, so they swap
        /// with it as any two keys do, never crossfading through it in its place.
        case rest
        /// A timed set counting, or waiting through its "Start in" (`waitsToStart`): its log
        /// key, saying which as `log` does, filling as it counts, with +15 s beside it. Another
        /// key than `log`, which the bar swaps in.
        case count(String)
        /// The workout paused: "Continue", which resumes it, with End beside it, in every other
        /// key's place but Start's and Finish workout's (`continues`).
        case continueWorkout

        /// Whether End shows, on the key's left: only while the workout is paused, so no stray
        /// tap ends one that runs (decided 2026-12-24).
        public var showsEnd: Bool {
            self == .continueWorkout || self == .finishPaused
        }

        /// A timed set's log key, its words while it counts or waits on its "Start in".
        static var logEarly: Self {
            .count(String(localized: "Log early"))
        }

        /// Which key this is: a change of kind swaps the key for another, a change within one,
        /// as "Log left" to "Log right", changes its words.
        public enum Kind: Hashable, Sendable {
            case start
            case log
            case back
            case finish
            case finishPaused
            case rest
            case count
            case continueWorkout
        }

        public var kind: Kind {
            switch self {
            case .start: .start
            case .log: .log
            case .back: .back
            case .finish, .done: .finish
            case .finishPaused: .finishPaused
            case .rest: .rest
            case .count: .count
            case .continueWorkout: .continueWorkout
            }
        }

        /// The key's identity in its bar, which swaps it for another as it changes.
        public var id: Kind {
            kind
        }
    }

    /// What a tap on the key does.
    public enum Tap: Equatable, Sendable {
        case start
        /// Logs `set` of its exercise, with the haptic `impact`, leading to the step shown next,
        /// from the workout before it.
        case log(PlannedSet, of: WorkoutExercise, impact: Impact, leadingTo: LiveWorkout.Step)
        /// Goes back to the current exercise, logging nothing.
        case back
        case finish
        /// End: asks how to end the paused workout, nothing ended yet.
        case end
        /// Skip rest: the rest running ends now.
        case skipRest
        /// +15 s: the rest running gets `by` seconds more.
        case extendRest(by: Int)
        /// +15 s: the timed set counting gets `by` seconds more.
        case extendCount(by: Int)
        /// Continue: the paused workout resumes, nothing logged.
        case continueWorkout
        case nothing
    }

    /// The haptic a log plays: a set's is heavier than one side's, and a timed set's own end
    /// heaviest, so it is felt with the phone set down.
    public enum Impact: Equatable, Sendable {
        case set
        case side
        case runOut
    }
}
