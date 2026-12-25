import SwiftUI

/// What the line down a finished workout's list says (`HeartRateList`): how fast each exercise
/// had the heart, and each of its sets, from 0, the slowest, to 1.
public nonisolated struct HeartRateSideTrace: Equatable, Sendable {
    public struct Exercise: Equatable, Sendable {
        let id: String
        let level: Double
        let sets: [Set]

        public init(id: String, level: Double, sets: [Set]) {
            self.id = id
            self.level = level
            self.sets = sets
        }
    }

    public struct Set: Equatable, Sendable {
        /// Its place in its exercise's own list, from 0 (`View.heartRateSet(_:)`).
        let index: Int
        let level: Double
        /// How far the heart slowed since the set before, where it did.
        let dip: Double?

        public init(index: Int, level: Double, dip: Double?) {
            self.index = index
            self.level = level
            self.dip = dip
        }
    }

    /// In the list's order, less those with no heart rate, which the line passes by.
    let exercises: [Exercise]

    public init(_ exercises: [Exercise]) {
        self.exercises = exercises
    }
}

/// The line's measures, in points from the screen's leading edge: fixed, whatever the text size.
nonisolated enum HeartRateSide {
    /// Where the line is slowest, in line with the page's words over the list, and fastest.
    static let slowest = Spacing.md
    static let fastest: CGFloat = 44
    /// Where the rows' card starts, clear of the fastest dot, and their words.
    static let card: CGFloat = 52
    static let words = card + Spacing.sm
    static let dot: CGFloat = 5
    static let ring: CGFloat = 2
    static let line: CGFloat = 2.5
}

/// A finished workout's exercises (`ExerciseRow`), the heart rate through them drawn down the
/// leading side: a line farther from the edge the faster the heart was, with a purple dot level
/// with each exercise, and a faint fill to the edge. It says nothing in numbers; the rows and the
/// chart do. It follows the list, not the clock: a superset's exercises, done by turns, are each
/// one dot, one under the other as their rows are.
///
/// As one opens, the line stretches with it: each set's dot goes down with what opens until it is
/// level with its own row, and the line dips between two as far as the heart slowed there. All of
/// it is worked out from where the rows are in each frame, so no dot is anywhere its row isn't.
///
/// With no `trace` the rows have the page's whole width. VoiceOver skips the line: each row says
/// its own.
public struct HeartRateList<Rows: View>: View {
    private let trace: HeartRateSideTrace?
    private let rows: Rows

    public init(_ trace: HeartRateSideTrace?, @ViewBuilder rows: () -> Rows) {
        self.trace = trace
        self.rows = rows()
    }

    public var body: some View {
        FoldStack { rows }
            .padding(.leading, trace == nil ? Spacing.md : HeartRateSide.words)
            .padding(.trailing, Spacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .backgroundPreferenceValue(ExercisePlaces.self) { places in
                if let trace {
                    GeometryReader { proxy in
                        let line = HeartRateSideLine(trace, in: places.mapValues { place in
                            .init(place, in: proxy)
                        })
                        HeartRateSideDrawing(line)
                            // Another line, not this one moved.
                            .id(line.dots)
                    }
                    .frame(width: HeartRateSide.card)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .flipsForRightToLeftLayoutDirection(true)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
    }
}

/// Where each exercise's row and what it has open are.
struct ExercisePlaces: PreferenceKey {
    struct Place {
        var row: Anchor<CGRect>?
        var header: Anchor<CGPoint>?
        /// What shows of what is open, and all of it.
        var fold: Anchor<CGRect>?
        var opened: Anchor<CGRect>?
        var sets: [Int: Anchor<CGPoint>] = [:]
    }

    static let defaultValue: [String: Place] = [:]

    static func reduce(value: inout [String: Place], nextValue: () -> [String: Place]) {
        value.merge(nextValue()) { one, other in
            Place(
                row: one.row ?? other.row,
                header: one.header ?? other.header,
                fold: one.fold ?? other.fold,
                opened: one.opened ?? other.opened,
                sets: one.sets.merging(other.sets) { first, _ in first },
            )
        }
    }
}

extension View {
    /// Tells a `HeartRateList` where this part of the exercise `id`'s row is.
    func tellsPlace<Value>(
        _ part: WritableKeyPath<ExercisePlaces.Place, Anchor<Value>?>,
        _ source: Anchor<Value>.Source,
        of id: String,
    ) -> some View {
        transformAnchorPreference(key: ExercisePlaces.self, value: source) { places, anchor in
            places[id, default: .init()][keyPath: part] = anchor
        }
    }

    /// This is the row of its exercise's set `index`, from 0, for the line to put its dot level
    /// with.
    public func heartRateSet(_ index: Int) -> some View {
        modifier(HeartRateSetPlace(index: index))
    }
}

private struct HeartRateSetPlace: ViewModifier {
    let index: Int

    @Environment(\.exerciseInScroll) private var exercise

    func body(content: Content) -> some View {
        content.transformAnchorPreference(key: ExercisePlaces.self, value: .center) {
            if let exercise {
                $0[exercise, default: .init()].sets[index] = $1
            }
        }
    }
}

/// The points the line goes through, down from the list's top.
nonisolated struct HeartRateSideLine: Equatable {
    /// Where one exercise's row is, down from the list's top.
    struct Row: Equatable {
        var center: CGFloat
        var foot: CGFloat
        /// How much of what it opens shows, from 0 to 1, and where that will end.
        var openness: CGFloat = 0
        var openedFoot: CGFloat = 0
        /// Its sets' rows, wherever they are, shown yet or not.
        var sets: [Int: CGFloat] = [:]
    }

    struct Point: Equatable {
        var level: Double
        var y: Double
    }

    private(set) var points: [Point] = []
    /// Which of them are dots.
    private(set) var dots: [Bool] = []

    init(_ trace: HeartRateSideTrace, in rows: [String: Row]) {
        // In from the edge, and out to it at the last row's foot.
        add(0, at: 0)
        for exercise in trace.exercises {
            if let row = rows[exercise.id] {
                add(exercise, in: row)
            }
        }
        add(0, at: rows.values.map(\.foot).max() ?? 0)
    }

    /// A set's dot on its way to its row, at `end`.
    private struct Dot {
        let level: Double
        let y: CGFloat
        let end: CGFloat
    }

    private mutating func add(_ level: Double, at y: CGFloat, isDot: Bool = false) {
        points.append(Point(level: level, y: y))
        dots.append(isDot)
    }

    /// Shut, its sets are all at its center, at its own level. As it opens, each goes down with
    /// the foot of what shows and stays where it meets its own row.
    private mutating func add(_ exercise: HeartRateSideTrace.Exercise, in row: Row) {
        let edge = row.center + max(row.openedFoot - row.center, 0) * row.openness
        var last: Dot?
        for set in exercise.sets {
            let end = row.openness > 0 ? row.sets[set.index] ?? row.center : row.center
            let y = min(end, max(edge, row.center))
            let share = end > row.center ? (y - row.center) / (end - row.center) : 0
            let level = exercise.level + (set.level - exercise.level) * share
            if let dip = set.dip {
                let before = last ?? Dot(level: level, y: y, end: end)
                // As deep as the two dots are apart.
                let apart = end > before.end ? (y - before.y) / (end - before.end) : 0
                let between = (before.level + level) / 2
                add(between + (dip - between) * apart, at: (before.y + y) / 2)
            }
            add(level, at: y, isDot: true)
            last = Dot(level: level, y: y, end: end)
        }
    }
}

extension HeartRateSideLine.Row {
    init(_ place: ExercisePlaces.Place, in proxy: GeometryProxy) {
        let row = place.row.map { proxy[$0] } ?? .zero
        self.init(center: place.header.map { proxy[$0].y } ?? row.midY, foot: row.maxY)
        if let fold = place.fold.map({ proxy[$0] }),
           let opened = place.opened.map({ proxy[$0] }), opened.height > 0
        {
            openness = min(max(fold.height / opened.height, 0), 1)
            openedFoot = opened.maxY
            sets = place.sets.mapValues { proxy[$0].y }
        }
    }
}

/// The line as drawn. A fold's rows are laid out anew in each frame, and the points with them; a
/// stepper's rows have their places from its first frame and are drawn moving there, and so are
/// the points, which is what it is `Animatable` for.
private struct HeartRateSideDrawing: View, Animatable {
    private var vector: RailVector
    private let dots: [Bool]

    init(_ line: HeartRateSideLine) {
        vector = RailVector(line.points.flatMap { [$0.level, $0.y] })
        dots = line.dots
    }

    nonisolated var animatableData: RailVector {
        get { vector }
        set { vector = newValue }
    }

    private var points: [CGPoint] {
        dots.indices.map { index in
            let level = vector.value(at: 2 * index)
            return CGPoint(
                x: HeartRateSide.slowest + (HeartRateSide.fastest - HeartRateSide.slowest) * level,
                y: vector.value(at: 2 * index + 1),
            )
        }
    }

    var body: some View {
        let points = points
        ZStack(alignment: .topLeading) {
            Self.line(points, isFilled: true)
                .fill(Self.gradient(.pp(.textPrimary).opacity(0), .pp(.textPrimary).opacity(0.13)))
            Self.line(points)
                .stroke(
                    Self.gradient(.pp(.rail), .pp(.textPrimary)),
                    style: HeartRatePlot.stroke(HeartRateSide.line),
                )
            circles(points, radius: HeartRateSide.dot + HeartRateSide.ring)
                .fill(.pp(.background))
            circles(points, radius: HeartRateSide.dot)
                .fill(.pp(.done))
        }
    }

    /// From the slowest to the fastest, across the drawing's own width.
    private static func gradient(_ slow: Color, _ fast: Color) -> LinearGradient {
        let place = { (x: CGFloat) in UnitPoint(x: x / HeartRateSide.card, y: 0.5) }
        return LinearGradient(
            colors: [slow, fast],
            startPoint: place(HeartRateSide.slowest),
            endPoint: place(HeartRateSide.fastest),
        )
    }

    /// Smooth through every point, straight down at each, so it never passes one's level.
    private static func line(_ points: [CGPoint], isFilled: Bool = false) -> Path {
        Path { path in
            guard let first = points.first, let last = points.last else { return }
            path.move(to: first)
            for (one, other) in zip(points, points.dropFirst()) {
                let middle = (one.y + other.y) / 2
                path.addCurve(
                    to: other,
                    control1: CGPoint(x: one.x, y: middle),
                    control2: CGPoint(x: other.x, y: middle),
                )
            }
            if isFilled {
                path.addLine(to: CGPoint(x: 0, y: last.y))
                path.addLine(to: CGPoint(x: 0, y: first.y))
                path.closeSubpath()
            }
        }
    }

    private func circles(_ points: [CGPoint], radius: CGFloat) -> Path {
        Path { path in
            for (point, isDot) in zip(points, dots) where isDot {
                path.addEllipse(in: CGRect(
                    x: point.x - radius,
                    y: point.y - radius,
                    width: 2 * radius,
                    height: 2 * radius,
                ))
            }
        }
    }
}

#Preview {
    let trace = HeartRateSideTrace([
        .init(id: "Bench press", level: 0.7, sets: [
            .init(index: 0, level: 0.4, dip: nil),
            .init(index: 1, level: 0.8, dip: 0.1),
            .init(index: 2, level: 0.9, dip: 0.2),
        ]),
        .init(id: "Pull-up", level: 0.3, sets: [.init(index: 0, level: 0.3, dip: nil)]),
        .init(id: "Plank", level: 0.9, sets: [.init(index: 0, level: 0.9, dip: nil)]),
    ])
    HeartRateList(trace) {
        ForEach(["Bench press", "Pull-up", "Plank"], id: \.self) { name in
            ExerciseRow(
                name,
                name: name,
                figures: "3 × 6 reps",
                spoken: name,
                isOpen: name == "Bench press",
            ) {
                FoldStack {
                    ForEach(0 ..< 3) { index in
                        ReviewSetRow("Set \(index + 1)", beats: "126 bpm", done: "6", spoken: "")
                            .heartRateSet(index)
                    }
                }
            }
        }
    }
    .background(Color.pp(.background))
}
