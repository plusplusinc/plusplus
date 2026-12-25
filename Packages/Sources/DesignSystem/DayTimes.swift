#if os(iOS)
import SwiftUI

/// A time on two lines, "6:00" in SF Mono over a small "PM", or on one on a 24-hour clock. Where
/// it is too wide it shrinks, both lines alike, and by as much whatever the time, so a row of
/// them is one size: the ones of four characters take the room of five.
struct ClockText: View {
    /// Nil keeps a time's room.
    let time: ClockTime?
    var color = ColorToken.textPrimary
    var periodColor = ColorToken.textSecondary
    @Environment(\.locale) private var locale

    /// 12:55 PM, as wide and as tall as any time: the room each takes.
    static let widest = 12 * 60 + 55

    /// The longest a time is: "12:55".
    private static let longest = 5
    /// The least it shrinks to: at the largest text size, seven across the narrowest phone.
    private static let leastScale = 0.2

    var body: some View {
        lines(of: ClockTime(minutes: Self.widest, locale: locale))
            .hidden()
            .overlay {
                if let time {
                    lines(of: time)
                }
            }
    }

    private func lines(of time: ClockTime) -> some View {
        // Half a digit at each end for each character short, so the time stays centered.
        let pad = Text(verbatim: String(
            repeating: "0",
            count: max(0, Self.longest - time.time.count),
        ))
        .font(.ppRowDetailNumber.weight(.medium).scaled(by: 0.5))
        .foregroundStyle(.clear)
        let digits = Text(verbatim: time.time)
            .font(.ppRowDetailNumber.weight(.medium))
            .foregroundStyle(.pp(color))
        let line = Text("\(pad)\(digits)\(pad)")
        return Group {
            if let period = time.period {
                let small = Text(verbatim: period)
                    .font(.ppCaption)
                    .foregroundStyle(.pp(periodColor))
                Text("\(line)\n\(small)")
            } else {
                line
            }
        }
        .multilineTextAlignment(.center)
        .lineLimit(time.period == nil ? 1 : 2)
        .minimumScaleFactor(Self.leastScale)
    }
}

/// Under Routine's day toggles, when each training day's workout starts (`ClockText`), centered
/// under its circle, with nothing under a day off; or, where no day has a time, "+ Add a time"
/// in the middle. It is one button, at least 44 pt tall, that opens the times' sheet, and it
/// stands as tall whatever it shows, so a time comes and goes, fading, and nothing moves.
///
/// The times grow with the text only as far as seven across allow, as the circles do; held, the
/// button shows them large. VoiceOver reads each day with its time.
public struct DayTimes: View {
    private let days: [DayToggles.Day]
    private let times: [Int: ClockTime]
    private let open: () -> Void
    @ScaledMetric(relativeTo: .body) private var side = DayToggles.side

    /// `days` are the toggles', and `times` those that show, by weekday number.
    public init(
        days: [DayToggles.Day],
        times: [Int: ClockTime],
        open: @escaping () -> Void,
    ) {
        self.days = days
        self.times = times
        self.open = open
    }

    public var body: some View {
        Button(action: open) {
            ZStack {
                DayRow(side: side, minGap: DayToggles.minGap, isRound: false) {
                    ForEach(days) { day in
                        ZStack {
                            ClockText(time: nil)
                            if let time = times[day.weekday] {
                                ClockText(time: time).transition(.opacity)
                            }
                        }
                        .padding(.horizontal, Spacing.xxs)
                        .frame(maxWidth: .infinity)
                    }
                }
                add
                    .opacity(times.isEmpty ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: Touch.minimum)
            .contentShape(.rect)
            .animation(.quickChange, value: times)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(times.isEmpty ? "Add a time" : "Time")
        .accessibilityValue(spoken)
        .accessibilityShowsLargeContentViewer {
            Text(times.isEmpty ? "Add a time" : spoken)
        }
    }

    private var add: some View {
        HStack(spacing: Spacing.sm) {
            Image(systemName: "plus")
                .fontWeight(.semibold)
                .foregroundStyle(.pp(.accentThin))
            Text("Add a time")
                .foregroundStyle(.pp(.textPrimary))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .font(.ppWorkoutName)
    }

    private var spoken: String {
        days.compactMap { day in times[day.weekday].map { "\(day.name) \($0.whole)" } }
            .joined(separator: ", ")
    }
}

#Preview {
    @Previewable @State var chosen: Set = [2, 3, 5, 6, 7]
    let days = DayToggles.week(in: .current)
    VStack(spacing: Spacing.sm) {
        DayToggles(days: days, chosen: chosen, today: 5) { chosen.formSymmetricDifference([$0]) }
        DayTimes(
            days: days,
            times: chosen.reduce(into: [:]) {
                $0[$1] = ClockTime(minutes: $1 == 3 ? ClockText.widest : 1080, locale: .current)
            },
        ) { }
        DayTimes(days: days, times: [:]) { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity)
    .background(Color.pp(.background))
}
#endif
