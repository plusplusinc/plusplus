import DesignSystem
import SwiftUI
import WorkoutStore

/// The exercise list (`ExerciseListView`), pushed to pick one that goes with `others`, the
/// exercises of a progression or the one a new progression starts from: it opens on their muscle
/// groups and kind, as Swap exercise's does on its exercise's, with them checked. A tap hands
/// the exercise over, and so does Create, once it is stored; the host then leaves the list.
struct ProgressionExercisePicker: View {
    let title: LocalizedStringKey
    /// This and `others` are as they were when it opened, so it leaves looking as it was at the
    /// pick, whose change reaches the host as the two part.
    @State private var exercises: ExerciseList
    @State private var others: [Exercise]
    /// Stores an exercise just made, and gives it once stored.
    let create: (CreatedExercise) async -> Exercise
    let onPick: (Exercise) -> Void

    @State private var filter: ExerciseFilter
    @State private var opened: Set<Exercise.ID>?
    /// From a pick or Create on, a second tap picks nothing.
    @State private var isPicked = false
    /// Left before what Create made was stored, which then joins nothing.
    @State private var isGone = false
    @Environment(\.expandSheet) private var expandSheet

    init(
        _ title: LocalizedStringKey,
        exercises: ExerciseList,
        goingWith others: [Exercise],
        create: @escaping (CreatedExercise) async -> Exercise,
        onPick: @escaping (Exercise) -> Void,
    ) {
        self.title = title
        self.create = create
        self.onPick = onPick
        _exercises = State(initialValue: exercises)
        _others = State(initialValue: others)
        _filter = State(initialValue: exercises.filter(openingFor: others))
        _opened = State(initialValue: Set(others.map(\.id)))
    }

    var body: some View {
        ExerciseListView(
            exercises: exercises,
            marked: Set(others.map(\.id)),
            filter: $filter,
            opened: $opened,
            onTap: { exercise in
                guard !isPicked else { return }
                isPicked = true
                onPick(exercise)
            },
            rowActions: { _ in EmptyModifier() },
            barTitle: title,
            barLeading: EmptyView(),
            leadingRoom: Touch.minimum + Spacing.sm,
            onExpand: expandSheet.expand,
            onCreate: { created, _ in
                guard !isPicked else { return }
                isPicked = true
                let exercise = await create(created)
                guard !isGone else { return }
                onPick(exercise)
            },
        )
        .onDisappear { isGone = true }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    if let exercise = Exercise.builtIn(id: "push-up") {
        NavigationStack {
            ProgressionExercisePicker(
                "New progression",
                exercises: .builtIn,
                goingWith: [exercise],
                create: { Exercise(created: $0) },
                onPick: { _ in },
            )
        }
    }
}
