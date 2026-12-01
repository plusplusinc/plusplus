import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Routine, the drawer's place between Workouts and Log: the days you train and the workouts
/// in the order they come up (`WeekPlan`). Under the large title, "Days", seven
/// round toggles in the phone's week, its first day first as Log's calendar, today ringed,
/// each tap a selection tick; then "Workouts", one row a workout (`OrderRow`) with its place in
/// SF Mono where a rail's node would be, and under the next one's name its line, green while up
/// ("Up today", "Up next, since Tuesday"), gray before ("Up Thursday"). A row held anywhere lifts
/// and drags to a new place as an exercise does on the workout screen (`ReorderStack`), and
/// VoiceOver moves it with Move up and Move down; swiped left it shows a gray Remove, as the
/// workout stays in Workouts. "Add workout" opens a sheet of the saved workouts not in the
/// order, a tap adding one to the end; it hides when every workout is in.
///
/// With no days chosen, nothing is up, so nothing is green.
struct WeekScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer

    /// The SF Symbol trailing each row as the cue that rows move, or none: a row lifts on a hold
    /// anywhere, as on the workout screen, whose rows show none. SF Symbols has no 2 by 3 grid
    /// of dots; `line.3.horizontal` is the system's own reorder grip, and reads as a menu.
    static let grip: String? = nil

    @State private var isAdding = false
    @State private var scrollPosition = ScrollPosition()
    @Environment(\.locale) private var locale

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
                    caption("Days")
                        .padding(.top, Spacing.lg)
                        .padding(.bottom, Spacing.sm)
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
                    caption("Workouts")
                        .padding(.top, Spacing.lg)
                    ReorderStack(ordered, onMove: reorder, row: { workout in
                        orderRow(workout, in: ordered, upNext: upNext)
                    })
                    if !addable.isEmpty {
                        addRow
                    }
                }
                .padding(.horizontal, Spacing.md)
            }
            .scrollPosition($scrollPosition)
            .railAutoscroll($scrollPosition)
            // One row open at a time, closed by a scroll or a tap anywhere else.
            .swipeActionsContainer()
            .background { Color.pp(.background).ignoresSafeArea() }
            .accessibilityHidden(session.isDrawerOpen)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MenuButton(session: session)
                }
            }
            .sheet(isPresented: $isAdding) {
                AddToWeekSheet(workouts: addable.map { ($0.id, namer.listedName(of: $0)) }) {
                    var plan = session.weekPlan
                    plan.add($0)
                    session.setWeekPlan(plan)
                    isAdding = false
                }
            }
        }
        .task {
            await session.refreshRecent(weightUnit: WeightUnit(region: locale))
            await session.refreshLog()
        }
    }

    private func caption(_ title: String) -> some View {
        Text(title)
            .font(.ppCaption)
            .fontWeight(.semibold)
            .foregroundStyle(.pp(.textSecondary))
            .accessibilityAddTraits(.isHeader)
    }

    /// A workout's row: its place, name, and line, VoiceOver's moves, and its gray Remove,
    /// outermost, as the workout screen's swipe is, so the stack's hold goes outside it.
    private func orderRow(_ workout: Workout, in ordered: [Workout], upNext: UpNext?) -> some View {
        let ids = ordered.map(\.id)
        let place = ids.firstIndex(of: workout.id) ?? 0
        let isNext = upNext?.workoutID == workout.id
        let line = isNext ? upNext?.line(now: session.now(), calendar: calendar) : nil
        return OrderRow(
            place: place + 1,
            title: namer.listedName(of: workout),
            line: line,
            isUp: isNext && upNext?.isUp == true,
            grip: Self.grip,
        )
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

    private func reorder(_ ids: [Workout.ID]) {
        var plan = session.weekPlan
        plan.reorder(ids)
        session.setWeekPlan(plan)
    }

    private var addRow: some View {
        Button {
            isAdding = true
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                PlaceColumn {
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

/// The saved workouts not in the order, by name; a tap adds one and closes the sheet.
private struct AddToWeekSheet: View {
    let workouts: [(id: Workout.ID, name: String)]
    let add: (Workout.ID) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(workouts, id: \.id) { workout in
                Button(workout.name) { add(workout.id) }
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
                    .listRowBackground(Color.clear)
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
    )
}
