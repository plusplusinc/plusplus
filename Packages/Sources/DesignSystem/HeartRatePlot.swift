import SwiftUI

/// The line, its dots, and its highest and lowest, in the room `insets` leave.
struct HeartRatePlot: View {
    let trace: HeartRateTrace
    let lit: String?
    let picked: HeartRateTrace.Mark.ID?
    /// How much its highest and lowest show, from 0 to 1.
    let extremes: Double
    let insets: EdgeInsets

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    /// At once under a finger, to keep up with it.
    private var fade: Animation? {
        reduceMotion || picked != nil ? nil : .fade
    }

    /// What isn't lit, while something is.
    private var dim: Double {
        contrast == .increased ? 0.6 : 0.35
    }

    var body: some View {
        ZStack {
            HeartRateShape(runs: trace.runs)
                .stroke(.pp(.rail), style: Self.stroke(2))
                .padding(insets)
                .animation(fade) { $0.opacity(lit == nil ? 1 : max(dim, 0.6)) }
            // Each always here, so only its fade moves and the line follows its room at once.
            ForEach(trace.exercises) { exercise in
                HeartRateShape(runs: HeartRateTrace.runs(trace.runs, in: exercise.stretches))
                    .stroke(.pp(.textPrimary), style: Self.stroke(3.5))
                    .padding(insets)
                    .animation(fade) { $0.opacity(lit == exercise.id ? 1 : 0) }
            }
            GeometryReader { proxy in
                let room = CGRect(origin: .zero, size: proxy.size)
                    .inset(by: insets)
                let radius = HeartRateMetrics.dot(of: trace.marks.count)
                let drawn = HeartRateDrawn(trace, width: proxy.size.width)
                if let mark = trace.marks.first(where: { $0.id == picked }),
                   let place = drawn.dots[mark.id]
                {
                    Rectangle()
                        .fill(.pp(.textSecondary))
                        .frame(width: 1, height: proxy.size.height)
                        .position(x: room.point(place).x, y: proxy.size.height / 2)
                }
                ForEach(trace.marks) { mark in
                    let isPicked = mark.id == picked
                    HeartRateDot(
                        radius: isPicked ? radius + 2.5 : radius,
                        opacity: lit == nil || lit == mark.exercise || isPicked ? 1 : dim,
                        fade: fade,
                    )
                    .position(room.point(drawn.dots[mark.id] ?? mark.place))
                    .zIndex(isPicked ? 2 : lit == mark.exercise ? 1 : 0)
                }
                if let newest = trace.newest {
                    Circle()
                        .fill(.red)
                        .frame(
                            width: 2 * HeartRateMetrics.newest,
                            height: 2 * HeartRateMetrics.newest,
                        )
                        .position(room.point(newest))
                        .zIndex(1)
                }
                HeartRateExtremes(insets: insets) {
                    extreme(trace.highest, at: drawn.highest, isOver: true)
                    if let lowest = trace.lowest {
                        extreme(lowest, at: drawn.lowest, isOver: false)
                    }
                }
                .opacity(extremes)
            }
        }
    }

    private func extreme(_ text: String, at place: CGPoint, isOver: Bool) -> some View {
        Text(text)
            .font(.ppCaptionNumber)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize()
            .layoutValue(
                key: HeartRateExtremes.Place.self,
                value: .init(place: place, isOver: isOver),
            )
    }

    private static func stroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

/// A set on the line, ringed in the screen's own color to part it from the line and its neighbors.
private struct HeartRateDot: View {
    let radius: CGFloat
    let opacity: Double
    let fade: Animation?

    var body: some View {
        let ring = HeartRateMetrics.ring
        ZStack {
            Circle().fill(.pp(.background))
            Circle().fill(.pp(.done))
                .padding(ring)
                .animation(fade) { $0.opacity(opacity) }
        }
        .frame(width: 2 * (radius + ring), height: 2 * (radius + ring))
    }
}

/// Puts the highest reading over its point on the line (`HeartRateDrawn`) and the lowest under
/// its own, clear of a dot there, each kept within the sides.
nonisolated struct HeartRateExtremes: Layout {
    struct Place: LayoutValueKey {
        static let defaultValue = Self(place: .zero, isOver: true)
        var place: CGPoint
        var isOver: Bool
    }

    let insets: EdgeInsets
    static let gap: CGFloat = 8

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews _: Subviews,
        cache _: inout (),
    ) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for subview in subviews {
            let value = subview[Place.self]
            let size = subview.sizeThatFits(.unspecified)
            let point = bounds.inset(by: insets).point(value.place)
            subview.place(
                at: CGPoint(
                    x: Self.leading(point.x, width: size.width, in: bounds.minX ... bounds.maxX),
                    y: value.isOver ? point.y - Self.gap - size.height : point.y + Self.gap,
                ),
                proposal: .unspecified,
            )
        }
    }

    /// Where a label `width` wide starts to be centered on `x`, or as near as `sides` allow.
    static func leading(_ x: CGFloat, width: CGFloat, in sides: ClosedRange<CGFloat>) -> CGFloat {
        max(min(x - width / 2, sides.upperBound - width), sides.lowerBound)
    }
}

private nonisolated struct HeartRateShape: Shape {
    let runs: [[CGPoint]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for run in runs where run.count > 1 {
            path.addLines(run.map(rect.point))
        }
        return path
    }
}

extension CGRect {
    /// A trace's place in it, its line's ends in from the sides by a dot's radius and ring, so a
    /// dot at either end is whole.
    fileprivate nonisolated func point(_ place: CGPoint) -> CGPoint {
        let side = HeartRateMetrics.dot(of: 0)
        return CGPoint(
            x: minX + side + place.x * (width - 2 * side),
            y: maxY - place.y * height,
        )
    }

    fileprivate nonisolated func inset(by insets: EdgeInsets) -> CGRect {
        CGRect(
            x: minX + insets.leading,
            y: minY + insets.top,
            width: max(width - insets.leading - insets.trailing, 0),
            height: max(height - insets.top - insets.bottom, 0),
        )
    }
}
