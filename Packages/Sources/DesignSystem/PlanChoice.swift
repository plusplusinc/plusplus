import SwiftUI

/// How a number done stands against its plan, by the color it takes: done's purple for the same,
/// green for more, yellow for less.
public enum PlanStanding: Hashable, Sendable {
    case same
    case more
    case less

    var color: ColorToken {
        switch self {
        case .same: .done
        case .more: .accentThin
        case .less: .less
        }
    }

    /// Which way it went, for eyes that don't tell the colors apart.
    var arrow: String {
        switch self {
        case .same: ""
        case .more: "\u{00A0}↑"
        case .less: "\u{00A0}↓"
        }
    }
}

/// One exercise done at other numbers than its plan's: its name over two presets for the numbers
/// it asks for next time, as the Length filter's are for its wheels. They are cards side by side,
/// "Planned" and "You did", and a tap on one sets the numbers, which show under them in rows of
/// their own. The one the numbers match is outlined and checked; changed by hand to match
/// neither, neither is. The numbers done are in
/// their standing's color, set by set where the sets differ, and an arrow says which way they
/// went. At the accessibility sizes the cards stack.
public struct PlanChoice: View {
    /// One value that differs: the sets, the reps, time, or distance, or the weight.
    public struct Part: Hashable {
        public struct Number: Hashable {
            let text: String
            let standing: PlanStanding

            public init(_ text: String, _ standing: PlanStanding) {
                self.text = text
                self.standing = standing
            }
        }

        let planned: String
        let done: [Number]
        let unit: String
        /// Which way it went as a whole; nil where some sets went up and some down.
        let standing: PlanStanding?

        public init(planned: String, done: [Number], unit: String, standing: PlanStanding?) {
            self.planned = planned
            self.done = done
            self.unit = unit
            self.standing = standing
        }

        /// "145 lb, over plan": the way the color and the arrow show.
        var spokenDone: String {
            let way = switch standing {
            case .same: ""
            case .more: ", over plan"
            case .less: ", under plan"
            case nil: ", over and under plan"
            }
            return done.map(\.text).joined(separator: ", ") + unit + way
        }
    }

    public enum Preset: Hashable {
        case planned
        case done
    }

    private let name: String
    private let parts: [Part]
    private let lit: Preset?
    private let choose: (Preset) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ name: String,
        parts: [Part],
        lit: Preset?,
        choose: @escaping (Preset) -> Void,
    ) {
        self.name = name
        self.parts = parts
        self.lit = lit
        self.choose = choose
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(name)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
            cards
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var cards: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            card(
                "Planned",
                lines: parts.map { Self.text($0.planned, color: .textPrimary) },
                isPicked: lit == .planned,
                spoken: parts.map(\.planned),
            ) { choose(.planned) }
            card(
                "You did",
                lines: parts.map(Self.doneText),
                isPicked: lit == .done,
                spoken: parts.map(\.spokenDone),
            ) { choose(.done) }
        }
        // Both as tall as the taller.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func card(
        _ title: String,
        lines: [AttributedString],
        isPicked: Bool,
        spoken: [String],
        pick: @escaping () -> Void,
    ) -> some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                HStack(spacing: Spacing.xs) {
                    Text(title)
                        .foregroundStyle(.pp(.textSecondary))
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(.pp(.textPrimary))
                        .opacity(isPicked ? 1 : 0)
                }
                .font(.ppCaption)
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.ppRowTitle)
                        .multilineTextAlignment(.leading)
                }
            }
            .padding(Spacing.sm + Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .buttonStyle(PlanCardStyle(isPicked: isPicked))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(spoken.joined(separator: ", "))")
        .accessibilityHint(isPicked ? "" : "Sets next time's numbers to this")
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, pick)
    }

    private static func text(_ text: String, color: ColorToken) -> AttributedString {
        var text = AttributedString.monoNumbers(text, font: .ppRowTitleNumber)
        text.foregroundColor = .pp(color)
        return text
    }

    /// "8, 7, 6 reps ↓", each number in its own standing's color, the words after them and the
    /// arrow in the part's.
    private static func doneText(_ part: Part) -> AttributedString {
        var line = AttributedString()
        for (index, number) in part.done.enumerated() {
            if index > 0 {
                line += text(", ", color: .textSecondary)
            }
            line += text(number.text, color: number.standing.color)
        }
        let standing = part.standing ?? .same
        return line + text(part.unit + standing.arrow, color: standing.color)
    }
}

/// A card's ground, outlined while next time's numbers match it.
private struct PlanCardStyle: ButtonStyle {
    let isPicked: Bool

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.key, style: .continuous)
        configuration.label
            .background(.pp(.well), in: shape)
            .overlay {
                shape.strokeBorder(.pp(.textPrimary), lineWidth: 2)
                    .opacity(isPicked ? 1 : 0)
            }
            .animation(.fade, value: isPicked)
            .contentShape(shape)
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    @Previewable @State var lit: PlanChoice.Preset? = .done
    VStack(spacing: Spacing.lg) {
        PlanChoice(
            "Bench press",
            parts: [.init(
                planned: "135 lb",
                done: [.init("145", .more)],
                unit: " lb",
                standing: .more,
            )],
            lit: lit,
        ) { lit = $0 }
        PlanChoice(
            "Pull-up",
            parts: [.init(
                planned: "8 reps",
                done: [.init("8", .same), .init("7", .less), .init("6", .less)],
                unit: " reps",
                standing: .less,
            )],
            lit: nil,
        ) { _ in }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
