import DesignSystem
import SwiftUI
import WorkoutStore

/// Another exercise for a workout's row: what its list offers, as it was when the list opened, so
/// the list stays put as it goes, the row by then the new exercise's.
struct ExerciseSwap: Hashable {
    private let id = UUID()
    let exercises: ExerciseList
    /// The row's exercise, marked in the list.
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

/// The exercise sheet's Swap exercise…, pushed inside it under the system's back button. For an
/// exercise with a progression it opens on that (`ProgressionList`), under a control whose other
/// view is all exercises; for one with none, all exercises is the only view. That is Add
/// exercise's list (`ExerciseListView`), opening at each swap with the row's exercise's muscle
/// groups and kind on in its filters (`ExerciseList.swapFilter(for:)`), so it shows the exercises
/// like it, and Clear shows them all. A search looks through every exercise until those filters
/// are changed. They are apart from Add exercise's, which stay as they were.
///
/// The row's own exercise is marked wherever it is listed, and a tap on it does nothing. A tap on
/// another, or Create, gives the row that exercise and goes back to the sheet, now the new
/// exercise's. Create with nothing typed names it "New exercise", to rename in Customize.
struct SwapScreen: View {
    let swap: ExerciseSwap
    /// Goes back to the sheet, the row swapped.
    let onSwapped: () -> Void

    @State private var filter: ExerciseFilter
    @State private var isFilterAsOpened = true
    @State private var view = SwapView.progression
    /// A second tap as the list slides away picks nothing.
    @State private var isPicked = false
    @Environment(\.expandSheet) private var expandSheet

    init(swap: ExerciseSwap, onSwapped: @escaping () -> Void) {
        self.swap = swap
        self.onSwapped = onSwapped
        _filter = State(initialValue: swap.exercises.swapFilter(for: swap.current))
    }

    /// The filters as someone changes them, which a search from Progression can: they are All
    /// exercises', so the list stays there.
    private var changedFilter: Binding<ExerciseFilter> {
        Binding { filter } set: { changed in
            filter = changed
            isFilterAsOpened = false
            view = .all
        }
    }

    var body: some View {
        ExerciseListView(
            exercises: swap.exercises,
            swapping: Swapping(
                current: swap.current,
                progression: swap.exercises.progression(with: swap.current),
                view: $view,
                isFilterAsOpened: isFilterAsOpened,
            ),
            filter: changedFilter,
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
