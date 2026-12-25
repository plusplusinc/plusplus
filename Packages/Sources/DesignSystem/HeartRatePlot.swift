import SwiftUI

/// A running workout's line and its dots, in the room `insets` leave.
struct HeartRatePlot: View {
    let trace: HeartRateTrace
    let picked: HeartRateTrace.Mark.ID?
    /// Whether a finger is on it, with a line up and down through the set picked.
    let isTouched: Bool
    let insets: EdgeInsets

    var body: some View {
        ZStack {
            HeartRateShape(runs: trace.runs)
                .stroke(.pp(.rail), style: Self.stroke(HeartRateMetrics.line))
                .padding(insets)
            GeometryReader { proxy in
                let room = CGRect(origin: .zero, size: proxy.size)
                    .inset(by: insets)
                let radius = HeartRateMetrics.dot(of: trace.marks.count)
                let drawn = HeartRateDrawn(trace, width: room.width)
                if isTouched, let mark = trace.marks.first(where: { $0.id == picked }),
                   let place = drawn.dots[mark.id]
                {
                    Rectangle()
                        .fill(.pp(.textSecondary))
                        .frame(width: 1, height: proxy.size.height)
                        .position(x: room.point(place).x, y: proxy.size.height / 2)
                }
                ForEach(trace.marks) { mark in
                    let isPicked = mark.id == picked
                    HeartRateDot(radius: isPicked ? radius + 2.5 : radius)
                        .position(room.point(drawn.dots[mark.id] ?? mark.place))
                        .zIndex(isPicked ? 2 : 0)
                }
            }
        }
    }

    static func stroke(_ width: CGFloat) -> StrokeStyle {
        StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
    }
}

/// A place on the line, a set's in purple, ringed in the screen's own color to part it from the
/// line and its neighbors.
struct HeartRateDot: View {
    let radius: CGFloat
    var color = ColorToken.done

    var body: some View {
        let ring = HeartRateMetrics.ring
        ZStack {
            Circle().fill(.pp(.background))
            Circle().fill(.pp(color))
                .padding(ring)
        }
        .frame(width: 2 * (radius + ring), height: 2 * (radius + ring))
    }
}

nonisolated struct HeartRateShape: Shape {
    let runs: [[CGPoint]]
    /// How far in from the sides its ends are.
    var side = HeartRateMetrics.dot(of: 0)

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for run in runs where run.count > 1 {
            path.addLines(run.map { rect.point($0, side: side) })
        }
        return path
    }
}

extension CGRect {
    /// A trace's place in it, its line's ends in from the sides by a dot's radius and ring, so a
    /// dot at either end is whole, or by `side`.
    nonisolated func point(
        _ place: CGPoint,
        side: CGFloat = HeartRateMetrics.dot(of: 0),
    ) -> CGPoint {
        CGPoint(
            x: minX + side + place.x * (width - 2 * side),
            y: maxY - place.y * height,
        )
    }

    nonisolated func inset(by insets: EdgeInsets) -> CGRect {
        CGRect(
            x: minX + insets.leading,
            y: minY + insets.top,
            width: max(width - insets.leading - insets.trailing, 0),
            height: max(height - insets.top - insets.bottom, 0),
        )
    }
}
