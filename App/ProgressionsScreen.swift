import DesignSystem
import SwiftUI
import WorkoutStore

/// Progressions, pushed from Customize's row: a card (`ProgressionCard`) for each progression the
/// exercise is in, A to Z by name, as Swap exercise's Progression has (`ProgressionList`), and
/// "Add to progression" under them. Here the cards are where the order is changed and exercises
/// are taken out, each change made at once, as Customize's are.
///
/// While a card has more than one row, each has a grip, and a row held anywhere lifts and drags to
/// a new place in its card, as on Routine (`ReorderStack`), never into another. VoiceOver reads its
/// place and moves it with Move up and Move down, saying which it passed. Swiped left, it shows a
/// gray Remove, which takes it out of that progression alone. Removing the exercise customized
/// takes its card off the screen with the row; the last card gone leaves the pill, not another
/// screen under the finger. A tap on a row does nothing: nothing here swaps.
///
/// For an exercise in none as it opens, Add to progression is in its place, and turns into the
/// cards at the first pick.
struct ProgressionsScreen: View {
    let exercise: Exercise
    let editing: ProgressionEditing

    /// The exercises as they are now, as the form under this one gives them.
    private let given: ExerciseList
    /// The exercises as this screen's last change left them, or as last `given`. Its own, as what
    /// a pushed screen is given again by the one under it arrives with no animation.
    @State private var list: ExerciseList
    @State private var drag = ReorderDrag<Progression.ID, Exercise.ID>()
    @State private var question = ProgressionQuestion()
    @State private var pick = ProgressionPick()
    /// Whether it is Add to progression still: opened in none, with nothing picked yet.
    @State private var isFirstPick: Bool
    /// Whether that first pick is New progression's, its list open.
    @State private var isStarting = false
    @State private var position = ScrollPosition()
    @Environment(\.expandSheet) private var expandSheet
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(of exercise: Exercise, in list: ExerciseList, editing: ProgressionEditing) {
        self.exercise = exercise
        self.editing = editing
        given = list
        _list = State(initialValue: list)
        _isFirstPick = State(initialValue: list.progressions(with: exercise.id).isEmpty)
    }

    var body: some View {
        ZStack {
            if isFirstPick {
                AddToProgressionScreen(
                    adding: exercise,
                    exercises: list,
                    onPick: { id in
                        change(.add(exercise.id, to: id))
                        // The cards come once the list has gone.
                        withAnimation(.fade) { isFirstPick = false }
                    },
                    onNew: { isStarting = true },
                )
                .transition(.fadeThrough)
            } else {
                cards.transition(.fadeThrough)
            }
        }
        .startsProgression(
            $isStarting,
            with: exercise,
            exercises: list,
            create: editing.create,
            onPick: { other in
                // At once, under the list: it goes back to the cards.
                withTransaction(\.disablesAnimations, true) {
                    change(.start(exercise.id, with: other.id))
                    isFirstPick = false
                }
                isStarting = false
            },
        )
        .onAppear(perform: expandSheet.expand)
        // The name being typed as the row was tapped is saved once this has opened, and can put
        // the exercise in one of the app's.
        .onChange(of: given) {
            list = given
            if !given.progressions(with: exercise.id).isEmpty {
                isFirstPick = false
            }
        }
    }

    private func change(_ edit: ProgressionEdit) {
        list = editing.change(edit)
    }

    private var cards: some View {
        let progressions = list.progressions(with: exercise.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(progressions) { card(of: $0) }
                AddPill("Add to progression") { pick.isAddingToProgression = true }
                    .accessibilityIdentifier("progression.addTo")
            }
            .padding(.horizontal, Spacing.md)
            .padding(.top, Spacing.sm)
            .padding(.bottom, Spacing.xl)
            .reorderDrag(
                drag,
                among: progressions.map(\.id),
                card: { heldRow($0, in: $1) },
            )
        }
        .scrollPosition($position)
        .railAutoscroll($position)
        .headerGround()
        // One row open at a time, closed by a scroll or a tap anywhere else.
        .swipeActionsContainer()
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle("Progressions")
        .navigationBarTitleDisplayMode(.inline)
        .modifier(ProgressionAlerts(question: $question, list: list) { edit in
            withAnimation(cardGoing(reduceMotion)) { change(edit) }
        })
        .modifier(ProgressionPicking(
            pick: $pick,
            exercise: exercise,
            exercises: list,
            create: editing.create,
            onAdd: { edit, _ in change(edit) },
        ))
    }

    private func card(of progression: Progression) -> some View {
        let exercises = progression.exercises
        return ProgressionCard(
            progression: progression,
            isEmpty: exercises.isEmpty,
            addExercise: { pick.growing = progression.id },
            question: $question,
            rows: {
                ReorderStack(
                    exercises,
                    id: progression.id,
                    drag: drag,
                    isMovable: exercises.count > 1,
                    onMove: { change(.reorder(progression.id, to: $0)) },
                    row: { row($0, in: progression) },
                )
            },
        )
        .reorderZone(drag, for: progression.id)
        .padding(.bottom, Spacing.sm + Spacing.xs)
        .transition(.asymmetric(
            insertion: .identity,
            removal: reduceMotion ? .fade : AnyTransition(.cutAway),
        ))
    }

    /// The row with what acts on it, Remove outermost, so the stack's hold goes outside it, as
    /// Routine's rows have them.
    private func row(_ exercise: Exercise, in progression: Progression) -> some View {
        let exercises = progression.exercises
        let place = exercises.firstIndex { $0.id == exercise.id } ?? 0
        let equipment = list.equipment.line(of: exercise.equipment)
        let isMovable = exercises.count > 1
        return ProgressionRow(
            exercise.name,
            equipment: equipment,
            isChecked: exercise.id == self.exercise.id,
            hasGrip: isMovable,
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isMovable ? "\(place + 1), \(exercise.name)" : exercise.name)
        .accessibilityValue(equipment ?? "")
        .accessibilityAddTraits(exercise.id == self.exercise.id ? .isSelected : [])
        .accessibilityIdentifier("exercises.row")
        .accessibilityActions {
            if place > 0 {
                Button("Move up") { step(progression, at: place, wentUp: true) }
            }
            if place + 1 < exercises.count {
                Button("Move down") { step(progression, at: place, wentUp: false) }
            }
        }
        .cardRowRemove(Removal(exercise: exercise.id, reduceMotion: reduceMotion)) { removal in
            withAnimation(cardGoing(removal.reduceMotion)) {
                change(.remove(removal.exercise, from: progression.id))
            }
        }
    }

    /// What a swipe's Remove reads, which has to come in its value (`rowSwipe`).
    private struct Removal: Equatable {
        let exercise: Exercise.ID
        let reduceMotion: Bool
    }

    /// The room of a card, or a row, closing as it goes.
    private func cardGoing(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .afterCardCrossfade : .snappy
    }

    /// The held row, as its card shows it. Its own card alone takes it, so it is always there.
    @ViewBuilder
    private func heldRow(_ id: Exercise.ID, in progression: Progression.ID) -> some View {
        if let exercise = list.exercise(id: id) {
            ProgressionRow(
                exercise.name,
                equipment: list.equipment.line(of: exercise.equipment),
                isChecked: id == self.exercise.id,
                hasGrip: true,
            )
        }
    }

    /// Moves the exercise at `place` one place with VoiceOver's Move up or Move down, and says
    /// which it passed.
    private func step(_ progression: Progression, at place: Int, wentUp: Bool) {
        let to = wentUp ? place - 1 : place + 1
        let passed = progression.exercises[to].name
        var ids = progression.exercises.map(\.id)
        ids.insert(ids.remove(at: place), at: to)
        change(.reorder(progression.id, to: ids))
        AccessibilityNotification.Announcement(movedPast(passed, wentUp: wentUp)).post()
    }
}

#Preview("In one") {
    if let exercise = Exercise.builtIn(id: "push-up") {
        NavigationStack {
            ProgressionsScreen(of: exercise, in: .builtIn, editing: .preview)
        }
    }
}

#Preview("In none") {
    if let exercise = Exercise.builtIn(id: "dumbbell-bench-press") {
        NavigationStack {
            ProgressionsScreen(of: exercise, in: .builtIn, editing: .preview)
        }
    }
}
