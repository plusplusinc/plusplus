import SwiftUI

/// A `DayGrid` of any number of weeks, a few of them in view: the weekday initials stay, and the
/// weeks scroll under them, resting on whole weeks. It starts on the last ones. `first` is the
/// week at the top of those in view: a scroll by hand writes it, and writing it scrolls there,
/// on the write's animation. Its height is `count` weeks', whatever height it is offered. Weeks
/// are made as they come into view, so years of them cost no more than a few.
public struct DayCalendar: View {
    private let initials: [String]
    private let weeks: [Date]
    private let count: Int
    @Binding private var first: Date?
    private let squares: (Date) -> [DayGrid.Square]

    /// `weeks` are the starts of each week, oldest first, and `squares` a week's seven days.
    public init(
        initials: [String],
        weeks: [Date],
        count: Int,
        first: Binding<Date?>,
        squares: @escaping (Date) -> [DayGrid.Square],
    ) {
        self.initials = initials
        self.weeks = weeks
        self.count = count
        _first = first
        self.squares = squares
    }

    public var body: some View {
        VStack(spacing: Spacing.sm) {
            DayGrid(initials: initials, weeks: [])
            // A hidden copy holds the room: a square's height comes from the width it is given.
            DayGrid(initials: [], weeks: Array(repeating: Self.blankWeek, count: count))
                .hidden()
                .overlay { scroll }
        }
    }

    private var scroll: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.sm) {
                ForEach(weeks, id: \.self) { week in
                    DayGrid(initials: [], weeks: [squares(week)])
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .scrollPosition(id: $first, anchor: .top)
        .defaultScrollAnchor(.bottom)
    }

    private static let blankWeek = (0 ..< 7).map { day in
        DayGrid.Square(
            id: Date(timeIntervalSinceReferenceDate: Double(day)),
            number: "",
            isDone: false,
            isToday: false,
            isShown: false,
            spoken: "",
        )
    }
}

#Preview {
    @Previewable @State var first: Date?
    let day: TimeInterval = 86400
    let weeks = (0 ..< 20).map { Date(timeIntervalSinceReferenceDate: Double($0) * 7 * day) }
    DayCalendar(
        initials: ["S", "M", "T", "W", "T", "F", "S"],
        weeks: weeks,
        count: 4,
        first: $first,
    ) { week in
        (0 ..< 7).map { index in
            DayGrid.Square(
                id: week.addingTimeInterval(Double(index) * day),
                number: "\(index + 1)",
                isDone: index.isMultiple(of: 3),
                isToday: false,
                isShown: true,
                spoken: "Day \(index)",
            )
        }
    }
    .padding()
    .background(Color.pp(.background))
}
