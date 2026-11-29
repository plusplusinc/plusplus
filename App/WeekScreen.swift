import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// Week, the drawer's place between Workouts and Log: the days you train and the workouts in
/// the order they come up (`WeekPlan`). Under the large title, "Next: Pull, then Legs, then
/// Push", the whole order once from the workout next, its name green while it is up; then
/// "Days you train", seven round toggles in the phone's week, its first day first as Log's
/// calendar, today ringed, each tap a selection tick; then "Order", one row a workout with its
/// place in SF Mono and a grip, and under the next one's name its line, green while up ("Up
/// today", "Up next, since Tuesday"), gray before ("Up Thursday"). A row held drags to a new
/// place; swiped left it shows a gray Remove, as the workout stays in Workouts. "Add workout"
/// opens a sheet of the saved workouts not in the order, a tap adding one to the end; it hides
/// when every workout is in. A gray line under it says how the order works.
///
/// With no workout in the order there is no "Next" line; with no days chosen, nothing is up,
/// so nothing is green.
struct WeekScreen: View {
    @Bindable var session: AppSession
    let namer: WorkoutNamer

    @State private var isAdding = false
    /// The column a row's place, or Add workout's +, sits in, so the names line up.
    @ScaledMetric(relativeTo: .subheadline) private var leadingColumn = 20.0
    @Environment(\.locale) private var locale

    static let howItWorks = """
    On each day you train, the next workout in the order is up. Miss one and it stays up until \
    you do it.
    """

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
                    Text("Week")
                        .ppFixedTitleFont()
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                    if let upNext, !ordered.isEmpty {
                        nextLine(upNext, names: byID)
                            .padding(.top, Spacing.sm)
                    }
                    caption("Days you train")
                        .padding(.top, Spacing.lg)
                        .padding(.bottom, Spacing.sm)
                    DayToggles(
                        days: days,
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
                    caption("Order")
                        .padding(.top, Spacing.lg)
                }
                .listRow(top: 0)
                ForEach(Array(ordered.enumerated()), id: \.element.id) { place, workout in
                    orderRow(workout, place: place, upNext: upNext)
                }
                .onMove { offsets, destination in
                    var moved = ordered.map(\.id)
                    moved.move(fromOffsets: offsets, toOffset: destination)
                    session.setWeekPlan(WeekPlan(
                        trainingDays: session.weekPlan.trainingDays,
                        order: moved,
                    ))
                }
                if !addable.isEmpty {
                    addRow
                }
                Text(Self.howItWorks)
                    .font(.ppCaption)
                    .foregroundStyle(.pp(.textSecondary))
                    .listRow(top: Spacing.md)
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

    /// "Next: Pull, then Legs, then Push", the first name green while it is up.
    private func nextLine(_ upNext: UpNext, names: [Workout.ID: Workout]) -> some View {
        let names = upNext.queue.compactMap { names[$0].map(namer.listedName(of:)) }
        var line = AttributedString("Next: ")
        var first = AttributedString(names.first ?? "")
        if upNext.isUp {
            first.foregroundColor = .pp(.accent)
        }
        line += first
        line += AttributedString(names.dropFirst().map { ", then \($0)" }.joined())
        return Text(line)
            .font(.ppWorkoutLength)
            .foregroundStyle(.pp(.textPrimary))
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

    /// The week's days in the phone's order, its first day first: each one's weekday number,
    /// initial, and full name.
    private var days: [DayToggles.Day] {
        let initials = calendar.veryShortStandaloneWeekdaySymbols
        let names = calendar.standaloneWeekdaySymbols
        return (0 ..< 7).map { offset in
            let weekday = (calendar.firstWeekday - 1 + offset) % 7 + 1
            return DayToggles.Day(
                weekday: weekday,
                initial: initials[weekday - 1],
                name: names[weekday - 1],
            )
        }
    }

    private var calendar: Calendar {
        .current
    }
}

/// Seven round toggles, one a day: on, a cream fill and a dark letter; off, the screen's gray
/// fill and a gray letter; today ringed. VoiceOver reads each day's full name, selected while
/// on; a tap is a selection tick.
struct DayToggles: View {
    struct Day: Identifiable {
        let weekday: Int
        let initial: String
        let name: String
        var id: Int {
            weekday
        }
    }

    let days: [Day]
    let chosen: Set<Int>
    let today: Int
    let toggle: (Int) -> Void

    @ScaledMetric(relativeTo: .body) private var side = 44.0
    private static let ring: CGFloat = 1.5
    private static let ringGap: CGFloat = 3

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                let isOn = chosen.contains(day.weekday)
                Button {
                    toggle(day.weekday)
                } label: {
                    Text(day.initial)
                        .font(.ppButton)
                        .foregroundStyle(.pp(isOn ? .background : .textSecondary))
                        .frame(width: side, height: side)
                        .background(Circle().fill(.pp(isOn ? .textPrimary : .pill)))
                        .padding(Self.ringGap)
                        .overlay {
                            if day.weekday == today {
                                Circle().strokeBorder(.pp(.textPrimary), lineWidth: Self.ring)
                            }
                        }
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("week.day.\(day.weekday)")
            }
        }
        .sensoryFeedback(.selection, trigger: chosen)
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
