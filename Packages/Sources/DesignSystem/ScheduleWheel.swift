import SwiftUI

/// Routine's schedule under the order card: the system's wheel (`Picker`, `.wheel`), with its
/// own momentum, snap, ticks, cylinder, and selection band, a row a day you train from today
/// on, a year of them given at once. A row: its date in SF Mono, "Tue 1", in a column as wide
/// as the widest date given, then the workout's name, one line, cut at its tail only where it
/// can't fit; today's date green; the text no larger than `ScheduleRow.largestSize`, since the
/// wheel's rows keep their height. Each row fills the wheel's width, inset `Spacing.md` at both
/// sides, so the dates and the names keep their columns as the rows turn. It opens on the first
/// row, today's or the next day you train. What it rests on changes nothing: the wheel needs a
/// selection, so it keeps its own. Rows are by place, so a change to what they say (Loop to
/// Shuffle, a day, the order) redraws them where the wheel rests.
///
/// VoiceOver reads it as the system's adjustable picker, "Preview", each row in full, today's
/// said to be today: "Today, Tuesday, December 1, Foundation builder".
public struct ScheduleWheel: View, Equatable {
    /// A day on the schedule.
    public nonisolated struct Row: Equatable, Sendable {
        /// "Tue 1".
        public let date: String
        /// "Tuesday, December 1", as VoiceOver hears it.
        public let spokenDate: String
        public let workout: String
        public let isToday: Bool

        public init(date: String, spokenDate: String, workout: String, isToday: Bool) {
            self.date = date
            self.spokenDate = spokenDate
            self.workout = workout
            self.isToday = isToday
        }

        /// "Today, Tuesday, December 1, Foundation builder".
        var spoken: String {
            let words = "\(spokenDate), \(workout)"
            return isToday ? "Today, \(words)" : words
        }
    }

    private let rows: [Row]

    /// The row the wheel rests on, which only the wheel reads.
    @State private var resting: Int
    /// The widest date given, measured from a hidden copy of each.
    @State private var dateWidth: CGFloat = 0

    /// Drawn as its rows in a plain stack, the wheel left out, as a snapshot draws them: the
    /// system's wheel draws flat under a white mask there.
    private let isRowsAlone: Bool

    public init(_ rows: [Row]) {
        self.init(rows, isRowsAlone: false)
    }

    init(_ rows: [Row], isRowsAlone: Bool) {
        self.rows = rows
        self.isRowsAlone = isRowsAlone
        _resting = State(initialValue: 0)
    }

    /// Equal with the same rows, so the screen's other changes, a row's drag among them, never
    /// reload the wheel's year of rows (`.equatable()` where it is drawn).
    public nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.rows == rhs.rows && lhs.isRowsAlone == rhs.isRowsAlone
    }

    public var body: some View {
        Group {
            if isRowsAlone {
                VStack(spacing: Spacing.sm) {
                    ForEach(rows.indices, id: \.self) { index in
                        ScheduleRow(row: rows[index], dateWidth: dateWidth)
                    }
                }
            } else {
                wheel
            }
        }
        .background { dateMeasure }
    }

    private var wheel: some View {
        Picker("Preview", selection: $resting) {
            ForEach(rows.indices, id: \.self) { index in
                ScheduleRow(row: rows[index], dateWidth: dateWidth)
                    .tag(index)
            }
        }
        .wheelStyle()
        .labelsHidden()
        // New rows load unanimated: reloaded inside a Routine row's animated drop, the wheel
        // left the workouts' rows drawn mid-move, overlapping, and out of VoiceOver's reach.
        .transaction { $0.animation = nil }
        .onChange(of: rows.count) { _, count in
            if resting >= count {
                resting = max(count - 1, 0)
            }
        }
    }

    /// Every date given, hidden, one on another, for the column's width.
    private var dateMeasure: some View {
        ZStack {
            ForEach(Array(Set(rows.map(\.date))).sorted(), id: \.self) { date in
                Text(date).font(.ppWorkoutLengthNumber)
            }
        }
        .dynamicTypeSize(...ScheduleRow.largestSize)
        .fixedSize()
        .hidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { dateWidth = $0 }
    }
}

extension View {
    /// The wheel on iOS; the package also builds for macOS, where `swift test` runs and no
    /// wheel exists.
    fileprivate func wheelStyle() -> some View {
        #if os(iOS)
        pickerStyle(.wheel)
        #else
        self
        #endif
    }
}

/// One of the wheel's rows, across the wheel's width: the date in its column, then the name.
struct ScheduleRow: View {
    let row: ScheduleWheel.Row
    let dateWidth: CGFloat

    /// The largest text size the rows grow to.
    static let largestSize = DynamicTypeSize.xxxLarge

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
            Text(row.date)
                .font(.ppWorkoutLengthNumber)
                .foregroundStyle(.pp(row.isToday ? .accent : .textSecondary))
                .frame(width: dateWidth, alignment: .leading)
            Text(row.workout)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The system wheel's rows keep their height at every text size, as its own pickers'
        // text stops growing: past this the rows overlapped, a name down to a few letters.
        .dynamicTypeSize(...Self.largestSize)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.spoken)
    }
}

#Preview {
    let names = [
        "Don\u{2019}t feel like an old man yet",
        "Throwing my kids up in the air",
        "Foundation builder",
    ]
    let days = [1, 3, 4, 5, 7, 8, 10, 11, 12, 14, 15, 17, 18, 19]
    ScheduleWheel(days.indices.map { index in
        .init(
            date: "Day \(days[index])",
            spokenDate: "December \(days[index])",
            workout: names[index % names.count],
            isToday: index == 0,
        )
    })
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .background(Color.pp(.background))
}
