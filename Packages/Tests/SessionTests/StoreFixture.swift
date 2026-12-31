import Foundation
import SwiftData
@testable import WorkoutStore

/// What a suite of sessions over a saved store starts from: a container of its own, and a
/// relaunch, which is a second store over the same container, so it sees only what landed. A copy
/// of `WorkoutStoreTests`' own: test targets share code only through a package target, which these
/// few lines aren't worth.
protocol StoreFixture {
    var container: ModelContainer { get }
}

extension StoreFixture {
    func relaunch() -> Store {
        Store(modelContainer: container)
    }

    /// An explicit date, so nothing rests on how fast the test runs. A suite on a clock of its
    /// own declares its own `at(_:)`.
    static func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    /// A workout of push-ups, for a suite that tells its workouts apart by name.
    static func workout(_ name: String) -> Workout {
        Workout(
            name: name,
            exercises: Exercise.builtIn(id: "push-up")
                .map { [WorkoutExercise(exercise: $0, weightUnit: .pounds)] } ?? [],
        )
    }
}

extension Store {
    /// Saves a routine of `subroutine` alone.
    func save(_ subroutine: Subroutine) throws {
        try save(Routine([subroutine]))
    }
}

extension ModelContainer {
    /// An empty store in today's shape, in memory.
    static func inMemory() throws -> ModelContainer {
        try WorkoutStoreContainer.make(mode: .inMemory, schema: Store.schema)
    }
}
