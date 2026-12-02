import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Routine, the drawer's place between Workouts and Log: the days you train and the workouts
/// in the order they come up (`WeekPlan`). Under the large title, `daysGap` below it, the days
/// on the page's ground, then `daysGap` again to two cards `Spacing.md` apart, with no
/// headings; VoiceOver hears "Days" as a header before the days, and each card's name,
/// "Workouts", "Order" (`Card`). The days: seven round toggles in the phone's week, its first
/// day first as Log's calendar, today ringed in green outside its circle, each tap a selection
/// tick, the first and last circles on the cards' outer edges. Then the workouts, one row a
/// workout
/// (`OrderRow`), and "Add workout" last in it, its + in the grips' place and its words lined up
/// with the names: a grip at the card's content edge, the name, under it the length and the
/// exercises, stretches left out unless they are most of them (`namedOnLine`), and a chevron at
/// the trailing content edge. The
/// next one's line leads with green words while it is up ("Up today", "Up next"; VoiceOver
/// hears "Up next, since Tuesday"), gray before ("Up Thursday"). A row tapped pushes its
/// workout on the workout screen, back returning here, as a Workouts row does there. A row held
/// anywhere lifts and drags to a new place as an exercise does on the workout screen
/// (`ReorderStack`), and lets go without opening; VoiceOver reads it as a button that opens the
/// workout and moves it with Move up and Move down; swiped left it shows a gray Remove, as the
/// workout stays in Workouts. "Add workout", always there, opens a sheet: "Create workout" first,
/// which adds a new workout to the end and pushes it to be built (`startNewInWeek()`), then the
/// saved workouts not in the order, a tap adding one to the end. Under it, the order: the
/// system's segmented control, "Loop" or "Shuffle" (`WeekPlan.Ordering`), Loop until Shuffle is
/// chosen, and under it the chosen one's line, "Repeats the workouts in order" or "Picks the
/// next workout automatically". Under it,
/// `Spacing.lg` below, on the page's ground, "Preview" (`PageCaption`) on the cards' content
/// line, and under it the chosen option's schedule on the system's wheel (`ScheduleWheel`): a
/// row a day you train from today on for a year (`WeekPlan.schedule`), "Tue 1", then the
/// workout, resting on the first. Choosing the other option, a day, the order, or a finish
/// changes what the rows say at once, where the wheel rests. With no days chosen or no workouts
/// there is no schedule, and neither caption nor wheel.
struct WeekScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer
    /// A pushed workout's finishes, whose impacts play above this screen.
    @Binding var finishBeats: FinishBeats

    @State private var isAdding = false
    @State private var scrollPosition = ScrollPosition()
    /// Whether the title has scrolled out of sight under the bar, for its small copy to show,
    /// as on Workouts.
    @State private var isTitleUnderBar = false
    /// Whether the title has been reported in sight: the first report, as the screen lays out,
    /// says it is not (`WorkoutsScreen.hasSeenTitle`).
    @State private var hasSeenTitle = false
    /// End asked on the pushed workout in progress: its dialog shows from here, outside the
    /// stack, as on Workouts.
    @State private var pushedEnd: EndChoices?
    @Environment(\.locale) private var locale

    /// The room above the day toggles, from the title, and below them, to the first card.
    static let daysGap = Spacing.lg

    var body: some View {
        let byID = Dictionary(
            session.recent.map { ($0.id, $0) },
            uniquingKeysWith: { first, _ in first },
        )
        let ordered = session.weekPlan.order.compactMap { byID[$0] }
        let upNext = session.upNext
        let addable = session.recent.filter { !session.weekPlan.order.contains($0.id) }
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Routine")
                        .ppFixedTitleFont()
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                        .onScrollVisibilityChange(threshold: 0.01) { isVisible in
                            if isVisible {
                                hasSeenTitle = true
                            }
                            guard hasSeenTitle else { return }
                            withAnimation(.easeOut(duration: WorkoutScreen.barFade)) {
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
                        var plan = session.weekPlan
                        if plan.trainingDays.contains(day) {
                            plan.trainingDays.remove(day)
                        } else {
                            plan.trainingDays.insert(day)
                        }
                        session.setWeekPlan(plan)
                    }
                    .padding(.bottom, Self.daysGap)
                    Card("Workouts") {
                        ReorderStack(ordered, onMove: reorder, row: { workout in
                            orderRow(workout, in: ordered, upNext: upNext)
                        })
                        addRow
                    }
                    orderingSwitch
                        .padding(.top, Spacing.lg)
                    let done = scheduleDone()
                    let coming = schedule(byID: byID)
                    if !coming.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.sm) {
                            PageCaption("Preview")
                                .padding(.horizontal, Spacing.md)
                            ScheduleWheel(done + coming, resting: done.count).equatable()
                        }
                        .padding(.top, Spacing.lg)
                    }
                    Color.clear.frame(height: Spacing.xl)
                }
                .padding(.horizontal, Spacing.md)
            }
            .scrollPosition($scrollPosition)
            .railAutoscroll($scrollPosition)
            // One row open at a time, closed by a scroll or a tap anywhere else.
            .swipeActionsContainer()
            .background { Color.pp(.background).ignoresSafeArea() }
            .accessibilityHidden(session.isDrawerOpen)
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
                        withAnimation(.snappy) { scrollPosition.scrollTo(edge: .top) }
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
                AddToWeekSheet(
                    workouts: addable.map { ($0.id, namer.listedName(of: $0)) },
                    create: {
                        isAdding = false
                        Task { await session.startNewInWeek() }
                    },
                    add: {
                        var plan = session.weekPlan
                        plan.add($0)
                        session.setWeekPlan(plan)
                        isAdding = false
                    },
                )
            }
        }
        .endWorkoutDialog(choosing: $pushedEnd, session: session)
        .task {
            await session.refreshRecent(weightUnit: WeightUnit(region: locale))
            await session.refreshLog()
        }
    }

    /// The schedule under the chosen ordering, as the wheel's rows.
    private func schedule(byID: [Workout.ID: Workout]) -> [ScheduleWheel.Row] {
        let now = session.now()
        return session.schedule().compactMap { coming in
            byID[coming.workoutID].map {
                row(
                    on: coming.day,
                    workout: namer.listedName(of: $0),
                    kind: calendar.isDate(coming.day, inSameDayAs: now) ? .today : .coming,
                )
            }
        }
    }

    /// The last three workouts finished, from the log whichever ordering is chosen, oldest
    /// first: the wheel's rows above today.
    private func scheduleDone() -> [ScheduleWheel.Row] {
        (session.log?.latest(Self.doneShown) ?? []).map {
            row(on: $0.startedAt, workout: LogScreen.name(of: $0), kind: .done)
        }
    }

    private func row(on day: Date, workout: String, kind: ScheduleWheel.Row.Kind)
        -> ScheduleWheel.Row
    {
        let words = ScheduleDay(day, calendar: calendar, locale: locale)
        return ScheduleWheel.Row(
            weekday: words.weekday,
            monthDay: words.monthDay,
            spokenDate: words.spoken,
            workout: workout,
            kind: kind,
        )
    }

    /// How many finished workouts the schedule shows above today.
    private static let doneShown = 3

    private var orderingSwitch: some View {
        OrderingSwitch(chosen: Binding(
            get: { session.weekPlan.ordering },
            set: { session.chooseOrdering($0) },
        ))
    }

    /// A workout's row: its place, name, and line, its tap, VoiceOver's moves, and its gray
    /// Remove, outermost, as the workout screen's swipe is, so the stack's hold goes outside it.
    /// The tap sits inside the swipe and the hold, as an exercise row's does: the hold's UIKit
    /// press, once it begins, cancels the tap, and a swipe is a drag, which a tap never takes.
    private func orderRow(_ workout: Workout, in ordered: [Workout], upNext: UpNext?) -> some View {
        let ids = ordered.map(\.id)
        let place = ids.firstIndex(of: workout.id) ?? 0
        let next = upNext?.workoutID == workout.id ? upNext : nil
        return OrderRow(
            place: place + 1,
            title: namer.listedName(of: workout),
            lead: next?.line(now: session.now(), calendar: calendar, short: true),
            spokenLead: next?.line(now: session.now(), calendar: calendar),
            isUp: next?.isUp == true,
            length: workout.summary.map { "\($0.minutes) min" },
            exercises: workout.exercises.map(\.exercise.name),
            named: workout.exercises.map(\.exercise).namedOnLine.map(\.name),
        )
        .onTapGesture { open(workout.id) }
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("week.row")
        // None where it would do nothing: at an end, or with one row.
        .accessibilityActions {
            if place > 0 {
                Button("Move up") { reorder(ids.moving(place, to: place - 1)) }
            }
            if place + 1 < ids.count {
                Button("Move down") { reorder(ids.moving(place, to: place + 1)) }
            }
        }
        .rowSwipe("Remove", value: workout.id, tint: .pp(.rail)) { id in
            var plan = session.weekPlan
            plan.remove(id)
            session.setWeekPlan(plan)
        }
    }

    private func open(_ id: Workout.ID) {
        Task { await session.open(id, weightUnit: WeightUnit(region: locale), from: .week) }
    }

    /// The stack's push: the session's workout pushed onto Week, which the back button and the
    /// back swipe pop.
    private var isWorkoutPushed: Binding<Bool> {
        Binding {
            session.screen == .weekWorkout
        } set: { isPushed in
            if !isPushed {
                session.popWorkout()
            }
        }
    }

    private func reorder(_ ids: [Workout.ID]) {
        var plan = session.weekPlan
        plan.reorder(ids)
        session.setWeekPlan(plan)
    }

    private var addRow: some View {
        Button {
            isAdding = true
        } label: {
            HStack(alignment: .center, spacing: 0) {
                GripPlace {
                    Image(systemName: "plus")
                        .foregroundStyle(.pp(.accent))
                        .accessibilityHidden(true)
                }
                Text("Add workout")
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("week.add")
    }

    private var calendar: Calendar {
        .current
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

/// "Create workout", the Workouts list's create row, then the saved workouts not in the order,
/// by name; with every saved workout in, the create row alone. A tap on either closes the sheet.
private struct AddToWeekSheet: View {
    let workouts: [(id: Workout.ID, name: String)]
    let create: () -> Void
    let add: (Workout.ID) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Button(action: create) {
                    CreateLabel(title: "Create workout", detail: nil)
                        // A list draws the separator from the row's first text, past the +; this
                        // one starts at the row's edge, as the workouts' rows do.
                        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("week.create")
                .listRowBackground(Color.clear)
                ForEach(workouts, id: \.id) { workout in
                    Button(workout.name) { add(workout.id) }
                        .font(.ppWorkoutName)
                        .foregroundStyle(.pp(.textPrimary))
                        .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .navigationTitle("Add workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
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

/// Loop or Shuffle on the system's segmented control, as Log's tabs, so the two read as one
/// choice and a tap on the chosen one is plainly nothing; under it, the chosen one's line.
private struct OrderingSwitch: View {
    @Binding var chosen: WeekPlan.Ordering

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Picker("Order", selection: $chosen) {
                Text("Loop").tag(WeekPlan.Ordering.loop)
                Text("Shuffle").tag(WeekPlan.Ordering.shuffle)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("week.order")
            Text(
                chosen == .loop
                    ? "Repeats the workouts in order"
                    : "Picks the next workout automatically",
            )
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .padding(.horizontal, Spacing.md)
        }
    }
}
