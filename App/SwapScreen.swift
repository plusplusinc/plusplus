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
    /// Gives the row the exercise, saved at once, and says whether it could.
    let onPick: (Exercise) -> Bool
    /// Stores the exercise, then gives it the row, and says whether it could.
    let onCreate: (CreatedExercise) async -> Bool

    init(
        of current: Exercise,
        in exercises: ExerciseList,
        onPick: @escaping (Exercise) -> Bool,
        onCreate: @escaping (CreatedExercise) async -> Bool,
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
/// are changed. They are apart from Add exercise's, which stay as they were. Difficulty is in both
/// views, the progression's one filter, and going to the other view turns it off, by the control
/// or by a search (`ExerciseFilter.moved(from:to:)`).
///
/// The row's own exercise is checked wherever it is listed, and a tap on it does nothing. A tap on
/// another, or Create, gives the row that exercise at once, and shows it in beats: the check moves
/// to the one picked, with a haptic, and rests there (`WorkoutScreen.swapPicked`); then the whole
/// sheet closes, and the workout's row, still named as it was, turns to the new exercise
/// (`WorkoutScreen.showSwap()`). Create with nothing typed names it "New exercise", to rename in
/// Customize.
struct SwapScreen: View {
    let swap: ExerciseSwap
    /// Closes the sheet, the row swapped and the check seen moving.
    let onSwapped: () -> Void
    /// Goes back to the sheet, the row as it was: its last set was logged on the Watch meanwhile,
    /// or the exercise picked is being deleted.
    let onRefused: () -> Void

    @State private var filter: ExerciseFilter
    @State private var isFilterAsOpened = true
    @State private var view = SwapView.progression
    /// The exercise checked. A created one is not in the list, so the check only leaves the old.
    @State private var checked: Exercise.ID?
    /// From a pick or Create on, a second tap picks nothing.
    @State private var isPicked = false
    @Environment(\.expandSheet) private var expandSheet

    init(
        swap: ExerciseSwap,
        onSwapped: @escaping () -> Void,
        onRefused: @escaping () -> Void,
    ) {
        self.swap = swap
        self.onSwapped = onSwapped
        self.onRefused = onRefused
        _filter = State(initialValue: swap.exercises.swapFilter(for: swap.current))
        _checked = State(initialValue: swap.current.id)
    }

    /// Moves the check to `picked`, off the list for one just created, and closes once it has
    /// been seen.
    private func finish(with picked: Exercise.ID?) {
        let tapped = ContinuousClock.now
        withAnimation(.fade) { checked = picked }
        Task {
            try? await beat(until: tapped + WorkoutScreen.swapPicked)
            onSwapped()
        }
    }

    /// The filters as someone changes them, which a search from Progression can. All but
    /// Difficulty are All exercises', so the list stays there, no longer as it opened; Difficulty
    /// is in both views, and changes neither.
    private var changedFilter: Binding<ExerciseFilter> {
        Binding { filter } set: { changed in
            let isDifficultyAlone = changed.isSameButDifficulty(as: filter)
            filter = changed
            guard !isDifficultyAlone else { return }
            isFilterAsOpened = false
            view = .all
        }
    }

    var body: some View {
        ExerciseListView(
            exercises: swap.exercises,
            swapping: Swapping(
                current: swap.current,
                checked: checked,
                hasProgression: !swap.exercises.progression(with: swap.current).isEmpty,
                view: $view,
                isFilterAsOpened: isFilterAsOpened,
            ),
            filter: changedFilter,
            onTap: { exercise in
                guard !isPicked else { return }
                isPicked = true
                guard swap.onPick(exercise) else { return onRefused() }
                finish(with: exercise.id)
            },
            rowActions: { _ in EmptyModifier() },
            barTitle: "Swap exercise",
            barLeading: EmptyView(),
            leadingRoom: Touch.minimum + Spacing.sm,
            onExpand: expandSheet.expand,
            onCreate: { created, _ in
                guard !isPicked else { return }
                isPicked = true
                guard await swap.onCreate(created) else { return onRefused() }
                finish(with: nil)
            },
        )
        .sensoryFeedback(.picked, trigger: checked)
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
                    onPick: { _ in true },
                    onCreate: { _ in true },
                ),
            ) { } onRefused: { }
        }
    }
}
