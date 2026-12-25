import SwiftUI

/// What of a page's exercises is on the screen, for its chart to light their part of the line
/// (`HeartRateChart`): from `top` to `bottom`, each counted in rows down the list, so 2.25 is a
/// quarter into the third. `blend`, from 0 to 1, is how much of that applies: at 0, as at the top
/// of the page, the whole line is lit.
nonisolated struct RowsOnScreen: Equatable {
    var top: Double
    var bottom: Double
    var blend: Double

    static let all = Self(top: 0, bottom: 0, blend: 0)
}

/// `RowsOnScreen` as the page scrolls. Only the chart's mask reads it, so a scroll redraws that
/// and nothing else of the page.
@Observable
final class HeartRateLight {
    private(set) var rows = RowsOnScreen.all

    func show(_ rows: RowsOnScreen) {
        // An equal one would still redraw the mask.
        if self.rows != rows {
            self.rows = rows
        }
    }
}

/// A workout's line measured along its exercises, each one's stretches after the last one's in
/// the list's order: a place along it moves on smoothly from one row's to the next one's, though
/// a superset's exercises, done by turns, each have several stretches.
nonisolated struct HeartRatePath: Equatable {
    private let exercises: [HeartRateTrace.Exercise]
    /// How far along each starts, and at the end how long it all is.
    private let starts: [Double]

    var length: Double {
        starts[starts.count - 1]
    }

    init(_ exercises: [HeartRateTrace.Exercise]) {
        var exercises = exercises
        // What follows the last one done is part of it, so all of the line is someone's.
        let ends = exercises.map { $0.stretches.last?.upperBound ?? 0 }
        if let end = ends.max(), end > 0, let last = ends.firstIndex(of: end) {
            var stretches = exercises[last].stretches
            let stretch = stretches.removeLast()
            stretches.append(stretch.lowerBound ... max(end, 1))
            exercises[last] = .init(id: exercises[last].id, stretches: stretches)
        }
        self.exercises = exercises
        starts = exercises.reduce(into: [0]) { starts, exercise in
            starts.append(starts[starts.count - 1] + exercise.stretches.map(\.length).reduce(0, +))
        }
    }

    /// How far along `row` rows down the list is.
    func place(ofRow row: Double) -> Double {
        let index = min(max(Int(row), 0), exercises.count)
        guard index < exercises.count else { return length }
        return starts[index] + (starts[index + 1] - starts[index]) * (row - Double(index))
    }

    /// From where to where along it the exercise `id` is.
    func span(of id: String?) -> ClosedRange<Double>? {
        exercises.firstIndex { $0.id == id }.map { starts[$0] ... starts[$0 + 1] }
    }

    /// From where to where along it is lit for `rows`.
    func span(of rows: RowsOnScreen) -> (from: Double, to: Double) {
        (
            place(ofRow: rows.top) * rows.blend,
            length + (place(ofRow: rows.bottom) - length) * rows.blend,
        )
    }

    /// The stretches of the workout from one place along it to another, joined up where they meet;
    /// all of it where it is no one's.
    func stretches(from: Double, to: Double) -> [ClosedRange<Double>] {
        guard length > 0 else { return [0 ... 1] }
        var start = 0.0
        var found: [ClosedRange<Double>] = []
        for stretch in exercises.flatMap(\.stretches) {
            let (one, other) = (max(from - start, 0), min(to - start, stretch.length))
            start += stretch.length
            if one < other {
                // All the way to its end is exactly there, whatever the sums rounded off.
                let isWhole = stretch.length - other < 1e-9
                let end = isWhole ? stretch.upperBound : stretch.lowerBound + other
                found.append(stretch.lowerBound + one ... end)
            }
        }
        return found.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { joined, stretch in
            if let last = joined.last, stretch.lowerBound - last.upperBound < 1e-9 {
                joined[joined.count - 1] = last.lowerBound ... max(
                    last.upperBound,
                    stretch.upperBound,
                )
            } else {
                joined.append(stretch)
            }
        }
    }

    /// The exercise that drove the line at `time`, from 0 to 1, or the nearest to it.
    func exercise(at time: Double) -> String? {
        exercises.filter { !$0.stretches.isEmpty }.min { one, other in
            one.distance(to: time) < other.distance(to: time)
        }?.id
    }
}

extension HeartRateTrace.Exercise {
    fileprivate nonisolated func distance(to time: Double) -> Double {
        stretches.map { max($0.lowerBound - time, time - $0.upperBound, 0) }.min() ?? .infinity
    }
}

extension ClosedRange<Double> {
    fileprivate nonisolated var length: Double {
        upperBound - lowerBound
    }
}

/// The lit part of a chart's plot, top to bottom: `picked`'s, or with none, the rows' on the
/// screen. From one to the other, and from one picked to the next, its edges glide in the change's
/// animation, wherever a scroll has the rows meanwhile.
nonisolated struct HeartRateLitShape: Shape {
    let path: HeartRatePath
    let rows: RowsOnScreen
    /// How much it is the picked one's, and its edges in that measure, so none is as good as any.
    private var picked: AnimatablePair<Double, AnimatablePair<Double, Double>>

    init(_ path: HeartRatePath, rows: RowsOnScreen, picked: String?) {
        self.path = path
        self.rows = rows
        self.picked = path.span(of: picked).map { span in
            AnimatablePair(1, AnimatablePair(span.lowerBound, span.upperBound))
        } ?? .zero
    }

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { picked }
        set { picked = newValue }
    }

    /// Past the line's ends, so neither is cut.
    private static let spare = Spacing.sm

    var stretches: [ClosedRange<Double>] {
        let shown = path.span(of: rows)
        let rest = 1 - picked.first
        return path.stretches(
            from: shown.from * rest + picked.second.first,
            to: shown.to * rest + picked.second.second,
        )
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            for stretch in stretches {
                let from = rect.point(CGPoint(x: stretch.lowerBound, y: 0)).x
                let to = rect.point(CGPoint(x: stretch.upperBound, y: 0)).x
                let start = stretch.lowerBound <= 0 ? rect.minX - Self.spare : from
                let end = stretch.upperBound >= 1 ? rect.maxX + Self.spare : to
                path.addRect(CGRect(
                    x: start,
                    y: rect.minY - Self.spare,
                    width: end - start,
                    height: rect.height + 2 * Self.spare,
                ))
            }
        }
    }
}
