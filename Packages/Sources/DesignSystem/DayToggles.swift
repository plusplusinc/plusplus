import SwiftUI

/// Seven round toggles, one a day, in the order given: on, a cream fill and a dark letter; off,
/// the gray fill and a gray letter. Today's circle is as large as its neighbors': just inside its
/// edge a thin strip of the `ground` it sits on, the page's or a card's, and just outside it a
/// green ring, the two meeting
/// where every other circle's edge is; the gaps
/// between circles always leave at least `ringClearance` between that ring and the next circle,
/// so where the row is tight every circle shrinks alike. VoiceOver hears today's value, "Today".
/// The first circle's edge is on the row's leading edge and the last one's on its trailing
/// edge, with equal gaps between (`DayRow`), so the row spans what the cards under it span;
/// today's ring at an end reaches past it, into the page's margin, as it does above and below
/// the row. Each is up to 44 pt, scaling with the text, and smaller where seven with their gaps
/// don't fit, so the week stays on one line at every text size; a tap anywhere in a day's share
/// of the row toggles it, its fill and letter changing on `.quickChange`, with the system
/// switch's light impact (`.switched`). VoiceOver reads each day's full name, selected while on.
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
    let ground: ColorToken
    let toggle: (Int) -> Void

    /// The letter of a day that is off, on the circle's gray.
    static let offInk = ColorToken.textSecondary

    /// A circle's width at the default text size.
    static let side = 44.0
    @ScaledMetric(relativeTo: .body) private var side = Self.side
    /// Today's green ring, outside the circle's edge, and the strip of ground inside it.
    private static let ring: CGFloat = 2.5
    private static let ringGap: CGFloat = 2
    /// The least room between today's ring and the circle next to it.
    private static let ringClearance: CGFloat = 2
    /// The least gap between two circles: room for a ring and its clearance on either side.
    static let minGap = max(Spacing.sm, ring + ringClearance)

    /// `ground` is the fill the row sits on, which shows inside today's ring.
    public init(
        days: [Day],
        chosen: Set<Int>,
        today: Int,
        ground: ColorToken = .background,
        toggle: @escaping (Int) -> Void,
    ) {
        self.days = days
        self.chosen = chosen
        self.today = today
        self.ground = ground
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
        DayRow(side: side, minGap: Self.minGap) {
            ForEach(days) { day in
                let isOn = chosen.contains(day.weekday)
                Button {
                    toggle(day.weekday)
                } label: {
                    // The circle's size is its share's, never its letter's.
                    Color.clear
                        .aspectRatio(1, contentMode: .fit)
                        .overlay {
                            Circle().fill(.pp(isOn ? .textPrimary : .pill))
                        }
                        .overlay {
                            Text(day.initial)
                                .font(.ppButton)
                                .minimumScaleFactor(0.5)
                                .lineLimit(1)
                                .foregroundStyle(.pp(isOn ? .background : Self.offInk))
                                .padding(Spacing.xxs)
                        }
                        // The ground's strip just inside the circle's edge, and the green ring
                        // just outside it, past the frame, taking no room: where the two meet is
                        // the edge every other circle has.
                        .overlay {
                            if day.weekday == today {
                                Circle()
                                    .strokeBorder(.pp(ground), lineWidth: Self.ringGap)
                                Circle()
                                    .strokeBorder(.pp(.accent), lineWidth: Self.ring)
                                    .padding(-Self.ring)
                            }
                        }
                        // The fill and the letter change quickly, as a switch's thumb.
                        .animation(.quickChange, value: isOn)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(DayPress())
                .accessibilityLabel(day.name)
                .accessibilityValue(day.weekday == today ? "Today" : "")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier("routine.day.\(day.weekday)")
            }
        }
        .sensoryFeedback(.switched, trigger: chosen)
    }
}

/// A day's press: dimmed at once and back on `.quickChange` (`keyPress`). The plain style's
/// release eased back over half a second, and carried the fill's change with it, so a tap read
/// slow.
private struct DayPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.keyPress(isPressed: configuration.isPressed)
    }
}

/// One row of circles, the first and last flush with the row's ends and equal gaps between:
/// each circle `side` across, or smaller where the row is too narrow for them `minGap` apart.
/// A view gets its circle's width and a gap's, half a gap to each side, so the whole row takes
/// taps, and draws its circle centered in it. Not `isRound`, it sets what goes under the circles,
/// each view centered under its own and the row as tall as the tallest.
struct DayRow: Layout {
    let side: CGFloat
    let minGap: CGFloat
    var isRound = true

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
        let diameter = diameter(in: width, count: subviews.count)
        guard !isRound else { return CGSize(width: width, height: diameter) }
        let share = ProposedViewSize(
            width: diameter + gap(in: width, count: subviews.count),
            height: nil,
        )
        return CGSize(
            width: width,
            height: subviews.map { $0.sizeThatFits(share).height }.max() ?? 0,
        )
    }

    private func gap(in width: CGFloat, count: Int) -> CGFloat {
        (width - diameter(in: width, count: count) * CGFloat(count)) / CGFloat(max(1, count - 1))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let diameter = diameter(in: bounds.width, count: subviews.count)
        let gap = gap(in: bounds.width, count: subviews.count)
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(
                    x: bounds.minX + CGFloat(index) * (diameter + gap) - gap / 2,
                    y: bounds.minY,
                ),
                proposal: ProposedViewSize(
                    width: diameter + gap,
                    height: isRound ? diameter : bounds.height,
                ),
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
