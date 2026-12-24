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
/// it asks for next time, as the Length filter's are for its wheels. They are the two parts of a
/// `SegmentedChoice`, "Planned" and "You did", each over its numbers, and a tap on one sets the
/// numbers, which show under them in rows of their own. The pill is on the one the numbers
/// match; changed by hand to match neither, there is none.
///
/// The numbers done are in their standing's color, set by set where the sets differ, and an arrow
/// says which way they went. The picked part's are all in the text's own color, which reads on
/// the pill where green, yellow, or purple is too faint in one look or another; the arrow stays.
/// Numbers too long for their part are set smaller, then wrap. At the accessibility sizes the
/// parts stack.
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

    public enum Preset: Hashable, CaseIterable {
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
            presets
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var presets: some View {
        SegmentedChoice(
            label: name,
            values: Preset.allCases,
            selection: lit,
            track: .well,
            isStacked: dynamicTypeSize.isAccessibilitySize,
            pick: choose,
        ) { preset, isPicked in
            PresetPart(preset: preset, parts: parts, isPicked: isPicked)
        }
        // Both as tall as the taller.
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// A preset's name over its numbers, a line for each value that differs.
private struct PresetPart: View {
    let preset: PlanChoice.Preset
    let parts: [PlanChoice.Part]
    let isPicked: Bool

    var body: some View {
        VStack(spacing: Spacing.xxs) {
            Text(title)
                .font(.ppCaption)
                .foregroundStyle(.pp(isPicked ? .textPrimary : .textSecondary))
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                ViewThatFits(in: .horizontal) {
                    Text(line(part, number: .ppRowTitleNumber))
                        .font(.ppRowTitle)
                        .lineLimit(1)
                    let smaller = Text(line(part, number: .ppRowDetailNumber.weight(.semibold)))
                        .font(.ppRowDetail.weight(.semibold))
                    smaller
                        .lineLimit(1)
                    smaller
                        .multilineTextAlignment(.center)
                }
            }
        }
        .padding(Spacing.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.fade, value: isPicked)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(spoken.joined(separator: ", "))")
        .accessibilityHint(isPicked ? "" : "Sets next time's numbers to this")
    }

    private var title: String {
        switch preset {
        case .planned: "Planned"
        case .done: "You did"
        }
    }

    private var spoken: [String] {
        switch preset {
        case .planned: parts.map(\.planned)
        case .done: parts.map(\.spokenDone)
        }
    }

    /// "6 reps", or as done, "8, 7, 6 reps ↓": each number in its own standing's color, the words
    /// after them and the arrow in the part's.
    private func line(_ part: PlanChoice.Part, number: Font) -> AttributedString {
        func text(_ text: String, _ color: ColorToken) -> AttributedString {
            var text = AttributedString.monoNumbers(text, font: number)
            text.foregroundColor = .pp(isPicked ? .textPrimary : color)
            return text
        }
        var line = AttributedString()
        switch preset {
        case .planned:
            line = text(part.planned, .textPrimary)
        case .done:
            for (index, number) in part.done.enumerated() {
                if index > 0 {
                    line += text(", ", .textSecondary)
                }
                line += text(number.text, number.standing.color)
            }
            let standing = part.standing ?? .same
            line += text(part.unit + standing.arrow, standing.color)
        }
        return line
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
