import DesignSystem
import SwiftUI
import WorkoutStore

/// The heart rate small, at the end of the set page's caption line, in the caption's size
/// (`HeartRate.Shown`): a red heart and the number in the primary color; waiting for the
/// workout's first reading, the heart's gray outline and three gray dots lighting in turn where
/// the number goes; with none, the outline alone. Wrist down the number goes gray as the
/// figures do, and the heart dims. VoiceOver reads "Heart rate, 124 beats per minute", "Heart
/// rate, measuring", or "Heart rate, no reading".
struct CaptionHeartRate: View {
    let shown: HeartRate.Shown

    var body: some View {
        let heart = HeartRateHeart(shown: shown)
            .imageScale(.small)
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            heart
            HeartRateNumber(shown: shown, heart: heart)
        }
        .ppWatchFont(.caption)
        .fixedSize()
        .modifier(HeartRateChange(shown: shown))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken)
    }
}

/// The heart rate large, in the time page's middle: a red heart, the number in the figures'
/// mono face, smaller than the workout's time, and "bpm" small and gray beside it; waiting, the
/// gray outline and the dots, no "bpm"; with none, the outline alone.
struct LargeHeartRate: View {
    let shown: HeartRate.Shown

    var body: some View {
        // The number's line, empty, holds the row's height and the heart's place in it as the
        // number comes and goes.
        ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
            Text(verbatim: "0")
                .numberFont()
                .hidden()
                .frame(width: 0)
            row
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shown.spoken)
    }

    private var row: some View {
        let heart = HeartRateHeart(shown: shown)
            .ppWatchFont(.title)
            .imageScale(.large)
        return HStack(alignment: .firstTextBaseline, spacing: 6) {
            heart
            HeartRateNumber(shown: shown, heart: heart)
                .numberFont()
            if shown.isReading {
                Text("bpm")
                    .ppWatchFont(.unit)
                    .foregroundStyle(Color.pp(.textSecondary))
                    .modifier(ArrivesAfterHeart())
            }
        }
        .lineLimit(1)
        // Smaller where a larger text size or Bold Text would cut "128" to "1…".
        .minimumScaleFactor(0.5)
        .modifier(HeartRateChange(shown: shown))
    }
}

extension View {
    /// The large number's face: seven tenths of the time's size, as drawn.
    fileprivate func numberFont() -> some View {
        ppWatchFont(.time, scale: 0.7)
    }
}

extension HeartRate.Shown {
    /// How many digits wide the number shows: its own, the waiting dots' room, or none.
    var digits: Int {
        switch self {
        case let .reading(beats, _): beats.count
        case .waiting: WaitingRoom.digits.count
        case .noReading: 0
        }
    }

    var isReading: Bool {
        rate != nil
    }

    var spoken: String {
        switch self {
        case let .reading(beats, _): String(localized: "Heart rate, \(beats) beats per minute")
        case .waiting: String(localized: "Heart rate, measuring")
        case .noReading: String(localized: "Heart rate, no reading")
        }
    }

    /// The beats a minute the heart beats at; nil with no reading.
    var rate: Int? {
        if case let .reading(_, beats) = self {
            beats
        } else {
            nil
        }
    }
}

/// A change of what the heart rate shows, animated as the page's changes are; at once with
/// Reduce Motion, so the heart does not slide and the number does not roll.
private struct HeartRateChange: ViewModifier {
    let shown: HeartRate.Shown
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.watchAnimation(reduceMotion ? nil : WatchMotion.change, value: shown)
    }
}

/// The number, in the font around it; waiting, three gray dots lighting in turn, centered on
/// `heart`, the one beside it (`WaitingDots`), still and dim wrist down as the heart is; with
/// none, nothing, its room closing.
private struct HeartRateNumber<Heart: View>: View {
    let shown: HeartRate.Shown
    let heart: Heart
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch shown {
        case let .reading(beats, _):
            Text(verbatim: beats)
                .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
                .contentTransition(reduceMotion ? .identity : .numericText())
                .modifier(ArrivesAfterHeart())
        case .waiting:
            WaitingDots(beside: heart)
                .stillWristDown()
                .transition(.opacity)
        case .noReading:
            EmptyView()
        }
    }
}

/// The number, and "bpm", coming in after the heart, as on the phone (`arrivesAfterHeart`).
/// Wrist down, at once, as the page's other changes are.
private struct ArrivesAfterHeart: ViewModifier {
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    func body(content: Content) -> some View {
        content.transition(isWristDown || forcesDim ? .identity : .arrivesAfterHeart)
    }
}

/// The phone's heart (`HeartMark`): filled red with a fresh reading, beating at it, a gray
/// outline without one; wrist down either dims to half, and it doesn't beat.
private struct HeartRateHeart: View {
    let shown: HeartRate.Shown

    var body: some View {
        HeartMark(isFilled: shown.isReading, rate: shown.rate)
            .stillWristDown()
    }
}

/// Wrist down, dimmed to half and still: the heart not beating, the waiting dots all lit.
private struct StillWristDown: ViewModifier {
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    func body(content: Content) -> some View {
        content
            .environment(\.heartsBeat, !(isWristDown || forcesDim))
            .dimOpacity(up: 1, down: 0.5)
    }
}

extension View {
    fileprivate func stillWristDown() -> some View {
        modifier(StillWristDown())
    }
}

/// The time page's progress: one bar the set page's bars' height, filled purple by the share of
/// sets done over their gray, and the count under it, "5 of 13 sets", read to VoiceOver as one,
/// "5 of 13 sets done".
struct SetsDoneBar: View {
    let share: Double
    let count: String
    let spoken: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule()
                .fill(Color.pp(.toDo))
                .frame(height: 3)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.pp(.done))
                            .frame(width: proxy.size.width * share)
                    }
                }
                .watchAnimation(WatchMotion.change, value: share)
            Text(count)
                .ppWatchFont(.caption)
                .foregroundStyle(Color.pp(.textSecondary))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                // It has no descenders, so the heart rate under it centers by its ink.
                .ppWatchCutBelowBaseline()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
