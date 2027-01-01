#if os(iOS)
import SwiftUI

/// A slider with two ends on a short scale of whole numbers, which picks a range of them: a line
/// filled between its two thumbs, the numbers under it, and under those what each end of the scale
/// means. `marked`, a number worth finding, is in green.
///
/// A thumb follows the finger between the numbers and settles on the nearest as it lifts
/// (`RangeDrag`), while `range` changes at each number passed; past the other thumb it carries it
/// along. A tap on the line or a number brings the nearer thumb to it. A swipe more up or down than
/// sideways is left to the sheet (`RangeDragGesture`). With Reduce Motion a thumb jumps where it
/// would settle. The system's `Slider` has one thumb.
///
/// VoiceOver reads each thumb by its end's meaning, "Easiest", "3", and moves it a number at a
/// time, carrying the other as a drag does.
struct RangeSlider: View {
    let scale: ClosedRange<Int>
    @Binding var range: ClosedRange<Int>
    let marked: Int?
    /// What the low and the high ends of the scale mean.
    let lowest: String
    let highest: String

    @State private var drag: RangeDrag?
    @State private var width: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The size the system's own slider draws its thumb.
    private static let thumb = CGSize(width: 38, height: 28)
    private static let line: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            thumbs
            numbers
        }
        .contentShape(.rect)
        .onTapGesture { move(from: $0.x, to: $0.x) }
        .gesture(RangeDragGesture { touched, current in
            drag = move(from: touched, to: current)
        } onEnd: { isLifted in
            endDrag(isLifted: isLifted)
        })
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
        .padding(.bottom, Spacing.xs)
        meanings
    }

    private var ends: ClosedRange<Double> {
        drag?.ends ?? Double(range.lowerBound) ... Double(range.upperBound)
    }

    private var thumbs: some View {
        ZStack {
            Capsule()
                .fill(Color.pp(.borderStrong))
                .frame(height: Self.line)
            Capsule()
                .fill(Color.pp(.primaryKey))
                .frame(width: x(ends.upperBound) - x(ends.lowerBound), height: Self.line)
                .position(x: (x(ends.lowerBound) + x(ends.upperBound)) / 2, y: Touch.minimum / 2)
            thumb(at: ends.lowerBound, reads: range.lowerBound, named: lowest) { step in
                let lower = (range.lowerBound + step).clamped(to: scale)
                range = lower ... max(lower, range.upperBound)
            }
            // First with both on one number too, where the later one drawn read first.
            .accessibilitySortPriority(1)
            thumb(at: ends.upperBound, reads: range.upperBound, named: highest) { step in
                let upper = (range.upperBound + step).clamped(to: scale)
                range = min(range.lowerBound, upper) ... upper
            }
        }
        .frame(height: Touch.minimum)
        .accessibilityElement(children: .contain)
        // Under the finger, each frame where the finger is, though the change of range it makes
        // is animated for what else shows it.
        .animation(drag != nil || reduceMotion ? nil : .tapChange, value: ends)
    }

    private func thumb(
        at place: Double,
        reads number: Int,
        named name: String,
        onStep: @escaping (Int) -> Void,
    ) -> some View {
        Capsule()
            .fill(Color.pp(.primaryKey))
            .frame(width: Self.thumb.width, height: Self.thumb.height)
            .shadow(color: .pp(.shadow), radius: Spacing.xs, y: 1)
            .frame(width: Touch.minimum, height: Touch.minimum)
            .accessibilityElement()
            .accessibilityLabel(name)
            .accessibilityValue("\(number)")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onStep(1)
                case .decrement: onStep(-1)
                @unknown default: break
                }
            }
            .position(x: x(place), y: Touch.minimum / 2)
    }

    /// Each centered under its place on the line.
    private var numbers: some View {
        HStack(spacing: 0) {
            ForEach(scale, id: \.self) { number in
                if number != scale.lowerBound {
                    Spacer(minLength: 0)
                }
                Text("\(number)")
                    .foregroundStyle(Color.pp(number == marked ? .accentThin : .textSecondary))
                    .fixedSize()
                    .frame(width: Self.thumb.width)
            }
        }
        .font(.ppRowDetail)
        .accessibilityHidden(true)
    }

    private var meanings: some View {
        HStack(spacing: Spacing.sm) {
            Text(lowest)
            Spacer(minLength: 0)
            Text(highest)
        }
        .font(.ppRowDetail)
        .foregroundStyle(Color.pp(.textSecondary))
        .accessibilityHidden(true)
    }

    /// Reads the range for a finger down at `touched` and now at `current`, across the slider.
    @discardableResult
    private func move(from touched: CGFloat, to current: CGFloat) -> RangeDrag {
        let moved = RangeDrag(
            scale: scale,
            start: drag?.start ?? range,
            touched: number(at: touched),
            current: number(at: current),
            grip: Touch.minimum / 2 / spacing,
        )
        if moved.range != range {
            range = moved.range
        }
        return moved
    }

    /// Lifted, a drag keeps the range it reached; taken away by the system, as by going Home, it
    /// puts back the one it started from.
    private func endDrag(isLifted: Bool) {
        guard let ended = drag else { return }
        drag = nil
        if !isLifted {
            range = ended.start
        }
    }

    /// From one number to the next.
    private var spacing: CGFloat {
        max(1, (width - Self.thumb.width) / CGFloat(scale.count - 1))
    }

    private func x(_ number: Double) -> CGFloat {
        Self.thumb.width / 2 + (number - Double(scale.lowerBound)) * spacing
    }

    private func number(at x: CGFloat) -> Double {
        Double(scale.lowerBound) + (x - Self.thumb.width / 2) / spacing
    }
}

#Preview {
    @Previewable @State var range = 3 ... 5
    RangeSlider(
        scale: 1 ... 5,
        range: $range,
        marked: 2,
        lowest: "Easiest",
        highest: "Hardest",
    )
    .padding()
    .background(Color.pp(.background))
}
#endif
