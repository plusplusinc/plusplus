#if os(watchOS)
import SwiftUI
import UIKit

/// The Watch's type, sized to its boards (2x pictures of a 211 by 257 pt screen) except the small
/// words, raised from the boards' 10 to 12 points to the smallest of Apple's watchOS styles (13,
/// 14, and 15 points), and scaled with the wrist's text size from there: each is a point size
/// read relative to a text style, so a larger text size on the Watch grows them all. At each
/// watch's own default text size the sizes are drawn as written.
public enum WatchType: CaseIterable, Sendable {
    /// The "++" over the idle and finished pages.
    case mark
    /// A page's title: the exercise's name, the workout's, "No workout running".
    case title
    /// A section's name as it starts, for a moment the largest words on the page.
    case sectionName
    /// A line of plain words under a title.
    case body
    /// The caption under the name, "Set 2 of 3": SF Mono.
    case caption
    /// The workout's name over the time page and the list: the caption's SF Mono, semibold.
    case heading
    /// The large figures and a count: bold SF Mono.
    case figure
    /// What a figure counts, under it: "reps", "lb".
    case unit
    /// A label over a count, "Rest", "Start in".
    case label
    /// A key's word, alone on its row.
    case key
    /// A key's word, two keys side by side, "Skip" and "+15", "Discard" and "Finish".
    case pairKey
    /// A row in the list page: its name, and its detail under it.
    case rowName
    case rowDetail
    /// The workout's time on the time page.
    case time

    var size: CGFloat {
        switch self {
        case .mark: 36
        case .title: 15
        case .sectionName: 32
        case .body: 15
        case .caption, .heading: 13
        case .figure: 48
        case .unit: 14
        case .label: 14
        case .key: 17
        case .pairKey: 14
        case .rowName: 14
        case .rowDetail: 14
        // The largest "00:00" fits on one line across the SE's 40 mm screen.
        case .time: 40
        }
    }

    var weight: Font.Weight {
        switch self {
        case .mark, .figure, .time: .bold
        case .title, .sectionName, .key, .pairKey, .rowName, .heading: .semibold
        case .caption: .medium
        case .body, .unit, .label, .rowDetail: .regular
        }
    }

    var design: Font.Design {
        switch self {
        case .mark, .caption, .heading, .figure, .time: .monospaced
        default: .default
        }
    }

    var textStyle: Font.TextStyle {
        switch self {
        case .mark, .figure, .time: .largeTitle
        case .title, .sectionName, .key, .rowName: .headline
        case .pairKey: .body
        case .body, .unit, .label, .rowDetail, .caption, .heading: .footnote
        }
    }
}

extension View {
    /// `Text("Rest").ppWatchFont(.label)`: the Watch's type, never a size at the call site. A
    /// `scale` under 1 shrinks it to fit, as figures too wide for the screen do, all by the same.
    public func ppWatchFont(_ type: WatchType, scale: CGFloat = 1) -> some View {
        modifier(WatchFont(type: type, scale: scale))
    }
}

private struct WatchFont: ViewModifier {
    let type: WatchType
    let scale: CGFloat
    @ScaledMetric private var size: CGFloat

    init(type: WatchType, scale: CGFloat) {
        self.type = type
        self.scale = scale
        _size = ScaledMetric(wrappedValue: type.size, relativeTo: type.textStyle)
    }

    func body(content: Content) -> some View {
        content.font(.system(size: size * scale, weight: type.weight, design: type.design))
    }
}

extension View {
    /// Digits in the Watch's type with the room above their tops and under their baseline cut
    /// away, so the frame is the digits' own height: figures centered between two edges look
    /// centered, with no line's leading above them. For one line with no descenders: the
    /// figures and counts, and the word over a count, "Rest".
    public func ppWatchDigits(_ type: WatchType, scale: CGFloat = 1) -> some View {
        modifier(WatchDigits(type: type, scale: scale))
    }
}

private struct WatchDigits: ViewModifier {
    let type: WatchType
    let scale: CGFloat
    @ScaledMetric private var size: CGFloat

    init(type: WatchType, scale: CGFloat) {
        self.type = type
        self.scale = scale
        _size = ScaledMetric(wrappedValue: type.size, relativeTo: type.textStyle)
    }

    func body(content: Content) -> some View {
        DigitsOnly(capHeight: capHeight) {
            content.font(.system(size: size * scale, weight: type.weight, design: type.design))
        }
    }

    /// The height of the digits' tops over their baseline, the font's cap height.
    private var capHeight: CGFloat {
        let weight: UIFont.Weight = type.weight == .bold ? .bold : .regular
        let font = type.design == .monospaced
            ? UIFont.monospacedSystemFont(ofSize: size * scale, weight: weight)
            : UIFont.systemFont(ofSize: size * scale, weight: weight)
        return font.capHeight
    }
}

extension View {
    /// Text with the room under its last baseline cut away, so what is centered under it is
    /// centered by its ink, and the room under it is measured from its ink. For words with no
    /// descenders: "4 of 18 sets" over the heart rate, "2 of 3" over the set's figures, "sets done
    /// in 08:03" over Finish.
    public func ppWatchCutBelowBaseline() -> some View {
        OnBaseline { self }
    }
}

/// Its text as tall as its last baseline.
private struct OnBaseline: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let dimensions = text.dimensions(in: proposal)
        return CGSize(width: dimensions.width, height: dimensions[.lastTextBaseline])
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
}

/// Its one line of text as tall as `capHeight`, from its first baseline up.
private struct DigitsOnly: Layout {
    let capHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let width = text.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).width
        return CGSize(width: width, height: capHeight)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        guard let text = subviews.first else { return }
        let free = ProposedViewSize(width: proposal.width, height: nil)
        let above = text.dimensions(in: free)[.firstTextBaseline] - capHeight
        text.place(at: CGPoint(x: bounds.minX, y: bounds.minY - above), proposal: free)
    }
}
#endif
