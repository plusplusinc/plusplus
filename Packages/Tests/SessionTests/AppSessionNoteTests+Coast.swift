import Foundation
import SwiftData
import Synchronization
import Testing
@testable import Session
@testable import WorkoutStore

/// Holds each save to `container` as it lands, on the store's queue, until the main actor has
/// made the edit given for it: an edit that comes in while that save is under way, at the one
/// moment the session cannot see it.
private final class SaveGate {
    private let observer: any NSObjectProtocol

    /// `edits[n]` runs during the nth save after this, if there is one.
    init(_ container: ModelContainer, edits: [@MainActor @Sendable () -> Void]) {
        let saves = Mutex(0)
        observer = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: nil,
        ) { note in
            guard (note.object as? ModelContext)?.container === container else { return }
            let save = saves.withLock { count in
                defer { count += 1 }
                return count
            }
            guard save < edits.count else { return }
            DispatchQueue.main.sync { MainActor.assumeIsolated { edits[save]() } }
        }
    }

    isolated deinit {
        NotificationCenter.default.removeObserver(observer)
    }
}

extension AppSessionNoteTests {
    /// A ruler coasting through an exercise change's landing: one step comes in during the save
    /// of the step before it, so the landing saves that one after, and the next during that
    /// save. The workout read back and shown must be the last step, not the one saved last.
    @Test("A step made as an exercise change saves the step before it is kept on screen")
    func stepDuringLandingKept() async throws {
        let workout = try Self.workout()
        let store = Store(modelContainer: container)
        try await store.save(workout, at: Date(timeIntervalSinceReferenceDate: 0))
        let session = AppSession(workout: workout, store: store, namer: .muscleGroupsOnly)
        session.beatClock = StepClock()
        session.holdSaves(true)
        let step = { @MainActor @Sendable (sets: Int) in
            var edited = session.current
            edited.exercises[0].plan.sets = sets
            session.save(edited)
        }
        // The note's save, then step 3's, then step 4's.
        let gate = SaveGate(container, edits: [{ }, { step(4) }, { step(5) }])
        await session.changeExercises(
            weightUnit: .pounds,
            storing: {
                .save(.note("dumbbell-bench-press")) {
                    try await $0.saveNote("Seat on 4", ofBuiltIn: "dumbbell-bench-press")
                }
            },
            listing: {
                step(3)
                return $0.noting("dumbbell-bench-press", "Seat on 4")
            },
        )
        session.holdSaves(false)
        #expect(session.current.exercises[0].plan.sets == 5)
        await session.writesLanded()
        let relaunched = try #require(try await relaunch().launch(weightUnit: .pounds).workout)
        #expect(relaunched.exercises[0].plan.sets == 5)
        _ = gate
    }
}
