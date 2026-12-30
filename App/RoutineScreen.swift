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
/// A card's name and its times open their sheet (`TimeSheet`). "Add workout" opens its own
/// (`AddWorkoutSheet`), the saved workouts not in the order: a tap adds one to the end and closes
/// the sheet, with a light impact at the tap, and its row enters plainly
/// (`enterArriving(added:waitingFor:landsWithImpact:)`): it takes its place unseen as the sheet
/// starts down, the page scrolls the least that shows that place if it is out of sight, above
/// the going sheet, then, once the scroll has landed and the sheet has uncovered its place, its
/// place opens as it fades in, in one move on `.scroll`, the whole row ending in sight
/// (`ReorderStack`'s `arriving`). Its "Create workout" adds a new workout to the end and pushes
/// it to be built (`startNewInRoutine(named:in:)`); built and brought back, its row enters the same
/// way
/// once the pop has slid Routine in, the light impact as it lands.
struct RoutineScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// A pushed workout's finishes, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    @State var isAdding = false
    /// Add workout's height: medium as it opens, full once search or a filter is tapped.
    @State var addDetent: PresentationDetent = .medium
    /// An added row's way in, from taking its place unseen to having entered
    /// (`enterArriving(added:waitingFor:landsWithImpact:)`), by its place on the page.
    @State var arrival = RowArrival<Workout.ID, ClosedRange<CGFloat>>()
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
    @State private var isSettingTime = false
    @Environment(\.weightUnit) private var weightUnit
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    /// The routine's one subroutine, which the sheets are about.
    var subroutine: Subroutine {
        session.routine.first
    }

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
            }
            .sheet(isPresented: $isAdding) {
                AddWorkoutSheet(
                    workouts: session.listed.filter { !subroutine.order.contains($0.id) },
                    namer: namer,
                    equipment: session.exercises.equipment,
                    onAdd: add,
                    onCreate: create,
                    onDelete: { await session.delete($0) },
                    onExpand: { addDetent = .large },
                )
                // A fixed set, as Add exercise's.
                .presentationDetents([.medium, .large], selection: $addDetent)
                .sheetGround(filled: false)
            }
            .sheet(isPresented: $isSettingTime) { TimeSheet(session: session) }
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        // Routine left, which a push over it isn't: a created workout's row still waits then.
        .onDisappear { arrival.stop() }
        .task {
            await session.refreshRecent(weightUnit: weightUnit)
            await session.refreshLog()
        }
    }

    /// The title over a card for each subroutine.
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
            ForEach(session.routine.subroutines) { subroutine in
                RoutineCard(
                    session: session,
                    namer: namer,
                    subroutine: subroutine,
                    workouts: workouts,
                    arrival: arrival,
                    scrollToArrival: scrollToArrival,
                    addWorkout: {
                        addDetent = .medium
                        isAdding = true
                    },
                    setTime: { isSettingTime = true },
                )
            }
        }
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
