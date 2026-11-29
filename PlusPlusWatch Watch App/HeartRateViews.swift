import DesignSystem
import SwiftUI

/// The heart rate small, at the end of the set page's caption line: a red heart and the number,
/// in the caption's size, the number in the primary color; with no fresh reading (`beats` nil),
/// the heart's gray outline alone. Wrist down the number goes gray as the figures do, and the
/// heart dims. VoiceOver reads "Heart rate, 124 beats per minute", or "Heart rate, no reading".
struct CaptionHeartRate: View {
    let beats: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            HeartMark(isFresh: beats != nil)
                .ppWatchFont(.caption)
                .imageScale(.small)
            if let beats {
                Text(verbatim: beats)
                    .ppWatchFont(.caption)
                    .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HeartMark.spoken(beats))
    }
}

/// The heart rate large, in the time page's middle: a red heart, the number in the figures'
/// mono face, smaller than the workout's time, and "bpm" small and gray beside it; with no fresh
/// reading, the heart's gray outline alone.
struct LargeHeartRate: View {
    let beats: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            HeartMark(isFresh: beats != nil)
                .ppWatchFont(.title)
                .imageScale(.large)
            if let beats {
                Text(verbatim: beats)
                    // Seven tenths of the time's size, as drawn.
                    .ppWatchFont(.time, scale: 0.7)
                    .dimForeground(.pp(.textPrimary), dimmed: .pp(.textSecondary))
                    .contentTransition(.numericText())
                    .watchAnimation(WatchMotion.change, value: beats)
                Text("bpm")
                    .ppWatchFont(.unit)
                    .foregroundStyle(Color.pp(.textSecondary))
            }
        }
        .lineLimit(1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HeartMark.spoken(beats))
    }
}

/// The heart: filled red with a fresh reading, a gray outline without one, read as "nothing
/// yet"; wrist down either dims to half.
private struct HeartMark: View {
    let isFresh: Bool

    var body: some View {
        Image(systemName: isFresh ? "heart.fill" : "heart")
            .foregroundStyle(isFresh ? Color.red : Color.pp(.textSecondary))
            .dimOpacity(up: 1, down: 0.5)
    }

    static func spoken(_ beats: String?) -> String {
        if let beats {
            String(localized: "Heart rate, \(beats) beats per minute")
        } else {
            String(localized: "Heart rate, no reading")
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
