import Foundation
import SwiftData
import Testing
@testable import Session
@testable import WorkoutStore

/// "Log early" keeps its set whatever comes while its key fills: stored at the tap, by the phase
/// that starts the beat, so nothing that takes the beat's place can lose it.
@Suite("Log early, interrupted")
struct AppSessionEarlyLogTests {
    /// What comes 0.1 s after the tap, inside the beat.
    enum Interruption: CaseIterable, Sendable {
        case nothing
        case edit
        case rowDeleted
        case watchPause
        case watchSecondLog
        case watchFinish
        case finish
        case screenGoes
        /// The app is closed in the background, never to come back to its beat.
        case appCloses
    }

    private static func at(_ seconds: Double) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// The set counts from here: its "Start in" and its hold are over.
    private static let lead = Double(LiveWorkout.startIn) + LiveWorkout.startInHold

    @Test("The set is stored at the tap's time", arguments: Interruption.allCases)
    func kept(through interruption: Interruption) async throws {
        let container = try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
        let exercise = try #require(Exercise.builtIn(id: "plank"))
        var plank = WorkoutExercise(exercise: exercise, weightUnit: .pounds)
        plank.plan.sets = 3
        plank.plan.target = .time(seconds: 30)
        plank.setRest(0)
        let workout = Workout(name: "Core", exercises: [plank])
        let store = Store(modelContainer: container)
        try await store.save(workout, at: Self.at(0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.start(on: workout.id, at: Self.at(0))
        session.beginCount(at: Self.at(0))
        let set = PlannedSet(row: plank.id, round: 1, side: nil)
        let tapped = Self.at(Self.lead + 12)
        let inBeat = tapped.addingTimeInterval(0.1)
        var phase = LiveWorkoutPhase.running
        let entered = phase.logEarly(set) { session.log(set, at: tapped) }
        #expect(entered)

        switch interruption {
        case .nothing, .appCloses:
            break
        case .edit:
            var edited = workout
            edited.exercises[0].plan.target = .reps(10)
            session.save(edited)
            let live = session.workoutSession.map {
                LiveWorkout(workout: edited, workoutSession: $0)
            }
            let changed = phase.settleEdit(on: live, upOn: set, from: nil, at: inBeat)
            #expect(!changed, "The beat plays on, its log to show")
        case .rowDeleted:
            var edited = workout
            edited.exercises = [WorkoutExercise(exercise: exercise, weightUnit: .pounds)]
            session.save(edited)
        case .watchPause:
            session.send(.did(.pause), at: inBeat)
        case .watchSecondLog:
            session.send(.did(.log(set)), at: inBeat)
        case .watchFinish:
            session.send(.did(.finish), at: inBeat)
        case .finish:
            let running = try #require(session.workoutSession)
            let ended = phase.end(running, at: inBeat)
            #expect(ended)
            session.finish(at: inBeat)
        case .screenGoes:
            let live = session.workoutSession.map {
                LiveWorkout(workout: workout, workoutSession: $0)
            }
            phase.settleAtOnce(resuming: live, at: inBeat)
            #expect(phase == .running)
        }
        await session.writesLanded()

        let stored = try ModelContext(container).fetch(FetchDescriptor<StoredWorkoutSession>())
            .map(\.workoutSession)
        let sets = try #require(stored.first).sets
        #expect(stored.count == 1)
        #expect(sets.map(\.planned) == [set])
        #expect(sets.first?.numbers.target == .time(seconds: 12))
        #expect(sets.first?.loggedAt == tapped)
    }

    @Test("Refused off rest, as on a double tap's second, it stores nothing more")
    func refused() {
        let set = PlannedSet(row: UUID(), round: 1, side: nil)
        for phase in [LiveWorkoutPhase.idle, .countingIn, .loggingEarly(set), .held(set)] {
            var tapped = phase
            var stores = 0
            let entered = tapped.logEarly(set) { stores += 1 }
            #expect(!entered, "\(phase)")
            #expect(stores == 0, "\(phase)")
            #expect(tapped == phase)
        }
    }
}
