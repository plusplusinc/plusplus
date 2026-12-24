import Testing
@testable import WorkoutStore

extension Exercise {
    /// The built-in exercise named `name`; a failed requirement when there is none.
    static func builtIn(named name: String) throws -> Exercise {
        try #require(builtIn.first { $0.name == name }, "No built-in named \(name)")
    }

    /// The built-in exercises named, in order.
    static func builtIn(named names: [String]) throws -> [Exercise] {
        try names.map(builtIn(named:))
    }
}

extension WorkoutExercise {
    /// A row of the built-in exercise named `name`, its default plan changed by `edit`. It reads in
    /// its weight's unit, pounds unless `edit` sets another, as with that the app's, and in the
    /// distance unit that goes with it.
    static func builtIn(
        _ name: String,
        _ edit: (inout ExercisePlan) -> Void = { _ in },
    ) throws -> WorkoutExercise {
        let exercise = try Exercise.builtIn(named: name)
        var plan = exercise.defaultPlan(in: .pounds)
        edit(&plan)
        let unit = plan.weight?.unit ?? .pounds
        let read = exercise.weighed(in: unit).measured(in: exercise.course.unit(app: unit))
        return WorkoutExercise(exercise: read, plan: plan)
    }
}
