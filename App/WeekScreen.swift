import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Routine, the drawer's place between Workouts and Log: the days you train and the workouts
/// in the order they come up (`WeekPlan`). Under the large title, "Days you train", seven
/// round toggles in the phone's week, its first day first as Log's calendar, today ringed,
/// each tap a selection tick; then "Workouts", one row a workout with its place in SF Mono and
/// a grip, and under the next one's name its line, green while up ("Up today", "Up next, since
/// Tuesday"), gray before ("Up Thursday"). A row held drags to a new place; swiped left it
/// shows a gray Remove, as the workout stays in Workouts. "Add workout" opens a sheet of the
/// saved workouts not in the order, a tap adding one to the end; it hides when every workout
/// is in.
///
/// With no days chosen, nothing is up, so nothing is green.
struct WeekScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer

    @State private var isAdding = false
    /// The column a row's place, or Add workout's +, sits in, so the names line up.
    @ScaledMetric(relativeTo: .subheadline) private var leadingColumn = 20.0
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
            List {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Routine")
                        .ppFixedTitleFont()
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                    caption("Days you train")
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
                }
                .listRow(top: 0)
                ForEach(Array(ordered.enumerated()), id: \.element.id) { place, workout in
                    orderRow(workout, place: place, upNext: upNext)
                }
                .onMove { offsets, destination in
                    var moved = ordered.map(\.id)
                    moved.move(fromOffsets: offsets, toOffset: destination)
                    var plan = session.weekPlan
                    plan.reorder(moved)
                    session.setWeekPlan(plan)
                }
                if !addable.isEmpty {
                    addRow
                }
            }
            .listStyle(.plain)
            .environment(\.defaultMinListRowHeight, 0)
            .scrollContentBackground(.hidden)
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

    private func orderRow(_ workout: Workout, place: Int, upNext: UpNext?) -> some View {
        let isNext = upNext?.workoutID == workout.id
        let line = isNext ? upNext?.line(now: session.now(), calendar: calendar) : nil
        return HStack(spacing: Spacing.sm) {
            Text("\(place + 1)")
                .font(.ppRowDetailNumber)
                .foregroundStyle(.pp(.textSecondary))
                .frame(width: leadingColumn, alignment: .leading)
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(namer.listedName(of: workout))
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
                if let line {
                    Text(line)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(upNext?.isUp == true ? .accent : .textSecondary))
                }
            }
            Spacer(minLength: Spacing.sm)
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.pp(.textSecondary))
                .accessibilityHidden(true)
        }
        .frame(minHeight: 44)
        .padding(.vertical, Spacing.xs)
        .overlay(alignment: .bottom) { RowLine() }
        .accessibilityElement(children: .combine)
        .listRow(top: 0)
        .swipeActions(edge: .trailing) {
            Button("Remove") {
                var plan = session.weekPlan
                plan.remove(workout.id)
                session.setWeekPlan(plan)
            }
            .tint(.pp(.rail))
        }
    }

    private var addRow: some View {
        Button {
            isAdding = true
        } label: {
            HStack(spacing: Spacing.sm) {
                Image(systemName: "plus")
                    .foregroundStyle(.pp(.accent))
                    .frame(width: leadingColumn, alignment: .leading)
                    .accessibilityHidden(true)
                Text("Add workout")
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, Spacing.xs)
            .overlay(alignment: .bottom) { RowLine() }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .listRow(top: 0)
        .accessibilityIdentifier("week.add")
    }

    private var calendar: Calendar {
        .current
    }
}

extension View {
    /// A row of Week's list: the screen's margins, no system line (rows draw their own
    /// `RowLine`), on the screen's ground, which a held row lifts on.
    fileprivate func listRow(top: CGFloat) -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.pp(.background))
            .listRowInsets(EdgeInsets(
                top: top,
                leading: Spacing.md,
                bottom: 0,
                trailing: Spacing.md,
            ))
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
