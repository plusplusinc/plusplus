import Foundation
import Testing
@testable import WorkoutStore

/// Every situation a workout reaches, against every event at a range of moments, through
/// `LiveWorkout.handling(_:at:)`: each result is one the transition table allows, a tap is the
/// rule the Watch replays, a screen opening takes the phase the situation gives, and the
/// invariants hold. States are reached from Start, never built, so each is one the app can be
/// in.
@Suite("Situation walk")
struct SituationWalkTests {
    static let start = Date(timeIntervalSinceReferenceDate: 1000)

    /// Seconds since the last event: past `skipHold`, past `missedBy`, and past any rest or
    /// count here, two hops at most. 0.1, 0.9, and 6.5 were cut to keep the walk near a second.
    static let offsets = [0, 0.3, 1.5, 40]

    @Test("""
    Every situation against every event: a valid next state, one rule for a tap, a screen \
    opening agrees, and the invariants hold
    """)
    func walk() throws {
        var reached = Set<Kind>()
        var states = 0
        var transitions = 0
        var failures: [String] = []
        for (name, workout) in try Self.fixtures() {
            var walk = Walk(name: name)
            walk.run(from: workout)
            reached.formUnion(walk.reached)
            states += walk.states
            transitions += walk.transitions
            failures += walk.failures
        }
        for failure in failures.prefix(10) {
            Issue.record(Comment(rawValue: failure))
        }
        let failed = failures.count
        #expect(failed == 0, "Transitions that broke a rule; the first ten are recorded above")
        #expect(states > 0 && transitions > 0)
        let inProgress: Set<Kind> = [
            .comingUp, .countingIn, .doing, .resting, .allLogged, .nothingToDo,
        ]
        #expect(
            inProgress.isSubset(of: reached),
            "Never reached: \(inProgress.subtracting(reached))",
        )
    }

    /// A: one reps exercise, 2 sets resting 20 s. B: reps then timed, 2 sets each, resting 20 s
    /// after every set. C: one timed exercise done per side. D: a superset of two, 2 rounds.
    /// E: two reps exercises, every rest 0. F: one exercise, one set.
    static func fixtures() throws -> [(String, Workout)] {
        var push = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        push.setRest(20)
        var plank = try WorkoutExercise.builtIn("Plank") { $0.sets = 2 }
        plank.plan.target = .time(seconds: 20)
        plank.setRest(20)
        var side = try WorkoutExercise.builtIn("Side plank") { $0.sets = 2 }
        side.plan.target = .time(seconds: 15)
        side.setRest(20)
        var superset = try Workout(exercises: [
            WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 2 },
            WorkoutExercise.builtIn("Barbell row") { $0.sets = 2 },
        ])
        superset.join(superset.exercises[0].id, .below)
        var still = try WorkoutExercise.builtIn("Push-up") { $0.sets = 2 }
        still.setRest(0)
        var bench = try WorkoutExercise.builtIn("Dumbbell bench press") { $0.sets = 2 }
        bench.setRest(0)
        let one = try WorkoutExercise.builtIn("Push-up") { $0.sets = 1 }
        return [
            ("A", Workout(exercises: [push])),
            ("B", Workout(exercises: [push, plank])),
            ("C", Workout(exercises: [side])),
            ("D", superset),
            ("E", Workout(exercises: [still, bench])),
            ("F", Workout(exercises: [one])),
        ]
    }
}

extension SituationWalkTests {
    /// A situation's case, without what it carries.
    enum Kind: Hashable {
        case notStarted
        case comingUp
        case countingIn
        case doing
        case resting
        case allLogged
        case nothingToDo

        init(_ situation: LiveWorkoutSituation) {
            self = switch situation {
            case .notStarted: .notStarted
            case .comingUp: .comingUp
            case .countingIn: .countingIn
            case .doing: .doing
            case .resting: .resting
            case .allLogged: .allLogged
            case .nothingToDo: .nothingToDo
            }
        }
    }

    /// What a walk keeps apart: a state like one already expanded is not expanded again.
    struct Key: Hashable {
        let kind: Kind
        let logged: Int
        let isPaused: Bool
        let isSkipped: Bool
        let hasCount: Bool
        let isEdited: Bool
    }

    struct State {
        var live: LiveWorkout
        var now: Date
        var isEdited: Bool
        /// The extend applied last, which is not followed by itself again: it adds without end.
        var lastExtend: LiveWorkoutAction?
    }

    struct Walk {
        let name: String
        var reached = Set<Kind>()
        var states = 0
        var transitions = 0
        var failures: [String] = []

        mutating func run(from workout: Workout) {
            let session = WorkoutSession(
                workoutID: workout.id,
                workoutName: "Test",
                startedAt: start,
            )
            var queue = [State(
                live: LiveWorkout(workout: workout, workoutSession: session),
                now: start,
                isEdited: false,
            )]
            var visited = Set<Key>()
            var index = 0
            while index < queue.count {
                let state = queue[index]
                index += 1
                states += 1
                for offset in offsets {
                    let now = state.now.addingTimeInterval(offset)
                    let before = Kind(state.live.situation(at: now))
                    for (event, extend) in events(for: state, at: now) {
                        transitions += 1
                        // A refused event leads where Start does, which is followed once.
                        guard let (next, kind) = check(state, before, event, at: now),
                              next.workoutSession.isInProgress else { continue }
                        if extend != nil, extend == state.lastExtend {
                            continue
                        }
                        var edited = state.isEdited
                        if case .edited = event {
                            edited = true
                        }
                        let key = Self.key(of: next, kind, edited: edited)
                        reached.insert(key.kind)
                        guard visited.insert(key).inserted else { continue }
                        queue.append(State(
                            live: next,
                            now: now,
                            isEdited: edited,
                            lastExtend: extend,
                        ))
                    }
                }
            }
        }

        /// `numbers` with a rep, five seconds, or a step of distance more.
        static func more(_ numbers: SetNumbers) -> SetNumbers {
            var more = numbers
            more.target = switch numbers.target {
            case let .reps(reps): .reps(reps + 1)
            case let .time(seconds): .time(seconds: seconds + 5)
            case let .distance(far): .distance(Distance(far.amount + far.unit.step, far.unit))
            }
            return more
        }

        static func key(of live: LiveWorkout, _ kind: Kind, edited: Bool) -> Key {
            Key(
                kind: kind,
                logged: live.workoutSession.sets.count,
                isPaused: live.workoutSession.isPaused,
                isSkipped: live.workoutSession.sets.last?.restSkippedAt != nil,
                hasCount: live.workoutSession.count != nil,
                isEdited: edited,
            )
        }

        /// The 23 events: Start, the arrivals, time passing, every tap, a log at numbers of its
        /// own, a change to a logged set's, a jump to either end, and the oldest and the newest set
        /// taken back among them, and, once on a path, three edits.
        /// Each with the extend it is, if one.
        func events(for state: State, at now: Date) -> [(LiveWorkoutEvent, LiveWorkoutAction?)] {
            let live = state.live
            var actions: [LiveWorkoutAction] = [
                .skipRest, .pause, .resume, .finish, .discard,
            ]
            if let current = live.currentSet {
                actions.append(.log(current))
                if let row = live.currentExercise {
                    actions.append(.log(
                        current,
                        done: Self.more(row.plannedNumbers(round: current.round)),
                    ))
                }
                let after = live.workout.nextSet(
                    notIn: Set(live.workoutSession.sets.map(\.planned)).union([current]),
                )
                if let after {
                    actions.append(.log(after))
                }
                let clock = live.workoutSession.clock(at: now)
                actions.append(.beginCount(SetCount(set: current, startClock: clock)))
            }
            if let logged = live.workoutSession.sets.first {
                actions.append(.log(logged.planned))
                actions.append(.change(logged.planned, to: Self.more(logged.numbers)))
            }
            actions += [live.workout.exercises.first, live.workout.exercises.last]
                .compactMap { $0.map { .jump(to: $0.id) } }
            actions += [live.workoutSession.sets.first, live.workoutSession.sets.last]
                .compactMap { $0.map { .unlog($0.planned) } }
            var events: [(LiveWorkoutEvent, LiveWorkoutAction?)] = [
                (.start(live.workout.id), nil), (.arrived, nil), (.startLanded, nil),
                (.timePassed, nil),
                (.did(.extendRest(by: 15)), .extendRest(by: 15)),
                (.did(.extendCount(by: 15)), .extendCount(by: 15)),
            ]
            events += actions.map { (.did($0), nil) }
            if !state.isEdited {
                events += edits(of: live).flatMap { edited in
                    [(.edited(edited), nil), (.edited(edited, isOnTheWay: true), nil)]
                }
            }
            return events
        }

        /// A row deleted (the current one, else the last), the current row's measure flipped, a
        /// set added to the last row, with the rest after the last set logged raised to its
        /// longest while a set is current, which would run that rest again, over or not. One
        /// edit, not two: a fourth tripled the walk's time.
        func edits(of live: LiveWorkout) -> [Workout] {
            var edits: [Workout] = []
            let rows = live.workout.exercises
            guard let last = rows.last else { return [] }
            let target = live.currentExercise ?? last
            var deleted = live.workout
            deleted.exercises.removeAll { $0.id == target.id }
            edits.append(deleted)
            var flipped = live.workout
            if let index = flipped.exercises.firstIndex(where: { $0.id == target.id }) {
                flipped.exercises[index].plan.target = target.plan.target.isTime
                    ? .reps(10) : .time(seconds: 20)
                edits.append(flipped)
            }
            var added = live.workout
            added.exercises[added.exercises.count - 1].plan.sets += 1
            // Past the last set, a set added rests as it should, without the rest raised. Nor is
            // it raised over a count begun before the rest's end, which an edit lengthening a
            // running rest leaves to run out under it (+15 s refuses that rest).
            let countUnder = if let count = live.workoutSession.count, let rest = live.rest() {
                count.startClock < rest.leaveClock
            } else {
                false
            }
            if live.currentSet != nil, !countUnder,
               let rested = live.workoutSession.sets.last?.row,
               let index = added.exercises.firstIndex(where: { $0.id == rested })
            {
                added.exercises[index].setRest(WorkoutExercise.restRange.upperBound)
                if added.isInSuperset(rested) {
                    added.setRestAfterRound(WorkoutExercise.restRange.upperBound, of: rested)
                }
            }
            edits.append(added)
            return edits
        }

        /// `event` at `now` from `state`, in situation `before`, checked; the result and its
        /// situation, to follow. Nil once discarded, and for an event refused: that leaves the
        /// workout as Start does, which is checked in full and followed once at each moment, so
        /// a refused one is checked against the table and the tap rule alone.
        mutating func check(
            _ state: State,
            _ before: Kind,
            _ event: LiveWorkoutEvent,
            at now: Date,
        ) -> (LiveWorkout, Kind)? {
            let live = state.live
            let after = live.handling(event, at: now)
            let isRefused = after == live && !Self.isStart(event)
            let situation = isRefused ? nil : after?.situation(at: now) ?? .notStarted
            let afterKind = situation.map(Kind.init) ?? before
            // Described only on a failure: reflecting an event into text is most of a step's cost.
            func fail(_ what: String) {
                failures
                    .append(
                        "\(name): \(before) + \(event) at \(now.timeIntervalSince(start)): \(what)",
                    )
            }

            // 1. In the table.
            if !Self.allowed(from: before, by: event, in: live).contains(afterKind) {
                fail("led to \(afterKind)")
            }
            // 2. One rule for a tap.
            if case let .did(action) = event,
               !Self.isSame(after?.workoutSession, live.applying(action, at: now))
            {
                fail("not the rule the Watch replays")
            }
            guard let after, let situation else { return nil }
            // 3. A screen opening agrees.
            let shown = after.workoutSession.isInProgress ? after : nil
            let opened = LiveWorkoutPhase(resuming: shown, at: now)
            if !Self.opens(opened, on: shown == nil ? .notStarted : situation) {
                fail("a screen opens on \(opened)")
            }
            let status = shown.flatMap { opened.statusOfSet(shown: $0, stored: $0, at: now) }
            if let shown, !Self.statusFits(status, in: situation, opened: opened, on: shown) {
                fail("a screen opens on \(opened) its set \(String(describing: status))")
            }
            // 4. and 5. Time settled; an event again at the same moment changes nothing more.
            if case let .doing(_, timed?) = situation, event == .timePassed,
               timed.isOver(atClock: after.workoutSession.clock(at: now))
            {
                fail("a count run out still counts")
            }
            if Self.isIdempotent(event, on: live), after.handling(event, at: now) != after {
                fail("again, it changed")
            }
            Self.checkInvariants(
                Transition(
                    before: live,
                    after: after,
                    situation: situation,
                    event: event,
                    now: now,
                    isEdited: state.isEdited,
                ),
                fail: fail,
            )
            return (after, afterKind)
        }
    }

    /// One event checked: the workout before and after it, at its moment.
    struct Transition {
        let before: LiveWorkout
        let after: LiveWorkout
        /// `after`'s situation at `now`.
        let situation: LiveWorkoutSituation
        let event: LiveWorkoutEvent
        let now: Date
        /// Whether an edit came earlier on the path.
        let isEdited: Bool
    }
}
