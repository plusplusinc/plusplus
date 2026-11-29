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
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            HeartMark(shown: shown)
                .imageScale(.small)
            HeartRateNumber(shown: shown, digits: "00")
        }
        .ppWatchFont(.caption)
        .fixedSize()
        .watchAnimation(WatchMotion.change, value: shown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HeartMark.spoken(shown))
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
        .accessibilityLabel(HeartMark.spoken(shown))
    }

    private var row: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HeartMark(shown: shown)
                .ppWatchFont(.title)
                .imageScale(.large)
            HeartRateNumber(shown: shown, digits: "00")
                .numberFont()
            if case .reading = shown {
                Text("bpm")
                    .ppWatchFont(.unit)
                    .foregroundStyle(Color.pp(.textSecondary))
                    .transition(HeartRateNumber.arrival)
            }
        }
        .lineLimit(1)
        .watchAnimation(WatchMotion.change, value: shown)
    }
}

extension View {
    /// The large number's face: seven tenths of the time's size, as drawn.
    fileprivate func numberFont() -> some View {
        ppWatchFont(.time, scale: 0.7)
    }
}

/// The number, in the font around it; waiting, three gray dots lighting in turn in the room of
/// `digits` (still with Reduce Motion and wrist down); with none, nothing, its room closing.
private struct HeartRateNumber: View {
    let shown: HeartRate.Shown
    let digits: String

    var body: some View {
        switch shown {
        case let .reading(beats):
            Text(verbatim: beats)
                .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
                .contentTransition(.numericText())
                .transition(Self.arrival)
        case .waiting:
            WaitingDots(digits: digits)
                .transition(.opacity)
        case .none:
            EmptyView()
        }
    }

    /// The number, and "bpm", coming in once the heart has mostly gone by where it moves aside
    /// for a number wider than the dots, as the phone's swap hands off; going with the swap.
    static let arrival = AnyTransition.asymmetric(
        insertion: .opacity.animation(
            WatchMotion.change.delay(SetMotion.roll * SetMotion.restHandOff),
        ),
        removal: .opacity,
    )
}

/// Three gray dots in the room of `digits`, on their baseline, lighting in turn while the
/// wrist is up and Reduce Motion is off. The effect is the dots' own, so it redraws nothing
/// around them.
private struct WaitingDots: View {
    let digits: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    var body: some View {
        Text(verbatim: digits)
            .hidden()
            .overlay(alignment: Self.onBaseline) {
                Image(systemName: "ellipsis")
                    .resizable()
                    .scaledToFit()
                    .padding(.horizontal, 1)
                    .alignmentGuide(.lastTextBaseline) { $0[.bottom] }
                    .foregroundStyle(Color.pp(.textSecondary))
                    .symbolEffect(
                        .variableColor.iterative,
                        isActive: !(reduceMotion || isWristDown || forcesDim),
                    )
                    // Still, all three are lit: wrist down they dim as the heart does.
                    .dimOpacity(up: 1, down: 0.5)
            }
    }

    private static let onBaseline = Alignment(horizontal: .center, vertical: .lastTextBaseline)
}

/// The heart: filled red with a fresh reading, a gray outline without one, read as "nothing
/// yet"; wrist down either dims to half. One heart, the fill fading over the outline in its
/// place, so a heart that moves as the number comes moves as one: the symbol's replace draws
/// the old symbol where it was and the new where it goes, two hearts for a frame.
private struct HeartMark: View {
    let shown: HeartRate.Shown

    var body: some View {
        let isFresh = if case .reading = shown {
            true
        } else {
            false
        }
        ZStack {
            Image(systemName: "heart")
                .foregroundStyle(Color.pp(.textSecondary))
                .opacity(isFresh ? 0 : 1)
            Image(systemName: "heart.fill")
                .foregroundStyle(Color.red)
                .opacity(isFresh ? 1 : 0)
        }
        .dimOpacity(up: 1, down: 0.5)
    }

    static func spoken(_ shown: HeartRate.Shown) -> String {
        switch shown {
        case let .reading(beats): String(localized: "Heart rate, \(beats) beats per minute")
        case .waiting: String(localized: "Heart rate, measuring")
        case .none: String(localized: "Heart rate, no reading")
        }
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
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}
