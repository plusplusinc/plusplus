import SwiftUI

/// What a Log row says after its title: a gain in green, or a quiet word in gray ("Same",
/// "First time", a drop).
public enum LogTag: Equatable, Sendable {
    case gain(String)
    case quiet(String)
}

/// A row of Log: a title, an optional tag at its trailing end, an optional line of logged
/// figures in purple with SF Mono numbers, and an optional gray detail line, led by an arrow for
/// each way its sets went from their plan, and an optional line for next time, its label gray and
/// its numbers in the text's own color. With `open` a tap opens it, and a chevron says so: ahead,
/// or for one that opens in place (`Opening`), down, and up while it is open.
/// VoiceOver reads the row as one element, `spoken`. At the accessibility sizes the tag moves
/// under the title.
public struct LogRow: View {
    /// Where what a tap opens shows.
    public enum Opening {
        /// On a screen of its own.
        case ahead
        /// Under the row, there now or not.
        case inPlace(isOpen: Bool)
    }

    private let title: String
    private let tag: LogTag?
    private let figures: String?
    private let detail: String?
    private let standings: [PlanStanding]
    private let next: String?
    private let spoken: String
    private let opening: Opening
    private let open: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        _ title: String,
        tag: LogTag? = nil,
        figures: String? = nil,
        detail: String? = nil,
        standings: [PlanStanding] = [],
        next: String? = nil,
        spoken: String,
        opening: Opening = .ahead,
        open: (() -> Void)? = nil,
    ) {
        self.title = title
        self.tag = tag
        self.figures = figures
        self.detail = detail
        self.standings = standings
        self.next = next
        self.spoken = spoken
        self.opening = opening
        self.open = open
    }

    public var body: some View {
        if let open {
            Button(action: open) { row }
                .buttonStyle(LogRowStyle())
                .accessibilityLabel(spoken)
                .voiceControlNames(title)
                .accessibilityValue(!isInPlace ? "" : isOpen ? "Expanded" : "Collapsed")
                .accessibilityHint(isOpen ? "Hides its sets" : "Shows its sets")
        } else {
            row
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var isInPlace: Bool {
        if case .inPlace = opening { true } else { false }
    }

    private var isOpen: Bool {
        if case .inPlace(isOpen: true) = opening { true } else { false }
    }

    private var row: some View {
        RailStack {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.sm) {
                titleAndTag
                if open != nil {
                    Image(systemName: isInPlace ? "chevron.down" : "chevron.forward")
                        .font(.ppRowTitle)
                        .imageScale(.small)
                        .rotationEffect(.degrees(isOpen ? -180 : 0))
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            if let figures {
                Text(AttributedString.monoNumbers(figures, font: .ppRowDetailNumber))
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.done))
                    .padding(.top, Spacing.xxs)
            }
            // What it says in place of what it opens.
            Fold(isOpen: !isOpen, isKept: true) {
                shutLines
                    .tellsHeight(of: .shutLines)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.md)
        .contentShape(.rect)
    }

    private var shutLines: some View {
        RailStack {
            if let detail {
                Text(arrows + AttributedString.monoNumbers(detail, font: .ppRowDetailNumber))
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.top, Spacing.xxs)
            }
            if let next {
                let numbers = Text(AttributedString.monoNumbers(next, font: .ppRowDetailNumber))
                    .foregroundStyle(.pp(.textPrimary))
                Text("Next time \(numbers)")
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .padding(.top, Spacing.xxs)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var arrows: AttributedString {
        standings.reduce(into: AttributedString()) { arrows, standing in
            var arrow = AttributedString(standing.arrow.trimmingPrefix("\u{00A0}") + "\u{00A0}")
            arrow.foregroundColor = .pp(standing.color)
            arrow.font = .ppRowDetailNumber.weight(.semibold)
            arrows += arrow
        }
    }

    private var titleAndTag: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.sm))
        return layout {
            Text(title)
                .font(.ppWorkoutName)
                .foregroundStyle(.pp(.textPrimary))
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            tag.map(tagText)
        }
    }

    private func tagText(_ tag: LogTag) -> some View {
        let isGain = if case .gain = tag {
            true
        } else {
            false
        }
        let text = switch tag {
        case let .gain(text), let .quiet(text): text
        }
        let weight: Font.Weight = isGain ? .semibold : .regular
        let color: ColorToken = isGain ? .accentThin : .textSecondary
        return Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber.weight(weight)))
            .font(.ppRowDetail.weight(weight))
            .foregroundStyle(.pp(color))
            .fixedSize()
    }
}

/// The row dims under a finger, as a key does (`keyPress(isPressed:)`).
private struct LogRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .keyPress(isPressed: configuration.isPressed)
    }
}

#Preview {
    ScrollView {
        VStack(spacing: 0) {
            LogRow("Upper body", detail: "Thu, Nov 19 · 51 min", spoken: "Upper body")
            LogRow(
                "Dumbbell bench press",
                tag: .gain("+5 lb"),
                figures: "10 × 30 lb/side · 10 × 30 lb/side",
                spoken: "Dumbbell bench press",
            )
            LogRow(
                "Plank",
                tag: .quiet("Same"),
                figures: "1:00 · 1:00 · 0:48",
                detail: "Planned 1m",
                standings: [.less],
                spoken: "Plank",
            ) { }
            LogRow(
                "Barbell row",
                tag: .quiet("\u{2212}10 lb"),
                figures: "8 × 135 lb",
                spoken: "Row",
            )
        }
        .padding(.horizontal, Spacing.md)
    }
    .background(Color.pp(.background))
}
