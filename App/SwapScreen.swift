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
    let editing: ProgressionEditing

    init(
        of current: Exercise,
        in exercises: ExerciseList,
        onPick: @escaping (Exercise) -> Bool,
        onCreate: @escaping (CreatedExercise) async -> Bool,
        editing: ProgressionEditing,
    ) {
        self.current = current
        self.exercises = exercises
        self.onPick = onPick
        self.onCreate = onCreate
        self.editing = editing
    }

    static func == (one: Self, other: Self) -> Bool {
        one.id == other.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

/// The exercise sheet's Swap exercise…, pushed inside it under the system's back button: two
/// views under a control, the progressions the exercise is in (`ProgressionList`), where it opens
/// for one in any, and all exercises, where it opens for one in none. That is Add exercise's list
/// (`ExerciseListView`), opening at each swap with the row's exercise's muscle groups and kind on
/// in its filters (`ExerciseList.filter(openingFor:)`), so it shows the exercises like it, and
/// Clear shows them all. A search looks through every exercise until those filters are changed.
/// They are apart from Add exercise's, which stay as they were. Level is in both views, the
/// progressions' one filter, and going to the other view turns it off, by the control or by a
/// search (`ExerciseFilter.moved(from:to:)`).
///
/// A card's Add exercise pushes the exercise list (`ProgressionExercisePicker`), whose pick joins
/// that card, and the pill under the cards pushes Add to progression (`AddToProgressionScreen`).
/// A pick there, or the exercise picked for a new progression a screen further on, comes straight
/// back here, where the change already shows.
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

    /// As the list was when it opened, but for the changes made to the progressions from here.
    @State private var exercises: ExerciseList
    @State private var filter: ExerciseFilter
    /// The row's exercise, while the filters are those the list opened with for it.
    @State private var opened: Set<Exercise.ID>?
    @State private var view: SwapView
    /// The progression Add exercise is open for.
    @State private var growing: Progression.ID?
    @State private var isAddingToProgression = false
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
        _exercises = State(initialValue: swap.exercises)
        _view = State(initialValue: swap.exercises.swapView(openingFor: swap.current))
        _filter = State(initialValue: swap.exercises.filter(openingFor: [swap.current]))
        _opened = State(initialValue: [swap.current.id])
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

    private var hasProgression: Bool {
        !exercises.progressions(with: swap.current.id).isEmpty
    }

    private func change(_ edit: ProgressionEdit) {
        exercises = swap.editing.change(edit)
        // In none, there is no Level to turn off.
        if !hasProgression {
            filter.level = Level.scale
        }
    }

    /// Makes `edit`, which adds `added`, and comes back from wherever it was picked, one screen or
    /// two away, to the change already made, none of it fading in as the screens part.
    private func add(_ edit: ProgressionEdit, of added: Exercise.ID...) {
        withTransaction(\.disablesAnimations, true) {
            change(edit)
            filter = exercises.filter(filter, showing: added)
        }
        growing = nil
        isAddingToProgression = false
    }

    private var views: SwapViews {
        SwapViews(
            current: swap.current,
            hasProgression: hasProgression,
            picked: $view,
            change: change,
            addExercise: { id in
                guard !isPicked else { return }
                growing = id
            },
            addToProgression: {
                guard !isPicked else { return }
                isAddingToProgression = true
            },
        )
    }

    var body: some View {
        ExerciseListView(
            exercises: exercises,
            marked: checked.map { [$0] } ?? [],
            views: views,
            filter: $filter,
            opened: $opened,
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
        .navigationDestination(item: $growing) { id in
            ProgressionExercisePicker(
                "Add exercise",
                exercises: exercises,
                goingWith: exercises.progression(id: id)?.exercises ?? [],
                create: swap.editing.create,
                onPick: { add(.add($0.id, to: id), of: $0.id) },
            )
        }
        .navigationDestination(isPresented: $isAddingToProgression) {
            AddToProgressionScreen(
                adding: swap.current,
                exercises: exercises,
                create: swap.editing.create,
                onPick: { add(.add(swap.current.id, to: $0), of: swap.current.id) },
                onStart: { add(.start(swap.current.id, with: $0.id), of: swap.current.id, $0.id) },
            )
        }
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
                    editing: .preview,
                ),
            ) { } onRefused: { }
        }
    }
}
