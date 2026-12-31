#if os(iOS)
import SwiftUI

/// A subroutine, in one card, always open: its name, and its menu, with Shuffle
/// (`SubroutineHeader`); its days (`DayToggles`, on the card's ground) with their times close
/// under them (`DayTimes`), a button that sets them; its workouts, the `rows` given
/// (`SubroutineRow`); and "Add workout" (`AddWorkoutRow`). The lines over the first workout and
/// over "Add workout" run edge to edge across the card, one line with no workout between them;
/// those between the workouts are inset.
/// With no time to show, the times take no room: it opens as the first day is chosen and closes as
/// the last is cleared, the times fading, on the change's own animation.
public struct SubroutineCard<Rows: View>: View {
    private let name: String
    private let days: [DayToggles.Day]
    private let chosen: Set<Int>
    private let today: Int
    private let times: [Int: ClockTime]
    private let shuffle: Binding<Bool>?
    private let toggleDay: (Int) -> Void
    private let hasRows: Bool
    private let setTime: () -> Void
    private let rename: () -> Void
    private let delete: (() -> Void)?
    private let addWorkout: () -> Void
    private let rows: Rows

    /// `times` are those that show, by weekday number. `shuffle` is nil where Shuffle isn't
    /// offered, and `delete` where Delete isn't. `hasRows` is whether any of `rows` shows.
    public init(
        _ name: String,
        days: [DayToggles.Day],
        chosen: Set<Int>,
        today: Int,
        times: [Int: ClockTime],
        shuffle: Binding<Bool>?,
        toggleDay: @escaping (Int) -> Void,
        hasRows: Bool,
        setTime: @escaping () -> Void,
        rename: @escaping () -> Void,
        delete: (() -> Void)?,
        addWorkout: @escaping () -> Void,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.name = name
        self.days = days
        self.chosen = chosen
        self.today = today
        self.times = times
        self.shuffle = shuffle
        self.toggleDay = toggleDay
        self.hasRows = hasRows
        self.setTime = setTime
        self.rename = rename
        self.delete = delete
        self.addWorkout = addWorkout
        self.rows = rows()
    }

    public var body: some View {
        Card {
            SubroutineHeader(name: name, shuffle: shuffle, rename: rename, delete: delete)
            VStack(spacing: Spacing.xs) {
                DayToggles(
                    days: days,
                    chosen: chosen,
                    today: today,
                    toggle: toggleDay,
                )
                if !times.isEmpty {
                    DayTimes(days: days, times: times, open: setTime)
                        .transition(.opacity)
                        .accessibilityIdentifier("routine.time")
                }
            }
            .padding(.bottom, times.isEmpty ? Spacing.md : Spacing.sm)
            .overlay(alignment: .bottom) { fullLine.opacity(hasRows ? 1 : 0) }
            // Over both full lines, which a held row's card can reach.
            rows.zIndex(1)
            AddWorkoutRow(add: addWorkout)
                .overlay(alignment: .top) { fullLine }
        }
    }

    /// A line past the card's padding, to its edges.
    private var fullLine: some View {
        RowLine().padding(.horizontal, -Spacing.md)
    }
}

/// The top of a subroutine's card: its name on one line, cut where it runs out, which VoiceOver
/// reads as the card's header, and at the other end its menu: given it, Shuffle, with the
/// system's checkmark while it is on; then, apart, Rename, and, given it, Delete.
struct SubroutineHeader: View {
    let name: String
    let shuffle: Binding<Bool>?
    let rename: () -> Void
    let delete: (() -> Void)?

    /// The menu's SF Symbol.
    private static let menuSymbol = "ellipsis"

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(name)
                .font(.ppSubroutineName)
                .foregroundStyle(.pp(.textPrimary))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Menu {
                if let shuffle {
                    Toggle("Shuffle", systemImage: "shuffle", isOn: shuffle)
                    Divider()
                }
                Button("Rename", systemImage: "pencil", action: rename)
                delete.map {
                    Button("Delete", systemImage: "trash", role: .destructive, action: $0)
                }
            } label: {
                Image(systemName: Self.menuSymbol)
                    .foregroundStyle(.pp(.textSecondary))
                    .frame(
                        minWidth: Touch.minimum,
                        minHeight: Touch.minimum,
                        alignment: .trailing,
                    )
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            // In this order where it opens upward too.
            .menuOrder(.fixed)
            .accessibilityLabel("More")
            .accessibilityIdentifier("routine.more")
        }
        .font(.ppRowTitle)
        .padding(.vertical, Spacing.xs)
    }
}

/// The last row of a subroutine's card, "Add workout", a button all across: a green + centered
/// where the rows' grips are, and its words where their names start beside one.
struct AddWorkoutRow: View {
    let add: () -> Void

    var body: some View {
        Button(action: add) {
            GripRoom(shown: 1) {
                DotGrip()
                    .hidden()
                    .overlay {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                            .foregroundStyle(.pp(.accentThin))
                            .accessibilityHidden(true)
                    }
                Text("Add workout")
                    .foregroundStyle(.pp(.textPrimary))
            }
            .font(.ppWorkoutName)
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("routine.add")
    }
}

/// A subroutine's card over "Add subroutine", its days and Shuffle working.
private struct PreviewPage: View {
    let name: String
    @State var chosen: Set<Int>
    var minutes = 1080
    var offersShuffle = false
    @State var shuffles = false
    /// Each its title, its length, and when it is next.
    let workouts: KeyValuePairs<String, (length: String, next: WorkoutRow.Next)>

    var body: some View {
        VStack(spacing: Spacing.sm + Spacing.xs) {
            SubroutineCard(
                name,
                days: DayToggles.week(in: .current),
                chosen: chosen,
                today: 4,
                times: chosen.reduce(into: [:]) {
                    $0[$1] = ClockTime(minutes: $1 == 7 ? 540 : minutes, locale: .current)
                },
                shuffle: offersShuffle ? $shuffles : nil,
                toggleDay: { day in
                    withAnimation(.quickChange) { chosen.formSymmetricDifference([day]) }
                },
                hasRows: true,
                setTime: { },
                rename: { },
                delete: { },
                addWorkout: { },
                rows: {
                    ForEach(workouts, id: \.key) { title, shown in
                        SubroutineRow(
                            title,
                            place: shuffles ? nil : 1,
                            next: shown.next,
                            shape: .init(
                                length: shown.length,
                                kind: "Strength",
                                equipment: ["Dumbbells", "Bench"],
                                segments: [("Chest", 0.5), ("Back", 0.3), ("Core", 0.2)],
                                fill: 0.7,
                            ),
                        )
                        .environment(\.isLastRow, title == workouts.last?.key)
                    }
                },
            )
            AddSubroutineButton { }
        }
        .padding(Spacing.md)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.pp(.background))
    }
}

#Preview("Two workouts") {
    PreviewPage(name: "Morning", chosen: [2, 3, 4, 5, 6], minutes: 420, workouts: [
        "Easy run": ("30 min", .up("Today")),
        "Intervals": ("20 min", .coming("Thursday")),
    ])
}

#Preview("Three, Shuffle on") {
    PreviewPage(
        name: "Evening",
        chosen: [2, 3, 5, 6, 7],
        offersShuffle: true,
        shuffles: true,
        workouts: [
            "Don\u{2019}t feel like an old man": ("25 min", .coming("Thursday")),
            "Throwing my kids up in the air": ("20 min", .coming("Friday")),
            "Foundation builder": ("30 min", .coming("Saturday")),
        ],
    )
}

#Preview("Just added") {
    PreviewPage(name: "Morning", chosen: [], minutes: 420, workouts: [:])
}

#Preview("Long names") {
    PreviewPage(
        name: "Before the kids are up, on the good days",
        chosen: [1, 2, 3, 4, 5, 6, 7],
        minutes: ClockText.widest,
        offersShuffle: true,
        workouts: [
            "Don\u{2019}t feel like an old man yet, part two": ("105 min", .up("Today")),
            "Strong enough for the stairs with both kids": ("5 min", .coming("Next Wednesday")),
            "Foundation builder": ("30 min", .doneToday),
        ],
    )
}
#endif
