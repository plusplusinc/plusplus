import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The current exercise's numbers, large, side by side: each in bold SF Mono at
/// `CurrentFigure.size`, with what it counts under it in a quiet caption, "reps", "lb/side",
/// "seconds". Two fixed, equal halves of the text column (`FigureHalves`), so the second figure
/// starts at the same place on every set and exercise; one figure takes the first half. Where a
/// figure can't fit its half even shrunk a little, they stack.
///
/// At the accessibility sizes, one over the other, reps over weight, each at full size with its
/// unit beside it on its baseline, "10 reps", or under it where the two don't fit the width,
/// "lb/side" whole on its own line (`FigureRows`); no
/// chevrons, the number still opening the set on a tap (as drawn and picked 2026-12-23).
struct CurrentFigures: View {
    let figures: [RowFocus.Figure]
    /// Whether a figure that opens takes a tap: not while a wait has its place.
    var takesTaps = true

    @ScaledMetric(relativeTo: CurrentFigure.textStyle) private var size = CurrentFigure.size
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            FigureRows(gap: Spacing.sm, spacing: Spacing.lg) {
                ForEach(Array(figures.enumerated()), id: \.offset) { index, figure in
                    // Both publish the figure, so one button covers the number and its unit.
                    number(figure, leastScale: Self.leastScaleOverOther)
                        .opensSet(figure, index, takesTaps: takesTaps)
                    Text(figure.unit)
                        .font(.ppFigureCaption)
                        .foregroundStyle(.pp(.textSecondary))
                        .opensSet(figure, index, takesTaps: takesTaps)
                }
            }
        } else {
            FigureHalves(spacing: Spacing.md) {
                ForEach(Array(figures.enumerated()), id: \.offset) { index, figure in
                    FigureStack(caption: figure.unit) {
                        ChevronBeside(gap: Spacing.xs) {
                            number(figure, leastScale: FigureHalves.leastScale)
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: size * Self.chevronShare, weight: .semibold))
                                .foregroundStyle(.pp(.rail))
                                .opacity(figure.opens ? 1 : 0)
                                .accessibilityHidden(true)
                                .fixedSize()
                                .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                                .clipped()
                        }
                    }
                    .opensSet(figure, index, takesTaps: takesTaps)
                }
            }
        }
    }

    private func number(_ figure: RowFocus.Figure, leastScale: CGFloat) -> some View {
        Text(figure.number)
            .font(.system(size: size, weight: .bold, design: .monospaced))
            .foregroundStyle(.pp(.textPrimary))
            .lineLimit(1)
            .minimumScaleFactor(leastScale)
            .figureBox(size: size)
            .modifier(BaselineMark())
    }

    /// The chevrons' type size against the digits': their glyph about half the digits' height.
    static let chevronShare: CGFloat = 0.32
    /// The least a figure shrinks to, one over the other, so a long one, "102.5", still shows
    /// whole: the whole width is its own, and nothing else gives way for it.
    static let leastScaleOverOther: CGFloat = 0.5
}

extension View {
    /// A figure that opens the set's sheet on a tap, where it opens and the figures take taps.
    fileprivate func opensSet(
        _ figure: RowFocus.Figure,
        _ index: Int,
        takesTaps: Bool,
    ) -> some View {
        setTarget(
            figure.opens && takesTaps ? .figure(index) : nil,
            spoken: figure.spoken,
            hint: String(localized: "Changes this set"),
        )
    }
}

/// Figures one over the other, `spacing` apart, two subviews a figure, its number and its unit:
/// the unit beside its number on their first baselines, `gap` after it, where the two fit the
/// width at full size; else under it, `gap` below, wrapped to the width, and the number shrunk
/// to fit it where it must. Each figure its own choice, so a short unit keeps the figures low:
/// "10 reps" over "20" with "lb/side" under it. A layout rather than a `VStack` of
/// `FigureLayout`s, which offers its number the height it is given, not its full size.
struct FigureRows: Layout {
    var gap: CGFloat
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        frames(proposal.width, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for (subview, (origin, offer)) in zip(subviews, frames(bounds.width, subviews).placed) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: offer,
            )
        }
    }

    private func frames(
        _ width: CGFloat?,
        _ subviews: Subviews,
    ) -> (placed: [(CGPoint, ProposedViewSize)], size: CGSize) {
        let pairs = stride(from: 0, to: subviews.count - 1, by: 2).map {
            (number: subviews[$0], unit: subviews[$0 + 1])
        }
        let widths = pairs.map {
            $0.number.sizeThatFits(.unspecified).width + gap
                + $0.unit.sizeThatFits(.unspecified).width
        }
        let width = width ?? (widths.max() ?? 0)
        var placed: [(CGPoint, ProposedViewSize)] = []
        var top: CGFloat = 0
        for (index, pair) in pairs.enumerated() {
            if index > 0 {
                top += spacing
            }
            let beside = widths[index] <= width
            let offer = beside ? ProposedViewSize.unspecified : ProposedViewSize(
                width: width,
                height: nil,
            )
            let number = pair.number.dimensions(in: offer)
            let unit = pair.unit.dimensions(in: offer)
            if beside {
                let baseline = max(number[.firstTextBaseline], unit[.firstTextBaseline])
                placed.append((
                    CGPoint(x: 0, y: top + baseline - number[.firstTextBaseline]),
                    offer,
                ))
                placed.append((
                    CGPoint(x: number.width + gap, y: top + baseline - unit[.firstTextBaseline]),
                    offer,
                ))
                top += max(
                    baseline - number[.firstTextBaseline] + number.height,
                    baseline - unit[.firstTextBaseline] + unit.height,
                )
            } else {
                placed.append((CGPoint(x: 0, y: top), offer))
                placed.append((CGPoint(x: 0, y: top + number.height + gap), offer))
                top += number.height + gap + unit.height
            }
        }
        return (placed, CGSize(width: width, height: top))
    }
}

/// A large number with chevrons beside it, saying a tap changes it. The chevrons take no room
/// of their own: the number is measured and placed as if alone, and the chevrons show only
/// where they fit beside it in the room offered, so they give way before the number would
/// shrink or the figures stack for them. Its subviews are the number, then the chevrons.
struct ChevronBeside: Layout {
    var gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let number = subviews[0].sizeThatFits(proposal)
        return CGSize(width: proposal.width ?? number.width, height: number.height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let offer = ProposedViewSize(width: bounds.width, height: proposal.height)
        let number = subviews[0].sizeThatFits(offer)
        subviews[0].place(at: bounds.origin, proposal: offer)
        let chevron = subviews[1].sizeThatFits(.unspecified)
        let fits = number.width + gap + chevron.width <= bounds.width
        subviews[1].place(
            at: CGPoint(x: bounds.minX + number.width + gap, y: bounds.minY + number.height / 2),
            anchor: .leading,
            proposal: ProposedViewSize(width: fits ? chevron.width : 0, height: nil),
        )
    }
}

/// A large number with what it counts under it, in a quiet caption: a figure, or a rest's
/// countdown over "rest".
struct FigureStack<Number: View>: View {
    let caption: String
    @ViewBuilder let number: Number

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            number
            Text(caption)
                .font(.ppFigureCaption)
                .foregroundStyle(.pp(.textSecondary))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

extension View {
    /// A large figure's number as tall as its digits, from their tops to their baseline, and
    /// drawn left by its digits' side bearing, so it sits on the column's edge as the name does
    /// and the caption under it is as close as it looks: the font's line box left about 19 pt
    /// over the digits and 18 under them at 76 pt.
    func figureBox(size: CGFloat) -> some View {
        #if canImport(UIKit)
        let font = UIFont.monospacedSystemFont(ofSize: size, weight: .bold)
        let over = font.ascender - font.capHeight
        let under = font.lineHeight - font.ascender
        #else
        let (over, under) = (CGFloat(0), CGFloat(0))
        #endif
        return padding(.top, -over)
            .padding(.bottom, -under)
            .padding(.leading, -size * CurrentFigure.bearing)
    }
}

/// Up to two figures, each in a fixed half of the width offered, `spacing` between the halves;
/// stacked, `spacing` apart, where any of them is wider than its half even at `leastScale`. A
/// layout, not `ViewThatFits`, which hung the app on this screen (`FigureLayout`).
struct FigureHalves: Layout {
    var spacing: CGFloat

    /// The least a figure's number shrinks to stay in its half, before the figures stack.
    static let leastScale: CGFloat = 0.75

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        frames(proposal.width, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let frames = frames(bounds.width, subviews)
        for (subview, (origin, offer)) in zip(subviews, frames.placed) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: offer,
            )
        }
    }

    private func frames(
        _ width: CGFloat?,
        _ subviews: Subviews,
    ) -> (placed: [(CGPoint, ProposedViewSize)], size: CGSize) {
        let ideal = subviews.map { $0.sizeThatFits(.unspecified).width }
        let width = width ?? (ideal.reduce(0, +) + spacing)
        let half = max((width - spacing) / 2, 0)
        if subviews.count <= 2, ideal.allSatisfy({ $0 * Self.leastScale <= half }) {
            let offer = ProposedViewSize(width: half, height: nil)
            let height = subviews.map { $0.sizeThatFits(offer).height }.max() ?? 0
            let placed = subviews.indices.map {
                (CGPoint(x: CGFloat($0) * (half + spacing), y: 0), offer)
            }
            return (placed, CGSize(width: width, height: height))
        }
        let offer = ProposedViewSize(width: width, height: nil)
        var placed: [(CGPoint, ProposedViewSize)] = []
        var y: CGFloat = 0
        for subview in subviews {
            if !placed.isEmpty {
                y += spacing
            }
            placed.append((CGPoint(x: 0, y: y), offer))
            y += subview.sizeThatFits(offer).height
        }
        return (placed, CGSize(width: width, height: y))
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.lg) {
        CurrentFigures(figures: [
            .init(number: "10", unit: "reps"),
            .init(number: "27.5", unit: "lb/side"),
        ])
        CurrentFigures(figures: [
            .init(number: "100", unit: "reps"),
            .init(number: "225", unit: "lb"),
        ])
        CurrentFigures(figures: [.init(number: "1:35", unit: "minutes per side")])
    }
    .padding()
    .background(Color.pp(.background))
}

/// Marks a text's last baseline for the held card (`CardMarks`).
private struct BaselineMark: ViewModifier {
    func body(content: Content) -> some View {
        content.overlay(alignment: Alignment(horizontal: .leading, vertical: .lastTextBaseline)) {
            Color.clear
                .frame(width: 0, height: 0)
                .anchorPreference(key: CardMarks.self, value: .center) {
                    CardMarks.Value(baselines: [$0])
                }
        }
    }
}
