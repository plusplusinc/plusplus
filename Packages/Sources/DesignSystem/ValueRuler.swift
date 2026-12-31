import SwiftUI

/// A value set by dragging a ruler sideways under a fixed line at its center. Ticks hang from
/// its top edge, one per `tick` across `range`, `spacing` apart: short and gray, a medium one at
/// each multiple of `medium`, and a tall, lighter one with its `label` under it at each multiple
/// of `major` (a weight's: 0.5 a tick, 2.5 and 5). `spacing` is at the default text size and
/// scales as the labels' text style does, so at the accessibility sizes the labels keep their
/// room between ticks; every position, the line's, a snap's, a drag's tick, is worked out from
/// that one scaled spacing (`RulerScale`). A flick coasts on by its speed (`RulerCoast`), a
/// gentle one hardly at all, and always comes to rest on a tick. While a finger moves it, every
/// tick under the line is written through `onChange`, and `onMotionChange(_:)` says when that
/// starts, lifts, and ends; a value
/// changed from outside (a − / + key, an Auto switch) slides it there, animated, between two
/// ticks if it falls off them, and one changed while a flick coasts ends the flick there. It is
/// built only while its row is open (`shown(_:)`), keeping its height laid out while shut.
/// VoiceOver skips it, labels and all: the row it sits in steps the same value.
public struct ValueRuler: View {
    private let value: Double
    private let range: ClosedRange<Double>
    private let tick: Double
    private let medium: Double
    private let major: Double
    private let label: (Double) -> String
    private let onChange: (Double) -> Void
    private var isShown = true
    private var steps = RulerSteps()
    private var onMotionChange: (RulerMotion) -> Void = { _ in }

    /// `spacing`, scaled with the labels' text style.
    @ScaledMetric private var spacing: CGFloat

    /// A weight's: wide enough to drag a tick at a time, narrow enough that a flick covers tens
    /// of pounds.
    public static let weightSpacing: CGFloat = 8
    /// Wide enough to drag a 5 s tick, a minute, or a tenth of a mile, at a time.
    public static let timeSpacing: CGFloat = 10
    static let minorHeight: CGFloat = 10
    static let mediumHeight: CGFloat = 16
    static let majorHeight: CGFloat = 24
    static let lineHeight: CGFloat = majorHeight + Spacing.xxs
    static let tickWidth: CGFloat = 1.5
    static let lineWidth: CGFloat = 2.5

    public init(
        value: Double,
        range: ClosedRange<Double>,
        tick: Double = 0.5,
        medium: Double = 2.5,
        major: Double = 5,
        spacing: CGFloat = weightSpacing,
        label: @escaping (Double) -> String = {
            $0.formatted(.number.precision(.fractionLength(0 ... 1)))
        },
        onChange: @escaping (Double) -> Void,
    ) {
        self.value = value
        self.range = range
        self.tick = tick
        self.medium = medium
        self.major = major
        _spacing = ScaledMetric(wrappedValue: spacing, relativeTo: Self.labelStyle)
        self.label = label
        self.onChange = onChange
    }

    /// A ruler in minutes, a reminder's: a tick each minute, taller each five, where its − / +
    /// go, and tallest, labeled, each ten.
    public static func minutes(
        _ minutes: Int,
        range: ClosedRange<Int>,
        set: @escaping (Int) -> Void,
    ) -> Self {
        Self(
            value: Double(minutes),
            range: Double(range.lowerBound) ... Double(range.upperBound),
            tick: 1,
            medium: 5,
            major: 10,
            spacing: timeSpacing,
            onChange: { set(Int($0.rounded())) },
        )
    }

    /// The labels' text style, which `ppRowDetailNumber` is set in and the spacing scales with.
    static let labelStyle = Font.TextStyle.subheadline

    private var scale: RulerScale {
        RulerScale(range: range, tick: tick, spacing: spacing)
    }

    public var body: some View {
        // The ruler's height, laid out whether or not it shows, so its row opens and shuts
        // around it as before.
        tickCell(range.lowerBound, width: spacing)
            .hidden()
            .frame(maxWidth: .infinity)
            .overlay {
                // Built only while it shows. A scroll view laid out while hidden gets its UIKit
                // view only when it first draws, which takes the offset from an earlier layout
                // pass, not SwiftUI's current one: in the AX5 sheet a 25 lb weight's ruler
                // opened on 29 (logged on iOS 27). Built as its row opens, its first layout is
                // the one it shows, and its scroll state goes with it as the row shuts, mid-flick
                // too.
                if isShown {
                    // Its room at either end comes from its own width, read in the same layout
                    // pass as the ticks. A `containerRelativeFrame`'s was 32 points wide of it for
                    // a pass as the row opened, which put the offset past the value; the lazy
                    // stack then put that one back, a whole tick or more off the further along the
                    // value sat (45m 5s for 45m on iOS 27).
                    GeometryReader { proxy in
                        Track(ruler: self, scale: scale, width: proxy.size.width)
                    }
                }
            }
            // Its tick labels are decoration; the row steps the same value for VoiceOver.
            .accessibilityShown(false)
    }

    /// Whether the ruler shows: its row is open.
    public func shown(_ isShown: Bool) -> Self {
        var ruler = self
        ruler.isShown = isShown
        return ruler
    }

    /// The steps of the keys beside it, one of which ends a flick.
    func steps(_ steps: RulerSteps) -> Self {
        var ruler = self
        ruler.steps = steps
        return ruler
    }

    /// Called as a finger takes the ruler (`dragging`), as it lifts and a flick coasts on
    /// (`coasting`), and once the ruler has come to rest on a tick or has gone while still
    /// moving, as when its row shuts mid-flick (`resting`). The values written through
    /// `onChange` from `dragging` to `resting` are one edit.
    public func onMotionChange(_ action: @escaping (RulerMotion) -> Void) -> Self {
        var ruler = self
        ruler.onMotionChange = action
        return ruler
    }

    /// Tells `action` of the ruler's motion too, beside whoever is told already.
    func alsoOnMotionChange(_ action: @escaping (RulerMotion) -> Void) -> Self {
        let told = onMotionChange
        return onMotionChange { motion in
            told(motion)
            action(motion)
        }
    }

    /// The scroll view, with the state that lives only as long as it does.
    private struct Track: View {
        let ruler: ValueRuler
        let scale: RulerScale
        let width: CGFloat

        @State private var position = ScrollPosition()
        @State private var motion = RulerMotion.resting
        /// Where the ruler is and how fast it goes, for the next flick.
        @State private var travel = RulerTravel()
        /// The value this ruler last wrote through `onChange`, so one written from outside while
        /// it moves can be told apart.
        @State private var written: Double?
        /// The keys' steps when a finger last took the ruler.
        @State private var stepsAtDrag = 0
        /// While a finger drags the ruler or its flick runs on, when the ruler writes the value
        /// rather than follows it.
        private var isScrolling: Bool {
            motion != .resting
        }

        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(0 ..< scale.count, id: \.self) { index in
                        ruler.tickCell(scale.mark(index), width: scale.spacing)
                    }
                }
                // Not a `scrollTargetLayout`: `TickSnap` does the snapping, and with one, the
                // first layout after a finger's scroll put the tick's own edge at the ruler's,
                // 1m 30s past the time, as Constant turned Variable (iOS 27).
                // Laid out again at a new spacing, as the text size changes live, a lazy stack
                // puts back the scroll offset it had, which overrides the scroll anchor below:
                // the line sat 30 under a 60 s time at AX5, and the further off the larger the
                // size. A stack of its own for each spacing has no offset to put back, so the
                // anchor places the value.
                .id(scale.spacing)
                // So either end can come under the line.
                .padding(.horizontal, max(0, width / 2 - scale.spacing / 2))
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            // Where the ruler starts, and where it stays as its width or spacing changes: the
            // value's
            // place along the ticks, as a fraction, which puts it under the line at any width.
            .defaultScrollAnchor(scale.anchor(of: ruler.value))
            .scrollTargetBehavior(TickSnap(scale: scale, travel: travel))
            .onScrollPhaseChange { _, phase in
                let new: RulerMotion = switch phase {
                case .tracking, .interacting: .dragging
                case .decelerating: .coasting
                case .idle, .animating: .resting
                @unknown default: .resting
                }
                // Told here, at the phase's change, not from an `onChange` of `motion`, which
                // SwiftUI can skip for a second change in one frame.
                guard new != motion else { return }
                if new == .dragging {
                    stepsAtDrag = ruler.steps.count
                }
                travel.changed(from: motion, to: new)
                motion = new
                ruler.onMotionChange(new)
            }
            .onDisappear {
                if isScrolling {
                    motion = .resting
                    ruler.onMotionChange(.resting)
                }
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.x } action: { _, x in
                travel.moved(to: x)
                guard isScrolling else { return }
                // A − / + tapped mid-flick: a fast one's next tick came before the stepped value
                // was drawn, and was written over it.
                guard motion == .dragging || ruler.steps.count == stepsAtDrag else { return }
                let new = scale.value(at: x)
                if new != ruler.value {
                    written = new
                    // The step keys' own animation, so the row's digits roll here as they do there.
                    withAnimation(.quickChange) {
                        ruler.onChange(new)
                    }
                }
            }
            .onChange(of: ruler.value) { _, value in
                guard motion.follows(value, written: written) else { return }
                follow(value)
            }
            // The stepped value can be the one last drawn, a tick behind the flick, which the
            // change above never tells of.
            .onChange(of: ruler.steps.count) {
                if motion == .coasting {
                    follow(ruler.value)
                }
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(.pp(.textPrimary))
                    .frame(width: ValueRuler.lineWidth, height: ValueRuler.lineHeight)
                    .allowsHitTesting(false)
            }
            // The ticks fade over the last few points to the row's edges, so a number scrolling off
            // goes soft rather than cut.
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(
                        colors: [.clear, .black],
                        startPoint: .leading,
                        endPoint: .trailing,
                    )
                    .frame(width: ValueRuler.edgeFade)
                    Color.black
                    LinearGradient(
                        colors: [.black, .clear],
                        startPoint: .leading,
                        endPoint: .trailing,
                    )
                    .frame(width: ValueRuler.edgeFade)
                }
            }
        }

        /// Slides to a value written from outside, ending a flick there.
        private func follow(_ value: Double) {
            if motion == .coasting {
                // Ended first: the slide below stops the flick, and the ticks it passes on the
                // way are not the person's.
                travel.changed(from: motion, to: .resting)
                motion = .resting
                ruler.onMotionChange(.resting)
            }
            withAnimation(ValueRuler.slide(reduceMotion: reduceMotion)) {
                position.scrollTo(x: scale.offset(of: value))
            }
        }
    }

    static let edgeFade: CGFloat = Spacing.lg

    /// A value changed from outside slides the ruler there; with Reduce Motion it moves there
    /// at once.
    static func slide(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .tapChange
    }

    private func tickCell(_ mark: Double, width: CGFloat) -> some View {
        let isMajor = mark.isMultiple(of: major)
        let isMedium = mark.isMultiple(of: medium)
        let height = isMajor ? Self.majorHeight : isMedium ? Self.mediumHeight : Self.minorHeight
        return VStack(spacing: Spacing.xs) {
            Rectangle()
                .fill(.pp(isMajor ? .textSecondary : .borderStrong))
                .frame(width: Self.tickWidth, height: height)
                .frame(height: Self.majorHeight, alignment: .top)
            // A line's room under every tick, so each cell is as tall; the number, wider than a
            // cell, overflows it centered on its tick.
            Text(verbatim: "0")
                .font(.ppRowDetailNumber)
                .hidden()
                .overlay {
                    if isMajor {
                        Text(label(mark))
                            .font(.ppRowDetailNumber)
                            .foregroundStyle(.pp(.textSecondary))
                            .fixedSize()
                    }
                }
        }
        .frame(width: width)
    }
}

/// How many times the − / + beside a ruler have stepped its value, so it knows of a step before
/// the stepped value is drawn. A class, read as it is now from a scroll's callback.
@Observable final class RulerSteps {
    var count = 0
}

/// Where a `ValueRuler`'s move stands, from its scroll phase.
public enum RulerMotion: Sendable {
    /// A finger has it.
    case dragging
    /// The finger has lifted and a flick runs on.
    case coasting
    /// It sits on a tick, or has gone.
    case resting

    /// Whether the ruler slides to `value`, its value changed: always at rest; while a flick
    /// coasts, when the value is not the one the ruler `written` last, as after a − or + tapped
    /// mid-flick, which the flick would otherwise overwrite on its next tick; never under the
    /// finger.
    func follows(_ value: Double, written: Double?) -> Bool {
        switch self {
        case .resting: true
        case .coasting: value != written
        case .dragging: false
        }
    }
}

extension Double {
    fileprivate func isMultiple(of step: Double) -> Bool {
        (self / step).rounded() * step == self
    }
}

#Preview {
    @Previewable @State var value = 27.5
    VStack(spacing: Spacing.md) {
        Text(value.formatted())
            .font(.ppRowTitleNumber)
        ValueRuler(value: value, range: 5 ... 1000) { value = $0 }
            .background(Color.pp(.surface))
    }
    .padding()
    .background(Color.pp(.background))
}
