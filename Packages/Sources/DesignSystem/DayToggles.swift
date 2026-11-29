import SwiftUI

/// Seven round toggles, one a day, in the order given: on, a cream fill and a dark letter; off,
/// the gray fill and a gray letter; today ringed. Each is 44 pt, scaling with the text, and no
/// wider than a seventh of the row, so the week stays on one line at every text size.
/// VoiceOver reads each day's full name, selected while on; a tap is a selection tick.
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
        HStack(spacing: 0) {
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
                        .frame(maxWidth: side, maxHeight: side)
                        .aspectRatio(1, contentMode: .fit)
                        .background(Circle().fill(.pp(isOn ? .textPrimary : .pill)))
                        .padding(Self.ringGap)
                        .overlay {
                            if day.weekday == today {
                                Circle().strokeBorder(.pp(.textPrimary), lineWidth: Self.ring)
                            }
                        }
                        .contentShape(.circle)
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
