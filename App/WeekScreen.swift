import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Routine, the drawer's place between Workouts and Log: the days you train and the workouts
/// in the order they come up (`WeekPlan`). Under the large title, `daysGap` below it, the days
/// on the page's ground, then `daysGap` again to the Workouts card, and under it the order's
/// card, with no headings; VoiceOver hears "Days" as a header before the days, and each card's
/// name, "Workouts", "Order" (`Card`). The days: seven round toggles in the phone's week, its
/// first day first as Log's calendar, today ringed in green outside its circle, each tap the
/// system switch's light impact, the first and last circles on the cards' outer edges. Then the
/// workouts, one
/// row a workout (`OrderRow`), the one next on top (`WeekPlan.rows(finishes:now:calendar:)`):
/// with Shuffle off, the loop's order from it, around, the one done last at the bottom; a row
/// dragged to the top is next until a workout is finished, and a drop that leaves the top alone
/// keeps it next, so no row moves once dropped; with Shuffle on, each by when it next comes up,
/// one done today at the bottom reading "Done today" (`WorkoutNext`). Turning Shuffle on
/// shuffles the rows onto a fresh draw, and off moves them back to the loop's order (`choose(_:)`).
/// The page doesn't scroll: the Workouts card is as tall as its rows need, up to what leaves the
/// order's card at the screen's foot (`CappedStack`), and its rows scroll inside it, a soft
/// shadow at an edge they run on past, bouncing only while they overflow (`listCard`). At the
/// largest text sizes, where that would leave under one and a half rows, the card takes all its
/// rows and the page scrolls instead, its title then going small into the bar, as on Workouts.
/// "Add workout" is last in the card, fixed outside the rows' scroll under a line edge to edge
/// across the card, which the rows' own inset lines are not, and none with no workout, its + in
/// the grips' place and its
/// words lined up with the names. A row: a grip at the card's content edge, then the workout as a
/// Workouts row draws it, its name on one line, its bars scaled to the longest workout in the
/// order. With a day chosen, each row's last line says when it comes up (`WorkoutNext`): the
/// one up "Today" in green, missed or not, the rest the day in gray ("Thursday", "Next
/// Wednesday", "Wednesday, Dec 16", as `UpNext.dayWords` words it); VoiceOver hears "Up next,
/// since Tuesday" or "Up Thursday". A day's tap changes the
/// lines on `.quickChange`, the circle's own pace; the first day chosen or the last cleared
/// opens or closes the lines' room as they fade, on the same. A row tapped
/// pushes its workout on the workout screen, back returning here, as a Workouts row does there.
/// While Shuffle is on, the order does nothing, so the grips go, their room closing, and a hold
/// moves nothing; otherwise a row held anywhere lifts and drags to a new place as an exercise
/// does on the workout screen (`ReorderStack`), and lets go without opening; VoiceOver reads it as
/// a button that opens the
/// workout and moves it with Move up and Move down; swiped left it shows a gray Remove, as the
/// workout stays in Workouts: tapped, the row fades out quickly and the rows below close the gap
/// on `.snappy`, as a Workouts row's delete does. "Add workout", always there, opens its sheet
/// (`AddWorkoutSheet`), the saved workouts not in the order: a tap adds one to the end and closes
/// the sheet, with a light impact at the tap, and its row enters plainly
/// (`enterArriving(added:waitingFor:landsWithImpact:)`): it takes its place unseen as the sheet
/// starts down, the list scrolls the least that shows that place if it is out of sight, above
/// the going sheet, then, once the scroll has landed and the sheet has uncovered its place, its
/// place opens as it fades in, in one move on `.scroll`, the whole row ending in sight
/// (`ReorderStack`'s `arriving`). Its "Create workout" adds a new workout to the end and pushes
/// it to be built (`startNewInWeek()`); built and brought back, its row enters the same way
/// once the pop has slid Routine in, the light impact as it lands. Under it, the order: the
/// system's switch, "Shuffle" (`WeekPlan.Ordering`),
/// off until turned on (`OrderingSwitch`).
struct WeekScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// A pushed workout's finishes, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    @State var isAdding = false
    /// Add workout's height: medium as it opens, full once search or a filter is tapped.
    @State var addDetent: PresentationDetent = .medium
    /// The workout added whose row waits to enter.
    @State var arriving: Workout.ID?
    /// Whether an added row is entering, which holds its place in sight as it opens.
    @State var isEntering = false
    /// Where the arriving row's place is, laid out unseen, in the list and on the page.
    @State var arrivalPlace: ArrivalPlace?
    /// Whether the list waits to scroll to the arriving row's place, once it is laid out.
    @State var isArrivalScrollDue = false
    /// When that scroll lands, the entry waiting for it.
    @State var arrivalScrollLands: ContinuousClock.Instant?
    /// Counts an added row's light impacts: at the tap in Add workout, and as a created
    /// workout's row lands.
    @State var landings = 0
    /// The list's scroll, inside the Workouts card, and how far it reaches.
    @State var scrollPosition = ScrollPosition()
    @State var listExtent: ScrollExtent?
    /// The page's scroll, which moves only where its parts can't fit, and how far it reaches.
    @State var pagePosition = ScrollPosition()
    @State var pageExtent: ScrollExtent?
    /// A row's height, measured: the list is never capped shorter than one and a half of it.
    @State var rowHeight: CGFloat = 0
    @State var addRowHeight: CGFloat = 0
    /// The last row's height, for the words past the list's end to take.
    @State var lastRowHeight: CGFloat = 0
    /// Which words show past each end of the list, picked as a pull past it starts.
    @State var pullWords = PullWords()
    /// Whether the title has scrolled out of sight under the bar, for its small copy to show,
    /// as on Workouts.
    @State private var isTitleUnderBar = false
    /// Whether the title has been reported in sight: the first report, as the screen lays out,
    /// says it is not (`WorkoutsScreen.hasSeenTitle`).
    @State private var hasSeenTitle = false
    /// End asked on the pushed workout in progress: its dialog shows from here, outside the
    /// stack, as on Workouts.
    @State private var pushedEnd: EndChoices?
    /// The list as a pushed workout left it, while it covers Routine, as on Workouts
    /// (`WorkoutsScreen.held`).
    @State private var held: [Workout]?
    /// Counts Shuffle's turns, so each one's end puts the cards down only if no turn came after.
    @State var rearranges = 0
    /// Where Shuffle's turn is, while one plays (`choose(_:)`).
    @State var shuffleTurn: ShuffleTurn?
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    /// The room above the day toggles, from the title, and below them, to the first card.
    static let daysGap = Spacing.lg

    var body: some View {
        let byID = Dictionary(
            session.listed(heldWhilePushed: held).map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        let outlook = session.weekOutlook()
        let ordered = outlook.rows.compactMap { byID[$0] }
        let ids = ordered.map(\.id)
        let places = Dictionary(ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { $1 })
        let isMovable = shuffleTurn == nil && session.weekPlan.ordering == .loop
        let next = WorkoutNext(outlook, of: session, calendar: calendar)
        let summaries = Dictionary(
            ordered.compactMap { workout in workout.summary.map { (workout.id, $0) } },
            uniquingKeysWith: { first, _ in first },
        )
        // As on Workouts: the longest row shown sets the bars' scale.
        // A row waiting to enter sets it only as it enters, so the bars take their new scale in
        // the entry's transaction, not in a jump as the sheet goes.
        let fullBar = WorkoutSummary.fullBarMinutes(among: ids.compactMap {
            $0 == arriving ? nil : summaries[$0]
        })
        let lastShown = ids.last { $0 != arriving }
        return NavigationStack {
            // The room the page shows, read in the same layout pass that caps the list to it:
            // read back from the scroll view's geometry, it laid the list out twice a frame.
            GeometryReader { page in
                ScrollView {
                    CappedStack(height: page.size.height, minimum: listMinimum) {
                        Text("Routine")
                            .ppFixedTitleFont()
                            .foregroundStyle(.pp(.textPrimary))
                            .accessibilityAddTraits(.isHeader)
                            .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                                if isVisible {
                                    hasSeenTitle = true
                                }
                                guard hasSeenTitle else { return }
                                withAnimation(.fade) {
                                    isTitleUnderBar = !isVisible
                                }
                            }
                        SpokenHeader("Days")
                            .padding(.top, Self.daysGap)
                        DayToggles(
                            days: DayToggles.week(in: calendar),
                            chosen: session.weekPlan.trainingDays,
                            today: calendar.component(.weekday, from: session.now()),
                        ) { day in
                            // The rows' day lines change, and their room opens or closes, as
                            // quickly as the circle fills.
                            withAnimation(reduceMotion ? nil : .quickChange) {
                                session.toggleTrainingDay(day)
                            }
                        }
                        .padding(.bottom, Self.daysGap)
                        listCard(hasRows: lastShown != nil) {
                            // With Reduce Motion, a new order from the switch crossfades in its
                            // place: the stacks overlap as one goes and the other comes.
                            ZStack {
                                ReorderStack(
                                    ordered,
                                    isMovable: isMovable,
                                    isRearranging: isRearranging,
                                    arriving: arriving,
                                    onMove: reorder,
                                    row: { workout in
                                        let place = places[workout.id] ?? 0
                                        let line = next.line(of: workout.id)
                                        let summary = summaries[workout.id]
                                        actions(
                                            on: OrderRow(
                                                place: place + 1,
                                                title: namer.listedName(of: workout),
                                                isMovable: isMovable,
                                                next: line?.next,
                                                spokenNext: line?.spoken,
                                                shape: summary.map {
                                                    WorkoutRow.Shape(
                                                        $0,
                                                        fill: $0.fill(of: fullBar),
                                                        equipment: session.exercises.equipment,
                                                    )
                                                },
                                                spokenShape: summary?
                                                    .spoken(session.exercises.equipment) ?? "",
                                                // The last row's line is Add workout's, fixed.
                                                hasLine: workout.id != lastShown,
                                            ),
                                            of: workout.id,
                                            at: place,
                                            in: isMovable ? ids : [],
                                        )
                                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                                            if place == 0 {
                                                rowHeight = $0
                                            }
                                            if workout.id == lastShown {
                                                lastRowHeight = $0
                                            }
                                        }
                                        .onGeometryChange(for: ArrivalPlace?.self) { proxy in
                                            workout.id == arriving ? ArrivalPlace(
                                                of: workout.id,
                                                proxy,
                                            ) : nil
                                        } action: { place in
                                            if let place {
                                                arrivalPlace = place
                                                scrollToArrivalIfDue()
                                            }
                                        }
                                    },
                                )
                                .id(reduceMotion ? session.weekPlan.ordering : .loop)
                                .transition(.opacity)
                            }
                        }
                        .capped()
                        orderingSwitch
                            .padding(.top, Spacing.lg)
                        Color.clear.frame(height: Spacing.xl)
                    }
                    .padding(.horizontal, Spacing.md)
                    // The first day chosen or the last cleared, however it comes, brings each row's
                    // day line or takes it away: its room opens or closes as it fades.
                    .animation(
                        reduceMotion ? nil : .quickChange,
                        value: session.weekPlan.trainingDays.isEmpty,
                    )
                    .coordinateSpace(.named(Self.pageSpace))
                }
                // The page scrolls only where its parts can't fit, at the largest text sizes.
                .scrollBounceBehavior(.basedOnSize)
                .scrollPosition($pagePosition)
                .railAutoscroll($pagePosition)
                .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) {
                    pageExtent = $1
                    keepArrivalInView(on: $1, in: \.onPage, with: $pagePosition)
                }
            }
            // One row open at a time, closed by a scroll or a tap anywhere else.
            .swipeActionsContainer()
            .background { Color.pp(.background).ignoresSafeArea() }
            // Once a pop has slid Routine back in, a created workout's row enters.
            .onScreenArrival {
                enterArriving(added: .now, waitingFor: .zero)
            }
            .onAppear { held = nil }
            .onDisappear {
                if session.screen.isPushed {
                    held = session.listed
                }
            }
            .navigationDestination(isPresented: isWorkoutPushed) {
                // Each workout opened gives a fresh screen: scroll, sheets, and title.
                WorkoutScreen(
                    session: session,
                    namer: namer,
                    finishBeats: $finishBeats,
                    pushedEnd: $pushedEnd,
                )
                .id(session.opened.id)
            }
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
                    workouts: session.listed.filter { !session.weekPlan.order.contains($0.id) },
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
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        .task {
            await session.refreshRecent(weightUnit: WeightUnit(region: locale))
            await session.refreshLog()
        }
    }

    private var orderingSwitch: some View {
        OrderingSwitch(chosen: Binding(
            get: { switchShows ?? session.weekPlan.ordering },
            set: { choose($0) },
        ))
    }

    /// A workout's `row` with its tap, VoiceOver's moves through `movable`, the order's ids
    /// (none while Shuffle is on), and its gray Remove, outermost, as the workout screen's swipe
    /// is, so the stack's hold goes outside it. The tap sits inside the swipe and the hold, as an
    /// exercise row's does: the hold's UIKit press, once it begins, cancels the tap, and a swipe
    /// is a drag, which a tap never takes.
    private func actions(
        on row: OrderRow,
        of id: Workout.ID,
        at place: Int,
        in movable: [Workout.ID],
    ) -> some View {
        row
            .onTapGesture { open(id) }
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("week.row")
            // None where it would do nothing: at an end, with one row, or while Shuffle is on.
            .accessibilityActions {
                if !movable.isEmpty, place > 0 {
                    Button("Move up") { reorder(movable.moving(place, to: place - 1)) }
                }
                if place + 1 < movable.count {
                    Button("Move down") { reorder(movable.moving(place, to: place + 1)) }
                }
            }
            // The system draws a swiped action `WorkoutsScreen.swipeInset` from the end of the
            // view it swipes: that view reaches past the row's content into the card's inset,
            // so Remove sits as far from the content as the content sits from the card's edge
            // at rest, and ends in line with the row's line, as Workouts' Delete does. The row
            // is laid out, and held, at its content's width.
            .padding(.trailing, Self.swipeRoom)
            .rowSwipe("Remove", value: id, tint: .pp(.rail)) { id in
                withAnimation(.snappy) { session.removeFromWeek(id) }
            }
            .padding(.trailing, -Self.swipeRoom)
    }

    /// How far a row's swipe reaches past its content into the card's inset.
    private static let swipeRoom = Spacing.md - WorkoutsScreen.swipeInset
}

extension WeekScreen {
    private func open(_ id: Workout.ID) {
        Task { await session.open(id, weightUnit: WeightUnit(region: locale), from: .week) }
    }
}

extension Array {
    /// The array with the element at `from` moved to `to`.
    fileprivate func moving(_ from: Index, to: Index) -> Self {
        var moved = self
        moved.insert(moved.remove(at: from), at: to)
        return moved
    }
}

#Preview {
    WeekScreen(
        session: AppSession(
            workout: Workout(name: "Upper body"),
            store: nil,
            namer: .muscleGroupsOnly,
        ),
        namer: .muscleGroupsOnly,
        finishBeats: .constant(FinishBeats()),
    )
}
