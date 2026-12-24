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

/// One exercise done at other numbers than its plan's, and what its plan asks for next time: its
/// name over two cards side by side, "Planned" and "You did", the one next time follows outlined
/// and checked. A tap on the other moves it there, as often as wanted. The numbers done are in
/// their standing's color, set by set where the sets differ, and an arrow says which way they
/// went. At the accessibility sizes the cards stack.
///
/// Under the two, "Something else…" opens the numbers to set any (`setOwn`); once set they show
/// there, picked, and a tap opens them again. A tap on either card above drops them.
public struct PlanChoice: View {
    /// One value that differs: the sets, the reps or time, or the weight.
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

    /// What next time follows.
    public enum Pick: Hashable {
        case planned
        case done
        /// Numbers set by hand: "3 × 8 reps · 140 lb", and as VoiceOver says them.
        case own(String, spoken: String)
    }

    private let name: String
    private let parts: [Part]
    private let pick: Pick
    private let choose: (_ takesDone: Bool) -> Void
    private let setOwn: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ name: String,
        parts: [Part],
        pick: Pick,
        choose: @escaping (_ takesDone: Bool) -> Void,
        setOwn: @escaping () -> Void,
    ) {
        self.name = name
        self.parts = parts
        self.pick = pick
        self.choose = choose
        self.setOwn = setOwn
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.sm) {
            Text(name)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .accessibilityAddTraits(.isHeader)
            cards
            own
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sensoryFeedback(.picked, trigger: pick)
    }

    private var cards: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            card(
                "Planned",
                lines: parts.map { Self.text($0.planned, color: .textPrimary) },
                isPicked: pick == .planned,
                spoken: parts.map(\.planned),
            ) { choose(false) }
            card(
                "You did",
                lines: parts.map(Self.doneText),
                isPicked: pick == .done,
                spoken: parts.map(\.spokenDone),
            ) { choose(true) }
        }
        // Both as tall as the taller.
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var own: some View {
        if case let .own(text, spoken) = pick {
            card(
                "Something else",
                lines: [Self.text(text, color: .textPrimary)],
                isPicked: true,
                spoken: [spoken],
                hint: "Changes these numbers",
                tap: setOwn,
            )
        } else {
            Button(action: setOwn) {
                Text("Something else…")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.horizontal, Spacing.sm + Spacing.xs)
                    .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
            }
            .buttonStyle(PlanCardStyle(isPicked: false))
            .accessibilityLabel("Something else")
            .accessibilityHint("Sets other numbers for next time")
        }
    }

    /// `hint` is what a tap does; nil for a card that is only picked.
    private func card(
        _ title: String,
        lines: [AttributedString],
        isPicked: Bool,
        spoken: [String],
        hint: String? = nil,
        tap: @escaping () -> Void,
    ) -> some View {
        Button(action: tap) {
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
        .accessibilityHint(hint ?? (isPicked ? "" : "Asks for this next time"))
        .accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, tap)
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

/// A card's ground, outlined while its plan is the one next time follows.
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
    @Previewable @State var pick = PlanChoice.Pick.done
    VStack(spacing: Spacing.lg) {
        PlanChoice(
            "Bench press",
            parts: [.init(
                planned: "135 lb",
                done: [.init("145", .more)],
                unit: " lb",
                standing: .more,
            )],
            pick: pick,
        ) { pick = $0 ? .done : .planned } setOwn: { }
        PlanChoice(
            "Pull-up",
            parts: [.init(
                planned: "8 reps",
                done: [.init("8", .same), .init("7", .less), .init("6", .less)],
                unit: " reps",
                standing: .less,
            )],
            pick: .own("3 × 7 reps", spoken: "3 sets of 7 reps"),
        ) { _ in } setOwn: { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
