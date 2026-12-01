import SwiftUI

/// Seven round toggles, one a day, in the order given: on, a cream fill and a dark letter; off,
/// the gray fill and a gray letter; today ringed, the ring drawn outside the circle's room. The
/// first circle's edge is on the row's leading edge and the last one's on its trailing edge, so
/// in a card they line up with what the cards around hold, with equal gaps between (`DayRow`).
/// Each is up to 44 pt, scaling with the text, and smaller where seven with their gaps don't
/// fit, so the week stays on one line at every text size; a tap anywhere in a day's share of
/// the row toggles it. VoiceOver reads each day's full name, selected while on; a tap is a
/// selection tick.
public struct DayToggles: View {
    public struct Day: Identifiable, Sendable {
        /// The Calendar weekday number, 1 (Sunday) to 7.
        public let weekday: Int
        public let initial: String
        public let name: String
        public var id: Int {
            weekday
        }

        public init(weekday: Int, initial: String, name: String) {
            self.weekday = weekday
            self.initial = initial
            self.name = name
        }
    }

    let days: [Day]
    let chosen: Set<Int>
    let today: Int
    let toggle: (Int) -> Void

    @ScaledMetric(relativeTo: .body) private var side = 44.0
    private static let ring: CGFloat = 1.5
    private static let ringGap: CGFloat = 3

    public init(days: [Day], chosen: Set<Int>, today: Int, toggle: @escaping (Int) -> Void) {
        self.days = days
        self.chosen = chosen
        self.today = today
        self.toggle = toggle
    }

    /// The week's days in `calendar`'s order, its first day first.
    public static func week(in calendar: Calendar) -> [Day] {
        let initials = calendar.veryShortStandaloneWeekdaySymbols
        let names = calendar.standaloneWeekdaySymbols
        return (0 ..< 7).map { offset in
            let weekday = (calendar.firstWeekday - 1 + offset) % 7 + 1
            return Day(weekday: weekday, initial: initials[weekday - 1], name: names[weekday - 1])
        }
    }

    public var body: some View {
        DayRow(side: side, minGap: Spacing.sm) {
            ForEach(days) { day in
                let isOn = chosen.contains(day.weekday)
                Button {
                    toggle(day.weekday)
                } label: {
                    Text(day.initial)
                        .font(.ppButton)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .foregroundStyle(.pp(isOn ? .background : .textSecondary))
                        .padding(Spacing.xxs)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .aspectRatio(1, contentMode: .fit)
                        .background(Circle().fill(.pp(isOn ? .textPrimary : .pill)))
                        .overlay {
                            if day.weekday == today {
                                Circle()
                                    .strokeBorder(.pp(.textPrimary), lineWidth: Self.ring)
                                    .padding(-(Self.ringGap + Self.ring))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.name)
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("week.day.\(day.weekday)")
            }
        }
        .sensoryFeedback(.selection, trigger: chosen)
    }
}

/// One row of circles, the first and last flush with the row's ends and equal gaps between:
/// each circle `side` across, or smaller where the row is too narrow for them `minGap` apart.
/// A view gets its circle's width and a gap's, half a gap to each side, so the whole row takes
/// taps, and draws its circle centered in it.
private struct DayRow: Layout {
    let side: CGFloat
    let minGap: CGFloat

    private func diameter(in width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        return max(0, min(side, (width - minGap * CGFloat(count - 1)) / CGFloat(count)))
    }

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let count = CGFloat(subviews.count)
        let natural = side * count + minGap * max(0, count - 1)
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural
        return CGSize(width: width, height: diameter(in: width, count: subviews.count))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let diameter = diameter(in: bounds.width, count: subviews.count)
        let gaps = CGFloat(max(1, subviews.count - 1))
        let gap = (bounds.width - diameter * CGFloat(subviews.count)) / gaps
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(index) * (diameter + gap) - gap / 2,
                    y: bounds.minY,
                ),
                proposal: ProposedViewSize(width: diameter + gap, height: diameter),
            )
        }
    }
}

#Preview {
    var calendar = Calendar(identifier: .gregorian)
    calendar.firstWeekday = 2
    return DayToggles(
        days: DayToggles.week(in: calendar),
        chosen: [2, 3, 5, 6, 7],
        today: 4,
    ) { _ in }
        .padding()
        .background(Color.pp(.background))
}
