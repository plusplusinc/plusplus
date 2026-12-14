import SwiftUI

/// Short labels, each in a tight rounded rectangle, wrapping onto as many lines as they need:
/// what a workout needs, under its name on the workout screen. Square-cornered, not
/// capsules, so beside a capsule that is a button they read as labels; their fill and their
/// white words are the button's (`pill`; `surface` read too dark, decided 2026-12-03).
/// With `endsTrailing`, each line ends at the trailing edge. Its first text baseline is its
/// first label's, so words beside it sit level with its first line. A new label pops in as the
/// others make room; with Reduce Motion, it fades. VoiceOver reads them as one element, the labels
/// in a list.
public struct Tags: View {
    private let labels: [String]
    private let endsTrailing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// A new tag's pop, with a bounce, as the ones after it slide over.
    private static let popDuration: TimeInterval = 0.4
    private static let popBounce = 0.15
    /// How small a new tag starts.
    private static let popScale = 0.4

    public init(_ labels: [String], endsTrailing: Bool = false) {
        self.labels = labels
        self.endsTrailing = endsTrailing
    }

    public var body: some View {
        FlowLayout(spacing: Spacing.xs, endsTrailing: endsTrailing) {
            ForEach(labels, id: \.self) { label in
                TagLabel(label)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: Self.popScale).combined(with: .opacity),
                    )
            }
        }
        // A new piece pops in, and the ones after it slide over to make room.
        .animation(
            reduceMotion ? .fade : .snappy(duration: Self.popDuration, extraBounce: Self.popBounce),
            value: labels,
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(labels.formatted(.list(type: .and, width: .narrow)))
    }
}

/// One tag: a short label in white on a tight rounded rectangle, any number in it in SF Mono.
/// On a line, never wrapped.
private struct TagLabel: View {
    let label: String

    init(_ label: String) {
        self.label = label
    }

    var body: some View {
        Text(AttributedString.monoNumbers(label, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(Color.pp(.textPrimary))
            .lineLimit(1)
            .padding(.horizontal, Spacing.xs + Spacing.xxs)
            .padding(.vertical, Spacing.xxs)
            .background(Color.pp(.pill), in: .rect(cornerRadius: Radius.tag))
    }
}

#Preview {
    VStack(alignment: .trailing, spacing: Spacing.md) {
        Tags(["Dumbbells", "Bench"])
        Tags(
            ["Dumbbells", "Kettlebell", "Barbell", "Bench", "Band", "Pull-up bar", "Rings"],
            endsTrailing: true,
        )
    }
    .padding()
    .frame(maxWidth: .infinity, alignment: .trailing)
    .background(Color.pp(.background))
}
