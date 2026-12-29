#if os(iOS)
import SwiftUI

/// A workout's day and, after it, its length, "45 min", on one line of the bar, which has only the
/// room its buttons leave: where the two don't fit, the day says it `short`, then the length goes,
/// then the day is smaller.
/// Past the largest of the standard text sizes it grows no more, as the bar's own buttons don't.
public struct BarDay: View {
    private let day: FinishedDay
    private let short: FinishedDay
    private let length: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ day: FinishedDay, short: FinishedDay? = nil, length: String?) {
        self.day = day
        self.short = short ?? day
        self.length = length
    }

    public var body: some View {
        ViewThatFits(in: .horizontal) {
            row(day, length: length)
            row(short, length: length)
            row(short, length: nil)
            row(short, length: nil).dynamicTypeSize(...DynamicTypeSize.xLarge)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(height: Touch.minimum)
    }

    private func row(_ day: FinishedDay, length: String?) -> some View {
        DayAndLength(length: length) { day }
            .rollsCharacters(on: length, reduceMotion: reduceMotion)
    }
}

#Preview {
    VStack(alignment: .trailing) {
        ForEach([402.0, 240, 150], id: \.self) { width in
            BarDay(
                FinishedDay(
                    day: "",
                    spoken: "",
                    turnsTo: .coming("Wednesday, Dec 16, 6:00 PM"),
                    menu: WorkoutMenu(next: .notScheduled),
                ),
                short: FinishedDay(
                    day: "",
                    spoken: "",
                    turnsTo: .coming("Wednesday, Dec 16"),
                    menu: WorkoutMenu(next: .notScheduled),
                ),
                length: "45 min",
            )
            .frame(width: width, alignment: .trailing)
        }
    }
    .background(Color.pp(.background))
}
#endif
