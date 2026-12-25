import SwiftUI

/// An exercise in a finished workout's page (`ExerciseScroll`): its name, and under it what was
/// done, in purple, with at most one short note trailing, or under that where the two don't fit
/// side by side and at the accessibility sizes. A tap opens it in place, `opened` under its row,
/// both on one card, and the note, which what is open says at length, fades out with its room kept.
/// `opened` and its state are there only until it has shut. VoiceOver reads the row as one element,
/// `spoken`.
public struct ExerciseRow<Opened: View>: View {
    private let id: String
    private let name: String
    private let figures: String
    private let note: ExerciseNote?
    private let spoken: String
    private let isOpen: Bool
    private let opened: Opened

    @Environment(\.pageScroll) private var pageScroll
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ id: String,
        name: String,
        figures: String,
        note: ExerciseNote? = nil,
        spoken: String,
        isOpen: Bool,
        @ViewBuilder opened: () -> Opened,
    ) {
        self.id = id
        self.name = name
        self.figures = figures
        self.note = note
        self.spoken = spoken
        self.isOpen = isOpen
        self.opened = opened()
    }

    public var body: some View {
        RailStack {
            Button { pageScroll.toggle(id) } label: { row }
                .buttonStyle(ExerciseRowStyle())
                // The press lets go as the row opens, and its fade would carry the row's words to
                // where they go in its own time, apart from the page: seen with Reduce Motion.
                .geometryGroup()
                .accessibilityLabel(spoken)
                .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
                .accessibilityHint(isOpen ? "Hides its sets" : "Shows its sets")
            Fold(isOpen: isOpen) {
                opened
                    .padding(.bottom, Spacing.md)
                    .tellsHeight(of: .opened)
            }
        }
        .environment(\.exerciseInScroll, id)
        .exerciseCard(isOpen: isOpen)
        .shownInScroll(as: id)
    }

    private var row: some View {
        RailStack {
            Text(name)
                .font(.ppRowTitle)
                .foregroundStyle(.pp(.textPrimary))
                .multilineTextAlignment(.leading)
                .padding(.bottom, Spacing.xxs)
            if dynamicTypeSize.isAccessibilitySize {
                done
                Fold(isOpen: !isOpen, isKept: true) {
                    RailStack { noteText.padding(.top, Spacing.xxs) }
                        .tellsHeight(of: .shutLines)
                }
            } else {
                LineOrStack(spacing: Spacing.xxs) {
                    done
                    noteText
                        .opacity(isOpen ? 0 : 1)
                }
            }
        }
        .padding(.vertical, Spacing.md)
        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
        .contentShape(.rect)
    }

    private var done: some View {
        Text(AttributedString.monoNumbers(figures, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.done))
            .multilineTextAlignment(.leading)
    }

    @ViewBuilder private var noteText: some View {
        // Always one view, for the line to lay out.
        let weight: Font.Weight = note?.isQuiet == false ? .semibold : .regular
        if let note {
            Text(AttributedString.monoNumbers(
                note.text,
                font: .ppRowDetailNumber.weight(weight),
            ))
            .font(.ppRowDetail.weight(weight))
            .foregroundStyle(.pp(note.color))
        } else {
            Color.clear.frame(width: 0, height: 0)
        }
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

/// The row dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct ExerciseRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

/// Rows one under the other, any of them a `Fold` or holding one, each moving exactly as far as
/// what is over it opens or shuts.
public struct FoldStack<Rows: View>: View {
    private let rows: Rows

    public init(@ViewBuilder rows: () -> Rows) {
        self.rows = rows()
    }

    public var body: some View {
        RailStack { rows }
    }
}

#Preview {
    FoldStack {
        ExerciseRow(
            "bench",
            name: "Barbell bench press",
            figures: "3 × 5 reps · 55 lb",
            note: .more("10 lb over"),
            spoken: "",
            isOpen: false,
        ) { }
        ExerciseRow(
            "pull-up",
            name: "Pull-up",
            figures: "6, 5, 4 reps",
            note: .less("3 reps short"),
            spoken: "",
            isOpen: true,
        ) {
            ReviewSetRow("Set 1", beats: "126 bpm", done: "6", spoken: "")
        }
        ExerciseRow(
            "row",
            name: "Dumbbell row",
            figures: "3 × 10 reps per side · 45 lb",
            note: .quiet("Next time 50 lb"),
            spoken: "",
            isOpen: false,
        ) { }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
