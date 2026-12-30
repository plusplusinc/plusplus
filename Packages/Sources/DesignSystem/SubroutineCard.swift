#if os(iOS)
import SwiftUI

/// A subroutine, in one card, always open: its name and an arrow, which open its sheet
/// (`SubroutineHeader`); its days (`DayToggles`, on the card's ground) with their times close
/// under them (`DayTimes`), which open it too; its workouts, the `rows` given (`SubroutineRow`);
/// and its last line, "Add workout" and Shuffle (`SubroutineLastLine`). A line runs under the
/// days, as one does under each row. With no time to show, the times take no room: it opens as
/// the first day is chosen and closes as the last is cleared, the times fading, on the change's
/// own animation.
public struct SubroutineCard<Rows: View>: View {
    private let name: String
    private let days: [DayToggles.Day]
    private let chosen: Set<Int>
    private let today: Int
    private let times: [Int: ClockTime]
    private let shuffle: Binding<Bool>?
    private let toggleDay: (Int) -> Void
    private let open: () -> Void
    private let addWorkout: () -> Void
    private let rows: Rows

    /// `times` are those that show, by weekday number. `shuffle` is nil where Shuffle isn't
    /// offered. `open` opens the subroutine's sheet.
    public init(
        _ name: String,
        days: [DayToggles.Day],
        chosen: Set<Int>,
        today: Int,
        times: [Int: ClockTime],
        shuffle: Binding<Bool>?,
        toggleDay: @escaping (Int) -> Void,
        open: @escaping () -> Void,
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
        self.open = open
        self.addWorkout = addWorkout
        self.rows = rows()
    }

    public var body: some View {
        Card {
            SubroutineHeader(name: name, open: open)
            VStack(spacing: Spacing.xs) {
                DayToggles(
                    days: days,
                    chosen: chosen,
                    today: today,
                    toggle: toggleDay,
                )
                if !times.isEmpty {
                    DayTimes(days: days, times: times, open: open)
                        .transition(.opacity)
                        .accessibilityIdentifier("routine.time")
                }
            }
            .padding(.bottom, times.isEmpty ? Spacing.md : Spacing.sm)
            .overlay(alignment: .bottom) { RowLine() }
            // Over the last line, which a held row's card can reach.
            rows.zIndex(1)
            SubroutineLastLine(shuffle: shuffle, addWorkout: addWorkout)
        }
    }
}

/// The top of a subroutine's card: its name on one line, cut where it runs out, and an arrow
/// right after it, the whole line the button. VoiceOver reads it as the card's header.
struct SubroutineHeader: View {
    let name: String
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.sm) {
                Text(name)
                    .foregroundStyle(.pp(.textPrimary))
                    .lineLimit(1)
                Image(systemName: "chevron.forward")
                    .imageScale(.small)
                    .foregroundStyle(.pp(.textSecondary))
                    .accessibilityHidden(true)
            }
            .font(.ppRowTitle)
            .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
            .padding(.vertical, Spacing.xs)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The foot of a subroutine's card: "Add workout", a gray capsule as wide as its words, and at
/// the other end, given one, Shuffle on the system's switch. Where the two don't fit side by
/// side, at the largest text sizes, Shuffle goes under, across the card (`LineOrStack`).
struct SubroutineLastLine: View {
    let shuffle: Binding<Bool>?
    let addWorkout: () -> Void

    var body: some View {
        LineOrStack {
            Button(action: addWorkout) {
                PlusLabel("Add workout", gap: Spacing.sm)
            }
            .buttonStyle(.snugPill)
            .accessibilityIdentifier("routine.add")
            shuffle.map { isOn in
                Toggle(isOn: isOn) {
                    Text("Shuffle")
                        .font(.ppWorkoutName)
                        .foregroundStyle(.pp(.textPrimary))
                }
                .accessibilityIdentifier("routine.shuffle")
                // The system draws its switch this far past the toggle's own edge: in line with
                // the rows' lines and minutes.
                .padding(.trailing, Spacing.xxs)
                .transition(.opacity)
            }
        }
        .padding(.vertical, Spacing.sm + Spacing.xs)
        // Moved as one: Shuffle, fading out as a row goes, stayed where it was while the line
        // rose with the card's foot.
        .geometryGroup()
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
                open: { },
                addWorkout: { },
                rows: {
                    ForEach(workouts, id: \.key) { title, shown in
                        SubroutineRow(
                            title,
                            place: shuffles ? nil : 1,
                            length: shown.length,
                            next: shown.next,
                        )
                    }
                },
            )
            AddSubroutineRow { }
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
