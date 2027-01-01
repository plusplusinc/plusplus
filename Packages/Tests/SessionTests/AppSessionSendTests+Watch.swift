import Foundation
import Testing
@testable import Session
@testable import WorkoutRules
@testable import WorkoutStore

/// The Watch's actions (`AppSession.receive(_:at:)`): what each stores is the rule's alone,
/// whatever the workout screen showing them does.
extension AppSessionSendTests {
    /// What the workout screen showing the action does with the store call it is handed.
    enum Showing: CaseIterable {
        case noScreen
        case stores
        case storesTwice
        case neverStores
    }

    /// Each thing the wrist does, on a workout where it changes something.
    enum WristAction: CaseIterable {
        case log
        case change
        case jump
        case unlog
        case skipRest
        case extendRest
        case extendCount
        case beginCount
        case pause
        case resume
        case finish
        case discard

        var from: Reached {
            switch self {
            case .log, .change, .jump, .pause, .resume, .discard: .doingReps
            case .unlog, .skipRest, .extendRest, .finish: .resting
            case .extendCount: .doingTimed
            case .beginCount: .comingUp
            }
        }

        func action(in workout: Workout) -> LiveWorkoutAction {
            let push = PlannedSet(row: workout.exercises[0].id, round: 1, side: nil)
            return switch self {
            case .log: .log(push)
            case .change: .change(push, to: SetNumbers(target: .reps(8), weight: nil))
            case .jump: .jump(to: workout.exercises[1].id)
            case .unlog: .unlog(push)
            case .skipRest: .skipRest
            case .extendRest: .extendRest(by: 15)
            case .extendCount: .extendCount(by: 15)
            case .beginCount: .beginCount(SetCount(set: push, startClock: 5))
            case .pause: .pause
            case .resume: .resume
            case .finish: .finish
            case .discard: .discard
            }
        }
    }

    @Test(
        """
        A Watch action is stored once, as the rule makes it at the wrist's time, whether the \
        screen showing it stores it, stores it twice, never does, or there is none
        """,
        arguments: WristAction.allCases, Showing.allCases,
    )
    func watchActionIsStoredOnce(wrist: WristAction, showing: Showing) throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        var tapped = try Self.drive(session, to: wrist.from)
        if wrist == .resume {
            session.send(.did(.pause), at: tapped)
            tapped += 5
        }
        let before = try #require(session.live)
        let action = wrist.action(in: workout)
        let made = before.handling(.did(action), at: tapped)?.workoutSession
        #expect(made != before.workoutSession, "Nothing to store, so nothing is tested")
        var writes = 0
        session.followWorkout { writes += 1 }
        if showing != .noScreen {
            session.attach(ShownScreen(id: UUID()) { shown, store in
                #expect(shown == action)
                #expect(session.workoutSession == before.workoutSession, "Stored before it shows")
                guard showing != .neverStores else { return }
                store()
                #expect(session.workoutSession != before.workoutSession, "Not stored as it shows")
                if showing == .storesTwice {
                    store()
                }
            })
        }

        session.receive(action, at: tapped)

        #expect(writes == 1)
        let isFinished = made?.isInProgress == false
        #expect(Self.facts(session.workoutSession) == (isFinished ? nil : Self.facts(made)))
        #expect(Self.facts(session.finished?.workoutSession)
            == (isFinished ? Self.facts(made) : nil))
    }

    @Test("""
    With no screen up, as after a launch in the background, a finish on the Watch leaves the app \
    on Log, the workout waiting to come in; a discard leaves it on the workout
    """, arguments: [LiveWorkoutAction.finish, .discard])
    func endWithNoScreen(ending: LiveWorkoutAction) throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let tapped = try Self.drive(session, to: .resting)
        let id = try #require(session.workoutSession?.id)

        session.receive(ending, at: tapped)

        #expect(session.workoutSession == nil)
        #expect(session.screen == (ending == .finish ? .log : .workout))
        #expect(session.justFinished == (ending == .finish ? id : nil))
    }

    @Test("A screen showing a finish on the Watch makes the trip to Log itself")
    func finishWithScreen() throws {
        let workout = try Self.workout()
        let session = AppSession(workout: workout, store: nil, namer: .muscleGroupsOnly)
        let tapped = try Self.drive(session, to: .resting)
        session.attach(ShownScreen(id: UUID()) { $1() })

        session.receive(.finish, at: tapped)

        #expect(session.workoutSession == nil)
        #expect(session.screen == .workout)
    }

    /// All of `workoutSession` that crosses the link, but its sets' ids: the rule gives a set a
    /// new one each time it runs.
    private static func facts(_ workoutSession: WorkoutSession?) -> WireSession? {
        guard var facts = workoutSession.map(WireSession.init) else { return nil }
        for index in facts.sets.indices {
            facts.sets[index].id = facts.id
        }
        return facts
    }
}
