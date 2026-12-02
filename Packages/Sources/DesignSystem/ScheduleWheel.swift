import SwiftUI

/// Routine's schedule under the order card: a wheel, as the system's picker draws one, showing
/// a window of `visibleRows` rows of a longer column, a row a day you train from today on. A
/// row: its date in SF Mono, "Tue 1", in a column as wide as the widest of the rows given, then
/// the workout's name, one line, cut at its tail only where it can't fit; today's date green.
/// The middle row is at full strength and the rows away from it shrink and fade (`Falloff`), so the
/// rows half out of sight at the window's edges say
/// there is more. It rests with the first row, today's or the next day you train, in the
/// middle; it does not go before it. A drag that starts on it scrolls it, flicks with the
/// system's momentum, and always comes to rest with a row in the middle (`RowSnap`), a light
/// tick (`RailDrag.slotChange`) as each row passes the middle; the page scrolls from everywhere
/// else. It is read-only, with nothing selected and no tap: no selection bars, and nothing to
/// press. Rows are made only as they come into the window, and as the middle nears the last
/// row given, `onNearEnd` asks for more (`WeekPlan.schedule`). Rows are by place, so a change
/// to what they say (Loop to Shuffle, a day, the order) redraws them in place, the wheel
/// keeping its position, crossfading under the change's animation.
///
/// VoiceOver reads it as one adjustable element, "Schedule", its value the middle row in full,
/// "Tuesday, December 1, Foundation builder"; swiping up or down moves it a row.
public struct ScheduleWheel: View {
    /// A day on the schedule.
    public struct Row: Equatable, Sendable {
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
    }

    private let rows: [Row]
    private let isStill: Bool
    private let onNearEnd: () -> Void

    /// The row in the middle, from the scroll view's offset.
    @State private var middle: Int
    @State private var position: ScrollPosition
    /// The widest date given, measured from a hidden copy of each.
    @State private var dateWidth: CGFloat = 0
    @ScaledMetric(relativeTo: .body) private var rowHeight = Self.rowHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The rows in the window, the middle one and two either side.
    public nonisolated static let visibleRows = 5
    /// A row's height at the default text size, scaled with the body style its words are in.
    static let rowHeight: CGFloat = 34
    /// How many rows before the last given the wheel asks for more.
    static let nearEnd = 15

    public init(_ rows: [Row], onNearEnd: @escaping () -> Void = { }) {
        self.init(rows, resting: 0, onNearEnd: onNearEnd)
    }

    /// The wheel at rest with row `resting` in the middle; `isStill`, drawn without its scroll
    /// view, as a snapshot draws it: a lazy stack in a snapshot builds only the rows it has
    /// shown, so at an offset only the middle one.
    init(
        _ rows: [Row],
        resting: Int,
        isStill: Bool = false,
        onNearEnd: @escaping () -> Void = { },
    ) {
        self.rows = rows
        self.isStill = isStill
        self.onNearEnd = onNearEnd
        _middle = State(initialValue: resting)
        _position = State(initialValue: ScrollPosition(id: resting, anchor: .center))
    }

    public var body: some View {
        Group {
            if isStill {
                still
            } else {
                wheel
            }
        }
        .frame(height: rowHeight * CGFloat(Self.visibleRows))
        .sensoryFeedback(RailDrag.slotChange, trigger: middle)
        .background { dateMeasure }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Schedule")
        .accessibilityValue(rows.indices.contains(middle) ? spoken(rows[middle]) : "")
        .accessibilityAdjustableAction { direction in
            let next = switch direction {
            case .increment: middle + 1
            case .decrement: middle - 1
            @unknown default: middle
            }
            guard rows.indices.contains(next) else { return }
            withAnimation(reduceMotion ? nil : .snappy) {
                position.scrollTo(id: next, anchor: .center)
            }
        }
    }

    /// The window's rows at rest, each falling away as the scroll view draws it.
    private var still: some View {
        let half = Self.visibleRows / 2
        return VStack(spacing: 0) {
            ForEach(middle - half ... middle + half, id: \.self) { index in
                let falloff = Falloff(rows: Double(index - middle))
                Group {
                    if rows.indices.contains(index) {
                        row(rows[index])
                    } else {
                        Color.clear
                    }
                }
                .frame(height: rowHeight)
                .scaleEffect(falloff.scale, anchor: .leading)
                .opacity(falloff.opacity)
            }
        }
    }

    private var wheel: some View {
        let height = rowHeight
        let room = height * CGFloat(Self.visibleRows / 2)
        return ScrollView(.vertical) {
            VStack(spacing: 0) {
                Color.clear.frame(height: room)
                LazyVStack(spacing: 0) {
                    ForEach(rows.indices, id: \.self) { index in
                        row(rows[index])
                            .frame(height: height)
                            .visualEffect { content, proxy in
                                let falloff = Falloff(
                                    midY: proxy.frame(in: .scrollView).midY,
                                    rowHeight: height,
                                )
                                return content
                                    .scaleEffect(falloff.scale, anchor: .leading)
                                    .opacity(falloff.opacity)
                            }
                    }
                }
                .scrollTargetLayout()
                // A lazy stack laid out again at a new text size puts back its old offset.
                .id(rowHeight)
                Color.clear.frame(height: room)
            }
        }
        .scrollIndicators(.hidden)
        .scrollPosition($position)
        .scrollTargetBehavior(RowSnap(rowHeight: rowHeight))
        .onScrollGeometryChange(for: Int.self) { geometry in
            Int((geometry.contentOffset.y / max(rowHeight, 1)).rounded())
        } action: { _, row in
            middle = min(max(row, 0), max(rows.count - 1, 0))
        }
        .onChange(of: middle) { _, middle in
            if middle >= rows.count - Self.nearEnd {
                onNearEnd()
            }
        }
    }

    private func row(_ row: Row) -> some View {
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
        .contentTransition(.opacity)
    }

    /// Every date given, hidden, one on another, for the column's width.
    private var dateMeasure: some View {
        ZStack {
            ForEach(Array(Set(rows.map(\.date))).sorted(), id: \.self) { date in
                Text(date).font(.ppWorkoutLengthNumber)
            }
        }
        .fixedSize()
        .hidden()
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { dateWidth = $0 }
    }

    private func spoken(_ row: Row) -> String {
        "\(row.spokenDate), \(row.workout)"
    }
}

/// A wheel row's falling away, from how many rows it is from the middle, up or down: smaller
/// by 8% a row, from its leading edge so the dates keep their column, and faded 30% a row, so
/// the rows half out of sight at the window's edges are faint. Size and opacity, not a turn on
/// a cylinder: `rotation3DEffect`'s perspective slanted the edge rows' words, and a snapshot
/// draws it in the wrong place.
nonisolated struct Falloff: Sendable {
    let scale: CGFloat
    let opacity: Double

    init(rows: Double) {
        let away = min(abs(rows), 3)
        scale = 1 - away * 0.08
        opacity = max(0, 1 - away * 0.3)
    }

    /// The falloff of a row whose middle is at `midY` in a window of `ScheduleWheel.visibleRows`.
    init(midY: CGFloat, rowHeight: CGFloat) {
        let center = rowHeight * CGFloat(ScheduleWheel.visibleRows) / 2
        self.init(rows: Double((midY - center) / max(rowHeight, 1)))
    }
}

/// Rests the wheel with a row in the middle: the target offset rounded to a whole row, within
/// the content.
private struct RowSnap: ScrollTargetBehavior {
    let rowHeight: CGFloat

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        guard rowHeight > 0 else { return }
        let maxY = max(0, context.contentSize.height - context.containerSize.height)
        let snapped = (target.rect.origin.y / rowHeight).rounded() * rowHeight
        target.rect.origin.y = min(max(snapped, 0), maxY)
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
