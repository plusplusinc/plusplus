import DesignSystem
import SwiftUI
import WorkoutStore

/// Add to progression, pushed to put `exercise` in one: every progression by name, over where it
/// starts and ends (`Progression.span`), those it is in checked and taking no tap. First, under
/// any filter and any search, New progression, which pushes the exercise list to pick the one
/// that goes with it (`ProgressionExercisePicker`); back without a pick makes nothing.
///
/// Its one filter is Muscle, the exercise list's, by what a progression's exercises mainly work.
/// It opens on the exercise's groups (`ExerciseList.progressionFilter(openingFor:)`), which a
/// search looks past until they are changed. The search, in the bar, goes by name.
///
/// A pick, of a progression or of New progression's exercise, is the host's, which leaves both
/// screens at once.
struct AddToProgressionScreen: View {
    let exercise: Exercise
    let create: (CreatedExercise) async -> Exercise
    let onPick: (Progression.ID) -> Void
    let onStart: (_ other: Exercise) -> Void

    /// As they were when it opened, so it leaves looking as it was at the pick, whose change
    /// reaches the host as the two part.
    @State private var exercises: ExerciseList
    @State private var filter: ExerciseFilter
    @State private var isFilterAsOpened = true
    @State private var isChoosing = false
    @State private var query = ""
    @State private var top = ListTop()
    @State private var isStarting = false
    /// From a progression's pick on, a second tap picks nothing.
    @State private var isPicked = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.expandSheet) private var expandSheet

    init(
        adding exercise: Exercise,
        exercises: ExerciseList,
        create: @escaping (CreatedExercise) async -> Exercise,
        onPick: @escaping (Progression.ID) -> Void,
        onStart: @escaping (_ other: Exercise) -> Void,
    ) {
        self.exercise = exercise
        self.create = create
        self.onPick = onPick
        self.onStart = onStart
        _exercises = State(initialValue: exercises)
        _filter = State(initialValue: exercises.progressionFilter(openingFor: exercise))
    }

    var body: some View {
        // In a container of its own, as the exercise list is, so a new filter's list replaces the
        // list alone, and not the bar.
        ZStack { list }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .containerBackground(Color.pp(.background), for: .navigation)
            .onScrollGeometryChange(for: Bool.self) {
                // Past a pixel's rounding.
                $0.contentOffset.y + $0.contentInsets.top > 1
            } action: { top.isScrolled = $1 }
            .headerGround()
            .safeAreaBar(edge: .top) { filterBar }
            .sheet(isPresented: $isChoosing) {
                ExerciseFilterSheet(
                    sheet: .muscle,
                    filter: announcedFilter,
                    current: nil,
                    equipment: exercises.equipment,
                    onDone: { isChoosing = false },
                )
            }
            .modifier(BarSearch(
                text: search,
                title: "Add to progression",
                leading: EmptyView(),
                onOpen: expandSheet.expand,
                leadingRoom: Touch.minimum + Spacing.sm,
            ))
            .navigationTitle("Add to progression")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $isStarting) {
                ProgressionExercisePicker(
                    "New progression",
                    exercises: exercises,
                    goingWith: [exercise],
                    create: create,
                    onPick: onStart,
                )
            }
    }

    private var list: some View {
        let current = Set(exercises.progressions(with: exercise.id).map(\.id))
        return List {
            Button {
                guard !isPicked else { return }
                UIApplication.shared.dropKeyboard()
                isStarting = true
            } label: {
                NewItemLabel("New progression")
                    .font(.ppRowTitle)
            }
            .listRowBackground(Color.pp(.background))
            .listRowSeparator(.hidden, edges: .top)
            .accessibilityIdentifier("progressions.new")
            ForEach(exercises.progressions(
                by: filter,
                matching: query,
                isAsOpened: isFilterAsOpened,
            )) { progression in
                let isIn = current.contains(progression.id)
                Button {
                    guard !isPicked else { return }
                    isPicked = true
                    UIApplication.shared.dropKeyboard()
                    onPick(progression.id)
                } label: {
                    CheckedRowLabel(
                        title: progression.name,
                        detail: progression.span,
                        isChecked: isIn,
                    )
                }
                .inertWhileChecked(isIn)
                .listRowBackground(Color.pp(.background))
                .accessibilityIdentifier("progressions.row")
            }
        }
        // From its top at a new filter, or a search changed with the list scrolled, as the
        // exercise list is.
        .id([filter, top.resets] as [AnyHashable])
    }

    private var filterBar: some View {
        FilterButtonRow(isOn: filterInForce.isOn, shows: filterInForce) {
            announcedFilter.wrappedValue = ExerciseFilter()
        } buttons: {
            Button {
                UIApplication.shared.dropKeyboard()
                expandSheet.expand()
                isChoosing = true
            } label: {
                FilterLabel("Muscle", choice: filterInForce.muscleLabel)
            }
            .buttonStyle(.plain)
        }
        // Typed or cleared, the search's text comes with no animation of its own.
        .animation(.filterChange(reduceMotion: reduceMotion), value: filterInForce)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The filter as it narrows the list: a search looks past the one it opened with.
    private var filterInForce: ExerciseFilter {
        filter.inForce(isAsOpened: isFilterAsOpened, matching: query)
    }

    /// Each change one move, telling VoiceOver how many progressions show.
    private var announcedFilter: Binding<ExerciseFilter> {
        Binding { filterInForce } set: { changed in
            withAnimation(.filterChange(reduceMotion: reduceMotion)) {
                filter = changed
                isFilterAsOpened = false
            }
            let count = exercises.progressions(by: changed, matching: query).count
            AccessibilityNotification.Announcement(
                count == 1 ? "1 progression" : "\(count) progressions",
            ).post()
        }
    }

    private var search: Binding<String> {
        Binding { query } set: { changed in
            guard changed != query else { return }
            query = changed
            top.reset()
        }
    }
}

#Preview {
    if let exercise = Exercise.builtIn(id: "dumbbell-bench-press") {
        NavigationStack {
            AddToProgressionScreen(
                adding: exercise,
                exercises: .builtIn,
                create: { Exercise(created: $0) },
                onPick: { _ in },
                onStart: { _ in },
            )
        }
    }
}
