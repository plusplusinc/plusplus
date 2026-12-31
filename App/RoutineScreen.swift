import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Routine, the drawer's place between Workouts and Log: what you train and when (`Routine`).
/// Under the large title, a card for each subroutine (`RoutineCard`): its days and times, its
/// workouts in the order they come up, "Add workout", and Shuffle. The page scrolls, each card as
/// tall as its rows, and the title goes small into the bar, as on Workouts. It bounces whether or
/// not the cards fill it, so pulled past its end it always shows a few words there (`PullWords`).
///
/// The cards go by time of day (`Routine.cards`), one moving as its time does. A card's times open
/// theirs to set (`TimeSheet`), and the bar's trailing button what holds for every card
/// (`RoutineSheet`). "Add subroutine", under them, puts in a card with no days and no workouts
/// (`addSubroutine()`). A card's menu renames it or, while there is another, deletes it, each
/// asking first (`subroutineAlerts(_:session:onDelete:)`, `deleteSubroutine(_:)`).
///
/// "Add workout" opens its own (`AddWorkoutSheet`), the saved workouts not in the card's order: a
/// tap adds one to the end and closes the sheet, with a light impact at the tap, and its row
/// enters plainly (`enterArriving(added:waitingFor:landsWithImpact:)`): it takes its place unseen
/// as the sheet starts down, the page scrolls the least that shows that place if it is out of
/// sight, above the going sheet, then, once the scroll has landed and the sheet has uncovered its
/// place, its place opens as it fades in, in one move on `.scroll`, the whole row ending in sight
/// (`ReorderStack`'s `arriving`). Its "Create workout" adds a new workout to the end and pushes it
/// to be built (`startNewInRoutine(named:in:)`); built and brought back, its row enters the same
/// way once the pop has slid Routine in, the light impact as it lands.
struct RoutineScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// A pushed workout's finishes, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    enum Sheet: Hashable, Identifiable {
        case addWorkout(Subroutine.ID)
        case time(Subroutine.ID)
        case routine

        var id: Self {
            self
        }
    }

    @State var sheet: Sheet?
    /// What a card's menu asked, for its alert.
    @State private var question = SubroutineQuestion()
    /// Add workout's height: medium as it opens, full once search or a filter is tapped.
    @State private var addDetent: PresentationDetent = .medium
    /// An added row's way in, from taking its place unseen to having entered
    /// (`enterArriving(added:waitingFor:landsWithImpact:)`), by its place on the page.
    @State var arrival = RowArrival<RowID, ClosedRange<CGFloat>>()
    /// An added subroutine's card's, the same (`addSubroutine()`).
    @State var cardArrival = RowArrival<Subroutine.ID, ClosedRange<CGFloat>>()
    /// Counts an added row's light impacts: at the tap in Add workout, and as a created
    /// workout's row lands.
    @State var landings = 0
    /// The page's scroll, and how far it reaches.
    @State var pagePosition = ScrollPosition()
    @State var pageExtent: ScrollExtent?
    /// The words past the page's end, picked as a pull past it starts.
    @State private var pullWords = PullWords()
    /// Whether the title has scrolled out of sight under the bar, for its small copy to show,
    /// as on Workouts.
    @State private var isTitleUnderBar = false
    /// End asked on the pushed workout in progress: its dialog shows from here, outside the
    /// stack, as on Workouts.
    @State private var pushedEnd: EndChoices?
    /// The list as a pushed workout left it, while it covers Routine (`pushes(_:as:holding:)`).
    @State private var held: [Workout]?
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    var body: some View {
        NavigationStack {
            GeometryReader { page in
                ScrollView {
                    cards
                        .padding(.horizontal, Spacing.md)
                        .padding(.bottom, Spacing.xl)
                        // At least the screen's height, so the words past its end are off it.
                        .frame(minHeight: page.size.height, alignment: .top)
                        .pastEnd(words: pullWords.shown, below: page.safeAreaInsets.bottom)
                        .coordinateSpace(.named(Self.pageSpace))
                }
                .scrollBounceBehavior(.always)
                .scrollPosition($pagePosition)
                .railAutoscroll($pagePosition)
                .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) {
                    pageExtent = $1
                    keepArrivalInView(on: $1)
                }
                .onScrollGeometryChange(for: Bool.self) {
                    ScrollExtent($0).isPulledPastEnd
                } action: { _, isPulled in
                    let isShuffled = session.routine.subroutines
                        .contains { $0.inEffect == .shuffle }
                    pullWords.pull(
                        isPulled: isPulled,
                        among: PullWords.words(isShuffled: isShuffled),
                    )
                }
                .onScrollPhaseChange { pullWords.isTouched = $1 == .interacting }
                .headerGround()
            }
            // One row open at a time, closed by a scroll or a tap anywhere else.
            .swipeActionsContainer()
            .background { Color.pp(.background).ignoresSafeArea() }
            .sensoryFeedback(.rowPlaced, trigger: landings)
            // Once a pop has slid Routine back in, a created workout's row enters.
            .onScreenArrival {
                enterArriving(added: .now, waitingFor: .zero)
            }
            .pushes(
                OpenWorkoutScreen(
                    session: session,
                    namer: namer,
                    finishBeats: $finishBeats,
                    pushedEnd: $pushedEnd,
                ),
                as: .routineWorkout,
                holding: $held,
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // As Workouts': always there, faded, and a tap scrolls to the top.
                ToolbarItem(placement: .title) {
                    Button {
                        withAnimation(.snappy) { pagePosition.scrollTo(edge: .top) }
                    } label: {
                        Text("Routine")
                            .font(.ppBarTitle)
                            .foregroundStyle(.pp(.textPrimary))
                            .lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Scrolls to the top.")
                    .hiddenBehindDrawer()
                    .opacity(isTitleUnderBar ? 1 : 0)
                    .allowsHitTesting(isTitleUnderBar)
                    .accessibilityShown(isTitleUnderBar)
                }
                ToolbarItem(placement: .topBarLeading) {
                    MenuButton(session: session)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reminder and calendar", systemImage: "slider.horizontal.3") {
                        sheet = .routine
                    }
                    .hiddenBehindDrawer()
                    .accessibilityIdentifier("routine.settings")
                }
            }
            .sheet(item: $sheet, content: content)
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        // Outside the stack, as the delete alert of Workouts is.
        .subroutineAlerts($question, session: session, onDelete: deleteSubroutine)
        // Routine left, which a push over it isn't: a created workout's row still waits then.
        .onDisappear {
            arrival.stop()
            cardArrival.stop()
        }
        .task {
            await session.refreshRecent(weightUnit: weightUnit)
            await session.refreshLog()
        }
    }

    @ViewBuilder
    private func content(of sheet: Sheet) -> some View {
        switch sheet {
        case let .addWorkout(id):
            let order = session.routine[id]?.order ?? []
            AddWorkoutSheet(
                workouts: session.listed.filter { !order.contains($0.id) },
                namer: namer,
                equipment: session.exercises.equipment,
                onAdd: { add($0, to: id) },
                onCreate: { create(named: $0, in: id) },
                onDelete: { await session.delete($0) },
                onExpand: { addDetent = .large },
            )
            // A fixed set, as Add exercise's.
            .presentationDetents([.medium, .large], selection: $addDetent)
            .sheetGround(filled: false)
        case let .time(id):
            TimeSheet(session: session, id: id)
        case .routine:
            RoutineSheet(session: session)
        }
    }

    /// The title over a card for each subroutine, and Add subroutine under them.
    private var cards: some View {
        let workouts = Dictionary(
            session.listed(heldWhilePushed: held).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        return VStack(alignment: .leading, spacing: 0) {
            Text("Routine")
                .ppFixedTitleFont()
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
                .fadesUnderBar()
                .marksTitle(underBar: $isTitleUnderBar)
                .padding(.bottom, Spacing.md)
            ForEach(session.routine.cards) { subroutine in
                card(of: subroutine, workouts: workouts)
            }
            AddSubroutineButton(add: addSubroutine)
                .accessibilityIdentifier("routine.addSubroutine")
        }
    }

    /// The card with the room under it, which comes and goes with it.
    private func card(
        of subroutine: Subroutine,
        workouts: [Workout.ID: Workout],
    ) -> some View {
        let id = subroutine.id
        let name = session.routine.name(of: id)
        let isArriving = id == cardArrival.arriving
        return RoutineCard(
            session: session,
            namer: namer,
            subroutine: subroutine,
            name: name,
            workouts: workouts,
            arrival: arrival,
            scrollToArrival: scrollToArrival,
            addWorkout: {
                addDetent = .medium
                sheet = .addWorkout(id)
            },
            setTime: { sheet = .time(id) },
            rename: { question.rename(id, named: name) },
            delete: session.routine.subroutines.count > 1
                ? { question.delete(id, named: name) } : nil,
        )
        .onGeometryChange(for: ClosedRange<CGFloat>?.self) {
            guard isArriving else { return nil }
            // With the gap over it, or its top edge ends under the bar.
            let room = $0.frame(in: .named(Self.pageSpace))
            return room.minY - Spacing.md ... room.maxY
        } action: { place in
            if let place {
                cardArrival.measured(place, of: id, scroll: scrollToArrival)
            }
        }
        .padding(.bottom, Spacing.sm + Spacing.xs)
        .arrivesAsCard(isArriving: isArriving)
        .transition(.asymmetric(
            insertion: .identity,
            removal: reduceMotion ? .fade : AnyTransition(.cutAway),
        ))
    }
}

#Preview {
    RoutineScreen(
        session: AppSession(
            workout: Workout(name: "Upper body"),
            store: nil,
            namer: .muscleGroupsOnly,
        ),
        namer: .muscleGroupsOnly,
        finishBeats: .constant(FinishBeats()),
    )
}
