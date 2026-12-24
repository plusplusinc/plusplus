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
    private var onMotionChange: (RulerMotion) -> Void = { _ in }

    /// `spacing`, scaled with the labels' text style.
    @ScaledMetric private var spacing: CGFloat

    /// A weight's: wide enough to drag a tick at a time, narrow enough that a flick covers tens
    /// of pounds.
    public static let weightSpacing: CGFloat = 8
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
                    Track(ruler: self, scale: scale)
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

        @State private var position = ScrollPosition()
        @State private var motion = RulerMotion.resting
        /// Where the ruler is, for the flick that starts there.
        @State private var offset = RulerOffset()
        /// The value this ruler last wrote through `onChange`, so one written from outside while
        /// it moves can be told apart.
        @State private var written: Double?
        /// While a finger drags the ruler or its flick runs on, when the ruler writes the value
        /// rather than follows it.
        private var isScrolling: Bool {
            motion != .resting
        }

        @Environment(\.accessibilityReduceMotion) private var reduceMotion

        var body: some View {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    leadRoom
                    LazyHStack(spacing: 0) {
                        ForEach(0 ..< scale.count, id: \.self) { index in
                            ruler.tickCell(
                                ruler.range.lowerBound + Double(index) * ruler.tick,
                                width: scale.spacing,
                            )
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
                    leadRoom
                }
            }
            .scrollIndicators(.hidden)
            .scrollPosition($position)
            // Where the ruler starts, and where it stays as its width or spacing changes: the
            // value's
            // place along the ticks, as a fraction, which puts it under the line at any width.
            .defaultScrollAnchor(scale.anchor(of: ruler.value))
            .scrollTargetBehavior(TickSnap(scale: scale, offset: offset))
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
                offset.x = x
                guard isScrolling else { return }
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
                if motion == .coasting {
                    // Ended here: the slide below stops the flick, and the ticks it passes on
                    // the way are not the person's.
                    motion = .resting
                    ruler.onMotionChange(.resting)
                }
                withAnimation(ValueRuler.slide(reduceMotion: reduceMotion)) {
                    position.scrollTo(x: scale.offset(of: value))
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

        /// Room before the first tick and after the last, half the ruler's width less half a tick,
        /// so either end can come under the line. Sized from the scroll view's own width in the
        /// same layout pass as the ticks: from a width kept in state, the first layout had none,
        /// and the scroll view kept the offset's content in place as the room arrived, so the line
        /// sat half a ruler's width of ticks past the value, and stayed there.
        private var leadRoom: some View {
            Color.clear
                .frame(height: 0)
                .containerRelativeFrame(.horizontal) { width, _ in
                    max(0, width / 2 - scale.spacing / 2)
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

/// Where a ruler's values sit along its content, `spacing` apart a tick: the scroll offset that
/// puts a value under the center line, and the tick a scroll offset rests on. The content leads
/// with half the ruler's width less half a tick, so offset 0 centers the first tick.
struct RulerScale: Equatable {
    let range: ClosedRange<Double>
    let tick: Double
    let spacing: CGFloat

    var count: Int {
        Int(((range.upperBound - range.lowerBound) / tick).rounded()) + 1
    }

    /// The offset that puts `value`, held to the range, under the line. A value off the ticks
    /// (a stored 27.3 lb) sits between its two, where it falls.
    func offset(of value: Double) -> CGFloat {
        let ticks = (value.clamped(to: range) - range.lowerBound) / tick
        return CGFloat(ticks) * spacing
    }

    /// The value of the tick nearest the line at offset `x`, held to the range.
    func value(at x: CGFloat) -> Double {
        // Held to 0 even when a bad tick leaves no ticks, where a range ending below 0 would trap.
        let index = Int((x / spacing).rounded()).clamped(to: 0 ... max(count - 1, 0))
        return range.lowerBound + Double(index) * tick
    }

    /// The scroll anchor that puts `value` under the line, whatever the ruler's width or
    /// spacing: content and ruler lead and trail by the same room, so the content's point at a
    /// fraction of its width lines up with the ruler's at that fraction when the offset is that
    /// fraction of the ticks' span.
    func anchor(of value: Double) -> UnitPoint {
        let span = CGFloat(count - 1) * spacing
        return UnitPoint(x: span > 0 ? offset(of: value) / span : 0, y: 0.5)
    }

    /// The offset of the tick where a ruler let go at `x`, moving at `velocity` points a second,
    /// comes to rest, held to the range.
    func landing(from x: CGFloat, velocity: CGFloat) -> CGFloat {
        snapped(x + RulerCoast.distance(from: velocity))
            .clamped(to: 0 ... offset(of: range.upperBound))
    }

    /// The offset of the tick nearest `x`, so a scroll comes to rest with a tick under the line.
    func snapped(_ x: CGFloat) -> CGFloat {
        (x / spacing).rounded() * spacing
    }
}

/// The offset a ruler was last at, read as a flick starts. A class, so writing it each frame
/// redraws nothing.
private final class RulerOffset {
    var x: CGFloat?
}

/// Rests a flick on the tick where `RulerCoast` stops it, and a drag let go without speed on the
/// nearest one. The system draws the way there, slowing on its own curve.
private struct TickSnap: ScrollTargetBehavior {
    let scale: RulerScale
    let offset: RulerOffset

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        // In points a millisecond, as UIKit gives it: a 1,700-point-a-second swipe read 1.7
        // (iOS 27). Measured from where the ruler is, not back from the proposed target, which
        // is already held to the content's ends.
        let velocity = context.velocity.dx * 1000
        if velocity != 0 {
            let x = offset.x ?? context.originalTarget.rect.origin.x
            target.rect.origin.x = scale.landing(from: x, velocity: velocity)
            return
        }
        let maxX = max(0, context.contentSize.width - context.containerSize.width)
        target.rect.origin.x = scale.snapped(target.rect.origin.x).clamped(to: 0 ... maxX)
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
