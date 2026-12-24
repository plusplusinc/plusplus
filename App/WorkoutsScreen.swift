import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Every saved workout, in alphabetical order of its name, each a `WorkoutRow`: its name,
/// estimated length, kind, equipment, and a bar of the muscles it works, as long as the workout
/// against the longest row shown, never less than 30 minutes (`WorkoutSummary.fullBarMinutes`).
/// The app launches here when a finish was the last thing done (`Store.Launch.workouts`).
/// Tapping one pushes it on the workout screen; the round green + at the bottom right, where an
/// empty workout's + sits, pushes a new one. A line runs under each row, the last included, as
/// under each row in Add exercise. With none saved, it says "No workouts" as an empty workout says
/// "No exercises" (`EmptyNote`), its bars and + where they always are.
///
/// Under the title, pinned once it scrolls away, the filters' bar (`WorkoutsFilterBar`): Muscle
/// and Equipment open sheets of chips, Length a sheet of presets and two wheels (`LengthSheet`),
/// and the three narrow the list together (`WorkoutFilter`). A change animates in one `.tapChange`
/// move, as Add exercise's, the bars that stay taking their new scale, and VoiceOver hears the
/// new count. Under the
/// matches, a workout one piece of equipment short is listed under "Also needs" and a button
/// that adds the piece (`NeedsHeader`). The filters hold through opening a workout and coming
/// back, and clear as the screen leaves for another place.
///
/// Search is Add exercise's (`BarSearch`): a round button at the bar's trailing edge, always
/// there, whose field ++ turns into and which covers the title's small copy. Typed words narrow
/// the list, within the filters, to the workouts whose names hold them
/// (`WorkoutNamer.workouts(_:matching:)`), and end the matches in Create workout, the only row
/// when nothing matches, so there is no no-results view. A tap that leaves the list drops the
/// keyboard; the words hold and clear as the filters do.
///
/// A row swiped left shows the system's red Delete, and a row held opens the system's context
/// menu with Delete, red with a trash, the held row lifted on a rounded platter in the screen's
/// color, as a row in Add exercise is. Either asks first in a centered alert, "Delete <name>?",
/// the name as the row shows it; confirmed, the row leaves and the rows below close the gap,
/// and the screen stays on Workouts (`AppSession.delete(_:)`).
struct WorkoutsScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// A pushed workout's finishes, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    /// The order the rows are drawn in, taken only while the list is out of sight or as it
    /// shows, so a workout renamed from it moves to its new place unseen, not as it slides away.
    @State private var order: [Workout.ID] = []
    /// The list as a pushed workout left it, taken as the push covers the list and let go as the
    /// list shows again, a back swipe's start included: an edit to the workout, unseen here, no
    /// longer draws every row again (`AppSession.listed(heldWhilePushed:)`).
    @State private var held: [Workout]?
    @State private var scrollPosition = ScrollPosition()
    /// Whether the title has scrolled out of sight under the bar, for its small copy to show.
    @State private var isTitleUnderBar = false
    /// Whether the title has been reported in sight. The first report, as the screen first lays
    /// out, says the title is out of sight, and the next, 15 to 55 ms on, that it is in sight;
    /// taken, the first showed the small title at launch, fading as the next came.
    @State private var hasSeenTitle = false
    /// The workout Delete last asked about, kept as the alert goes, so its title keeps the name.
    @State private var deleting: Workout?
    @State private var isAskingToDelete = false
    /// Workouts whose delete is confirmed, left out of the list from the confirming tap, in its
    /// animation, before the store has taken the delete.
    @State private var leaving: Set<Workout.ID> = []
    /// What the list is narrowed by; it clears as the screen leaves for another place.
    @State private var chosenFilter = WorkoutFilter()
    /// The filter as chosen, less a piece of equipment deleted since: one no chip shows could
    /// never be turned off.
    private var filter: WorkoutFilter {
        chosenFilter.pruned(to: equipment)
    }

    private var equipment: EquipmentList {
        session.exercises.equipment
    }

    /// The words typed in search, as typed.
    @State private var query = ""
    private var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The filter's sheet showing, if any.
    @State private var choosing: WorkoutsSheet?
    /// End asked on the pushed workout in progress: its dialog shows from here, outside the
    /// stack, with that screen's finish and discard.
    @State private var pushedEnd: EndChoices?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Each workout summarized once per pass, for its row and the filter alike.
        let summaries = Dictionary(
            listed.compactMap { workout in workout.summary.map { (workout.id, $0) } },
            uniquingKeysWith: { first, _ in first },
        )
        let filtered = filter.filtered(shown, equipment: equipment) { summaries[$0.id] }
        let items = WorkoutsItem.items(filtered, filter: filter, isSearching: isSearching)
        // Every row shown sets the scale, a section's included.
        let fullBar = WorkoutSummary.fullBarMinutes(among: items.compactMap {
            $0.workout.flatMap { summaries[$0.id] }
        })
        let next = WorkoutNext(session, calendar: .current)
        return NavigationStack {
            ScrollView {
                // Not a lazy stack with a pinned header: once a filter left all it held above the
                // scroll's place, it guessed its height, thousands of points for a few rows', so
                // the scroll stayed past the last row, on a blank screen. The rows are all built
                // either way.
                VStack(alignment: .leading, spacing: 0) {
                    Text("Workouts")
                        .ppFixedTitleFont()
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, Spacing.md)
                        .padding(.bottom, Spacing.md)
                        .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                            if isVisible {
                                hasSeenTitle = true
                            }
                            guard hasSeenTitle else { return }
                            withAnimation(.fade) {
                                isTitleUnderBar = !isVisible
                            }
                        }
                    // Pinned under the bar once the title scrolls away, as Add exercise's: moved
                    // down by what has scrolled past, over the rows. "Also needs" headings are rows
                    // that scroll under it.
                    WorkoutsFilterBar(filter: announcedFilter, equipment: equipment) {
                        UIApplication.shared.dropKeyboard()
                        choosing = $0
                    }
                    .background(Color.pp(.background))
                    .visualEffect { bar, place in
                        bar.offset(y: max(0, -place.frame(in: .scrollView(axis: .vertical)).minY))
                    }
                    .zIndex(1)
                    // One ForEach for matches and sections alike, so a workout whose
                    // piece is added keeps its identity and moves up into the matches.
                    // With Reduce Motion a new filter is a new list, which crossfades
                    // rather than rows sliding to close up.
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(items) { item in
                            switch item {
                            case let .workout(workout):
                                row(
                                    workout,
                                    summary: summaries[workout.id],
                                    next: next,
                                    fullBar: fullBar,
                                )
                            case .create:
                                createRow
                            case let .needs(piece):
                                needsHeader(piece)
                            }
                        }
                    }
                    .crossfadesWithReduceMotion(on: filter)
                    FloatingButtonRoom()
                }
                // The scroll view takes its content's width, so with no row to stretch it the
                // title alone would set it.
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.sm)
                .padding(.bottom, Spacing.md)
            }
            .scrollPosition($scrollPosition)
            // With a filter on or a search typed, Create workout is there in its place.
            .emptyNote("No workouts", isEmpty: items.isEmpty && session.hasReadSaved)
            // One row open at a time, closed by a scroll or a tap anywhere else.
            .swipeActionsContainer()
            .background { Color.pp(.background).ignoresSafeArea() }
            .onAppear {
                held = nil
                takeOrder()
            }
            .onDisappear {
                let listed = session.listed
                order = listed.map(\.id)
                if session.screen.isPushed {
                    held = listed
                }
            }
            .navigationDestination(isPresented: isWorkoutPushed) {
                OpenWorkoutScreen(
                    session: session,
                    namer: namer,
                    finishBeats: $finishBeats,
                    pushedEnd: $pushedEnd,
                )
            }
            // The screen's name for the system; the search draws it in the bar.
            .navigationTitle("Workouts")
            .navigationBarTitleDisplayMode(.inline)
            // Where the workout screen's + sits on an empty workout.
            .floatingButton(
                Button("New workout", systemImage: "plus") {
                    UIApplication.shared.dropKeyboard()
                    Task { await session.startNew() }
                },
            )
            // The small title as the workout screen's: faded until the large one is under the
            // bar, and a tap on it scrolls to the top.
            .modifier(BarSearch(
                text: $query,
                title: "Workouts",
                isTitleShown: isTitleUnderBar,
                onTitleTap: {
                    withAnimation(.snappy) { scrollPosition.scrollTo(edge: .top) }
                },
                leading: MenuButton(session: session, drawsGlass: true),
            ))
            // The edge swipe opens the drawer with the field open, too.
            .onChange(of: session.isDrawerOpen) { _, isOpen in
                if isOpen {
                    UIApplication.shared.dropKeyboard()
                }
            }
            .sheet(item: $choosing) { sheet in
                WorkoutsFilterSheet(
                    sheet: sheet,
                    filter: announcedFilter,
                    equipment: equipment,
                ) { choosing = nil }
            }
        }
        // Outside the stack, as the picker's: centered, with the system's colors.
        .alert(
            "Delete \(deleting.map(namer.listedName(of:)) ?? "")?",
            isPresented: $isAskingToDelete,
            presenting: deleting,
        ) { workout in
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) { delete(workout.id) }
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        .task {
            await session.refreshRecent(weightUnit: weightUnit)
            takeOrder()
            await session.refreshLog()
        }
    }

    /// The filter, written through one place: animated, so rows leave, the rest close up, and
    /// the bars move to their new scale in one move, and telling VoiceOver how many workouts
    /// show, as it cannot glance at the list behind a sheet of chips. At the write, not from a
    /// change of the filter, which can be skipped.
    private var announcedFilter: Binding<WorkoutFilter> {
        Binding { filter } set: { changed in
            withAnimation(.filterChange(reduceMotion: reduceMotion)) { chosenFilter = changed }
            // Over the rows the bar counts, so a delete still leaving reads as gone.
            let count = shown.count { changed.passes($0.summary) }
            AccessibilityNotification.Announcement(WorkoutFilter.countText(count)).post()
        }
    }

    /// "Also needs" and a button, "+ Bench", that adds the piece to the Equipment filter, through
    /// the one animated, announced write the sheet's chips use.
    private func needsHeader(_ piece: Equipment) -> some View {
        NeedsHeader(
            needed: equipment.needed(piece) ?? "",
            addTitle: equipment.name(of: piece) ?? "",
        ) {
            announcedFilter.wrappedValue.equipment.insert(.piece(piece))
        }
        .padding(.horizontal, Spacing.md)
        .padding(.top, Spacing.lg)
        .padding(.bottom, Spacing.xs)
    }

    /// How far inside its row's end the system draws a swiped action. Log's History rows take it
    /// too, so their Delete lines up as these do.
    static let swipeInset = Spacing.sm

    private func askToDelete(_ workout: Workout) {
        deleting = workout
        isAskingToDelete = true
    }

    /// Takes the row out at once, the rows below closing the gap, then deletes the workout.
    private func delete(_ id: Workout.ID) {
        withAnimation(.snappy) {
            _ = leaving.insert(id)
        }
        Task {
            await session.delete(id)
            // Gone from the session's list once stored; back in the list if the delete failed,
            // or was refused as a switch was under way.
            withAnimation(.snappy) {
                _ = leaving.remove(id)
            }
        }
    }

    /// The stack's push: the session's pushed workout, which the back button and the back swipe
    /// pop.
    private var isWorkoutPushed: Binding<Bool> {
        Binding {
            session.screen == .pushedWorkout
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }
    }

    private var listed: [Workout] {
        session.listed(heldWhilePushed: held)
    }

    /// The workouts the typed words leave, before the filters.
    private var shown: [Workout] {
        let kept = listed.held(in: order).filter { !leaving.contains($0.id) }
        return namer.workouts(kept, matching: query)
    }

    private func takeOrder() {
        order = session.listed.map(\.id)
    }

    private var weightUnit: WeightUnit {
        WeightUnit(region: locale)
    }
}

#Preview {
    WorkoutsScreen(
        session: AppSession(
            workout: Workout(name: "Upper body"),
            store: nil,
            namer: .muscleGroupsOnly,
        ),
        namer: .muscleGroupsOnly,
        finishBeats: .constant(FinishBeats()),
    )
}

extension WorkoutsScreen {
    /// "Create workout", while any filter is on or a search is typed, after the matches and before
    /// "Also needs", as Add exercise places its Create row: a new blank workout, whose Add exercise
    /// rises by itself on the list's Muscle and Equipment filters, which the gray line names as Add
    /// exercise's Create row names its own. Length and the typed words carry nothing, so alone
    /// they give no line.
    private var createRow: some View {
        Button {
            UIApplication.shared.dropKeyboard()
            Task { await session.startNew(from: filter) }
        } label: {
            CreateLabel(title: "Create workout", detail: filter.carried.carriedLine(equipment))
                .listRowRoom()
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("workouts.create")
    }

    /// A workout's row: its name and shape, and once a routine is set, when it is next.
    private func row(
        _ workout: Workout,
        summary: WorkoutSummary?,
        next: WorkoutNext,
        fullBar: Int,
    ) -> some View {
        let line = next.line(of: workout.id)
        return Button {
            UIApplication.shared.dropKeyboard()
            Task { await session.open(workout.id, weightUnit: weightUnit) }
        } label: {
            WorkoutRow(
                namer.listedName(of: workout),
                shape: summary.map {
                    WorkoutRow.Shape($0, fill: $0.fill(of: fullBar), equipment: equipment)
                },
                next: line?.next,
            )
            .padding(.leading, Spacing.md)
            .padding(.trailing, Spacing.md - Self.swipeInset)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(namer.listedName(of: workout))
        .accessibilityValue(
            [line?.spoken, summary?.spoken(equipment)].compactMap(\.self)
                .joined(separator: ", "),
        )
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("workouts.row")
        // The system draws a swiped action inset from its row's end, so the row it swipes
        // ends that far short of the screen's edge, and Delete ends in line with the line
        // under the row and with the bar's +.
        .rowSwipe("Delete", value: workout, action: askToDelete)
        .padding(.trailing, Self.swipeInset)
        // Its platter behind the swiped row, so it never covers Delete.
        .workoutRowHold { askToDelete(workout) }
    }
}
