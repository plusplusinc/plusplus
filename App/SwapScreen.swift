import DesignSystem
import SwiftUI
import WorkoutStore

/// Another exercise for a workout's row: what its list offers, as it was when the list opened, so
/// the list stays put as it goes, the row by then the new exercise's.
struct ExerciseSwap: Hashable {
    private let id = UUID()
    let exercises: ExerciseList
    /// The row's exercise, which the list leaves out until a search finds it.
    let current: Exercise
    let onPick: (Exercise) -> Void
    /// Stores the exercise, then gives it the row.
    let onCreate: (CreatedExercise) async -> Void

    init(
        of current: Exercise,
        in exercises: ExerciseList,
        onPick: @escaping (Exercise) -> Void,
        onCreate: @escaping (CreatedExercise) async -> Void,
    ) {
        self.current = current
        self.exercises = exercises
        self.onPick = onPick
        self.onCreate = onCreate
    }

    static func == (one: Self, other: Self) -> Bool {
        one.id == other.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// The exercise sheet's Swap exercise…, pushed inside it under the system's back button: Add
/// exercise's list (`ExerciseListView`), opening at each swap with the row's exercise's muscle
/// groups and kind on in its filters (`ExerciseList.swapFilter(for:)`), so it shows the exercises
/// like it, and Clear shows them all. A search looks through every exercise until those filters
/// are changed. They are apart from Add exercise's, which stay as they were.
///
/// A tap, or Create, gives the row that exercise and goes back to the sheet, now the new
/// exercise's; a tap on the row's own, which a search finds, only goes back. Create with nothing
/// typed names it "New exercise", to rename in Customize.
struct SwapScreen: View {
    let swap: ExerciseSwap
    /// Goes back to the sheet, the row swapped.
    let onSwapped: () -> Void

    @State private var filter: ExerciseFilter
    /// A second tap as the list slides away picks nothing.
    @State private var isPicked = false
    @Environment(\.expandSheet) private var expandSheet

    init(swap: ExerciseSwap, onSwapped: @escaping () -> Void) {
        self.swap = swap
        self.onSwapped = onSwapped
        _filter = State(initialValue: swap.exercises.swapFilter(for: swap.current))
    }

    var body: some View {
        ExerciseListView(
            exercises: swap.exercises,
            swapping: swap.current,
            filter: $filter,
            onTap: { exercise in
                guard !isPicked else { return }
                isPicked = true
                swap.onPick(exercise)
                onSwapped()
            },
            rowActions: { _ in EmptyModifier() },
            barTitle: "Swap exercise",
            barLeading: EmptyView(),
            leadingRoom: Touch.minimum + Spacing.sm,
            onExpand: expandSheet.expand,
            onCreate: { created, _ in
                guard !isPicked else { return }
                isPicked = true
                await swap.onCreate(created)
                onSwapped()
            },
        )
        .navigationTitle("Swap exercise")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    if let exercise = Exercise.builtIn(id: "push-up") {
        NavigationStack {
            SwapScreen(
                swap: ExerciseSwap(
                    of: exercise,
                    in: .builtIn,
                    onPick: { _ in },
                    onCreate: { _ in },
                ),
            ) { }
        }
    }
}
