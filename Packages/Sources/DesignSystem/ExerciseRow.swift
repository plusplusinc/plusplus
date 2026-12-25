import SwiftUI

/// An exercise in a finished workout's page (`ExerciseScroll`), a card: its name, and under it
/// what was done, in purple, with at most one short note trailing, or under that where the two
/// don't fit side by side. A tap opens it. VoiceOver reads it as one element, `spoken`.
///
/// One of a superset's (`SupersetRows`) has small corners at the edges it `joins` another at.
public struct ExerciseRow: View {
    private let name: String
    private let figures: String
    private let note: ExerciseNote?
    private let spoken: String
    private let joins: Edge.Set
    private let open: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    public init(
        name: String,
        figures: String,
        note: ExerciseNote? = nil,
        spoken: String,
        joins: Edge.Set = [],
        open: @escaping () -> Void,
    ) {
        self.name = name
        self.figures = figures
        self.note = note
        self.spoken = spoken
        self.joins = joins
        self.open = open
    }

    public var body: some View {
        Button(action: open) { row }
            .buttonStyle(ExerciseRowStyle())
            .accessibilityLabel(spoken)
            .accessibilityHint("Shows its sets")
    }

    private var row: some View {
        VStack(alignment: .leading, spacing: Spacing.xxs) {
            Text(name)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .multilineTextAlignment(.leading)
            if let note {
                LineOrStack(spacing: Spacing.xxs) {
                    done
                    text(note)
                }
            } else {
                done
            }
        }
        .padding(.horizontal, Spacing.md)
        // A line's own room above its letters makes the rest of the sides' inset.
        .padding(.vertical, Spacing.sm + Spacing.xs)
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .background { card }
        .contentShape(shape)
    }

    private var shape: UnevenRoundedRectangle {
        let top = joins.contains(.top) ? Radius.tag : Radius.card
        let bottom = joins.contains(.bottom) ? Radius.tag : Radius.card
        return UnevenRoundedRectangle(
            topLeadingRadius: top,
            bottomLeadingRadius: bottom,
            bottomTrailingRadius: bottom,
            topTrailingRadius: top,
            style: .continuous,
        )
    }

    /// Outlined with Increase Contrast on, as its gray is a step under 3:1 from the screen.
    private var card: some View {
        shape
            .fill(.pp(.surface))
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.pp(.rail), lineWidth: 1.5)
                }
            }
    }

    private var done: some View {
        Text(AttributedString.monoNumbers(figures, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.done))
            .multilineTextAlignment(.leading)
    }

    private func text(_ note: ExerciseNote) -> some View {
        let weight: Font.Weight = note.isQuiet ? .regular : .semibold
        return Text(AttributedString.monoNumbers(
            note.text,
            font: .ppRowDetailNumber.weight(weight),
        ))
        .font(.ppRowDetail.weight(weight))
        .foregroundStyle(.pp(note.color))
    }
}

/// What an `ExerciseRow` says at its trailing end.
public enum ExerciseNote: Equatable, Sendable {
    /// In green: "10 lb over".
    case more(String)
    /// In yellow: "3 reps short".
    case less(String)
    /// In gray: "Next time 50 lb".
    case quiet(String)

    fileprivate var text: String {
        switch self {
        case let .more(text), let .less(text), let .quiet(text): text
        }
    }

    fileprivate var isQuiet: Bool {
        if case .quiet = self { true } else { false }
    }

    fileprivate var color: ColorToken {
        switch self {
        case .more: PlanStanding.more.color
        case .less: PlanStanding.less.color
        case .quiet: .textSecondary
        }
    }
}

/// The `ExerciseRow`s of one superset under its label, nearly touching.
public struct SupersetRows<Rows: View>: View {
    private let rows: Rows

    public init(@ViewBuilder rows: () -> Rows) {
        self.rows = rows()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupLabel("Superset")
            VStack(spacing: Spacing.xxs) { rows }
        }
    }
}

/// The card dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct ExerciseRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: Spacing.sm) {
        ExerciseRow(
            name: "Barbell bench press",
            figures: "3 × 5 reps · 55 lb",
            note: .more("10 lb over"),
            spoken: "",
        ) { }
        SupersetRows {
            ExerciseRow(
                name: "Pull-up",
                figures: "6, 5, 4 reps",
                note: .less("3 reps short"),
                spoken: "",
                joins: .bottom,
            ) { }
            ExerciseRow(
                name: "Dumbbell row",
                figures: "3 × 10 reps per side · 45 lb",
                note: .quiet("Next time 50 lb"),
                spoken: "",
                joins: .top,
            ) { }
        }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
