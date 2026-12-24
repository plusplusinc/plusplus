import SwiftUI

/// A finished workout from its start, leading, to its end, trailing: the heart rate as a gray
/// line, where there is any, and under it on the same line of time a purple bar for every set
/// done. A set done at more than its plan asked has a green cap over its bar; one at less stops
/// short, a yellow cap in the room it left. Height says it as well as color does.
///
/// The words over the bars name each color shown, in that color: "Sets, 3 over plan, 2 under
/// plan", or "Sets" alone. The line they stand on has "Start" and "Finish" under its ends, each
/// with its time of day, so a short workout with a few bars still reads as time.
///
/// The chart draws itself once, from the start to the end, as it comes in; with Reduce Motion it is
/// there already. VoiceOver reads it as one element, `spoken`.
public struct SetTimeline: View {
    public struct Mark: Hashable {
        let at: Double
        let isMore: Bool
        let isLess: Bool

        public init(at: Double, isMore: Bool = false, isLess: Bool = false) {
            self.at = at
            self.isMore = isMore
            self.isLess = isLess
        }
    }

    private let marks: [Mark]
    /// Points from 0 to 1 across and, from the lowest beat to the highest, up; a run for each
    /// stretch with no gap in it.
    private let heartRate: [[CGPoint]]
    private let start: String
    private let finish: String
    private let spoken: String

    @State private var isDrawn = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale

    /// `start` and `finish` are its times of day, "6:12 AM".
    public init(
        marks: [Mark],
        heartRate: [[CGPoint]] = [],
        start: String,
        finish: String,
        spoken: String,
    ) {
        self.marks = marks
        self.heartRate = heartRate
        self.start = start
        self.finish = finish
        self.spoken = spoken
    }

    /// How long it takes to draw: unhurried, as nothing waits on it.
    private static let drawingTime: TimeInterval = 0.9
    private static let drawing = Animation.timingCurve(0.3, 0, 0.2, 1, duration: drawingTime)
    private static let lineHeight: CGFloat = 72

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            if !heartRate.isEmpty {
                HeartRateShape(runs: heartRate)
                    .stroke(
                        .pp(.rail),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round),
                    )
                    .frame(height: Self.lineHeight)
                    .drawn(isDrawn || reduceMotion)
                    // The heart rate can come over from the Watch after the screen has.
                    .transition(.opacity)
            }
            Text(heading)
                .font(.ppRowDetail)
                // Clear of the heart rate over it, whose low points come down to its foot.
                .padding(.top, heartRate.isEmpty ? 0 : Spacing.sm)
            VStack(spacing: 0) {
                ZStack {
                    BarsShape(marks: marks, part: .done).fill(.pp(.done))
                    BarsShape(marks: marks, part: .more).fill(.pp(.accent))
                    BarsShape(marks: marks, part: .less).fill(.pp(.less))
                }
                .frame(height: TimelineBars.height)
                Rectangle()
                    .fill(.pp(.rail))
                    .frame(height: 1)
            }
            .drawn(isDrawn || reduceMotion)
            ends
        }
        .animation(Self.drawing, value: isDrawn)
        .animation(.fade, value: heartRate.isEmpty)
        .onAppear { isDrawn = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// "Sets, 3 over plan, 2 under plan", each part in its bars' color.
    private var heading: AttributedString {
        Self.text("Sets", color: .done)
            + way(marks.filter(\.isMore), "over plan", color: .accentThin)
            + way(marks.filter(\.isLess), "under plan", color: .less)
    }

    /// ", 3 over plan", or nothing with no such bar.
    private func way(_ marks: [Mark], _ words: String, color: ColorToken) -> AttributedString {
        guard !marks.isEmpty else { return AttributedString() }
        let count = marks.count.formatted(.number.locale(locale))
        return Self.text(", ", color: .textSecondary)
            + Self.text("\(count)\u{00A0}\(words)", color: color)
    }

    private static func text(_ text: String, color: ColorToken) -> AttributedString {
        var text = AttributedString.monoNumbers(text, font: .ppRowDetailNumber)
        text.foregroundColor = .pp(color)
        return text
    }

    /// Under the line's two ends; the times go where the text is too large for them.
    private var ends: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.md) {
                Text(AttributedString.monoNumbers("Start \(start)", font: .ppCaptionNumber))
                Spacer(minLength: 0)
                Text(AttributedString.monoNumbers("Finish \(finish)", font: .ppCaptionNumber))
            }
            HStack(spacing: Spacing.md) {
                Text("Start")
                Spacer(minLength: 0)
                Text("Finish")
            }
        }
        .lineLimit(1)
        .font(.ppCaption)
        .foregroundStyle(.pp(.textSecondary))
    }
}

extension View {
    /// Drawn whole, or not yet: shown from its leading edge to its trailing one between the two.
    fileprivate func drawn(_ isDrawn: Bool) -> some View {
        mask(alignment: .leading) {
            // Past the edges, so no round end is cut.
            Rectangle()
                .padding(-Spacing.xs)
                .scaleEffect(x: isDrawn ? 1 : 0, anchor: .leading)
        }
    }
}

/// The bars' measures, in points: fixed, as a picture's are, whatever the text size.
nonisolated enum TimelineBars {
    static let width: CGFloat = 6
    /// The least room between two.
    static let gap: CGFloat = 2
    static let cap: CGFloat = 6
    static let capGap: CGFloat = 2
    static let bar: CGFloat = 28
    /// A bar and the green cap over it.
    static let height = cap + capGap + bar

    /// Where each bar starts across `width`: at its time, moved only as far as keeps two sets
    /// done moments apart from drawing as one. Narrower than they need, evenly across it.
    static func places(_ times: [Double], width: CGFloat) -> [CGFloat] {
        let last = max(width - Self.width, 0)
        let step = Self.width + gap
        guard times.count > 1, CGFloat(times.count - 1) * step <= last else {
            let step = last / CGFloat(max(times.count - 1, 1))
            return times.count == 1
                ? [CGFloat(times[0]) * last] : times.indices.map { CGFloat($0) * step }
        }
        var places = times.map { CGFloat($0) * last }
        for index in places.indices.dropFirst() {
            places[index] = max(places[index], places[index - 1] + step)
        }
        // Back from the end, for those pushed past it.
        places[places.count - 1] = min(places[places.count - 1], last)
        for index in places.indices.dropLast().reversed() {
            places[index] = min(places[index], places[index + 1] - step)
        }
        return places
    }
}

/// One color's part of every bar.
private nonisolated struct BarsShape: Shape {
    enum Part {
        case done
        case more
        case less
    }

    let marks: [SetTimeline.Mark]
    let part: Part

    func path(in rect: CGRect) -> Path {
        let places = TimelineBars.places(marks.map(\.at), width: rect.width)
        let top = TimelineBars.cap + TimelineBars.capGap
        var path = Path()
        for (mark, x) in zip(marks, places) {
            let short = mark.isLess ? top : 0
            let span: (top: CGFloat, height: CGFloat)? = switch part {
            case .done: (top + short, TimelineBars.bar - short)
            case .more: mark.isMore ? (0, TimelineBars.cap) : nil
            case .less: mark.isLess ? (top, TimelineBars.cap) : nil
            }
            guard let span else { continue }
            path.addRoundedRect(
                in: CGRect(
                    x: rect.minX + x,
                    y: rect.minY + span.top,
                    width: TimelineBars.width,
                    height: span.height,
                ),
                cornerSize: CGSize(width: 2, height: 2),
            )
        }
        return path
    }
}

private nonisolated struct HeartRateShape: Shape {
    let runs: [[CGPoint]]

    func path(in rect: CGRect) -> Path {
        var path = Path()
        for run in runs {
            let points = run.map { point in
                CGPoint(
                    x: rect.minX + point.x * rect.width,
                    y: rect.maxY - point.y * rect.height,
                )
            }
            if points.count > 1 {
                path.addLines(points)
            }
        }
        return path
    }
}

#Preview {
    let marks = (0 ..< 16).map { (index: Int) -> SetTimeline.Mark in
        SetTimeline.Mark(
            at: 0.05 + Double(index) * 0.06,
            isMore: index < 3,
            isLess: index == 4 || index == 5,
        )
    }
    let line = (0 ..< 90).map { index -> CGPoint in
        let place = Double(index)
        return CGPoint(x: place / 89, y: 0.5 + 0.4 * sin(place / 3))
    }
    VStack(spacing: Spacing.xl) {
        SetTimeline(
            marks: marks,
            heartRate: [line],
            start: "6:12 AM",
            finish: "6:54 AM",
            spoken: "16 sets",
        )
        SetTimeline(
            marks: [0.1, 0.3, 0.6].map { SetTimeline.Mark(at: $0) },
            start: "7:54 AM",
            finish: "7:54 AM",
            spoken: "3 sets",
        )
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
