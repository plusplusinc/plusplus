#if os(iOS)
import SwiftUI

/// A ride's heart rate target in its sheet, looking and opening as the `ValueRow`s beside it do:
/// "121–138" with "Zone 2" under the label, or "Off". Open, it holds a choice of Off and the
/// zones, and under it two wheels for the low and the high (`RangeWheels`), turning to a zone
/// picked. A wheel turned by hand reports its value, and the choice then has none picked.
/// `choicesNote`, under the choices, says where the zones come from, or what they need.
public struct HeartRateTargetRow: View {
    let note: String?
    let value: String
    let spokenValue: String
    let choices: [Choice]
    let choicesNote: String?
    let picked: Int?
    let low: Int
    let high: Int
    let lows: [Int]
    let highs: [Int]
    let isOpen: Bool
    let onToggle: () -> Void
    let onPick: (Int) -> Void
    let onLow: (Int) -> Void
    let onHigh: (Int) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public struct Choice: Equatable, Sendable {
        let id: Int
        let title: String
        /// "Zone 2", for "2".
        let spoken: String

        public init(id: Int, title: String, spoken: String) {
            self.id = id
            self.title = title
            self.spoken = spoken
        }
    }

    public init(
        note: String?,
        value: String,
        spokenValue: String,
        choices: [Choice],
        choicesNote: String? = nil,
        picked: Int?,
        low: Int,
        high: Int,
        lows: [Int],
        highs: [Int],
        isOpen: Bool,
        onToggle: @escaping () -> Void,
        onPick: @escaping (Int) -> Void,
        onLow: @escaping (Int) -> Void,
        onHigh: @escaping (Int) -> Void,
    ) {
        self.note = note
        self.value = value
        self.spokenValue = spokenValue
        self.choices = choices
        self.choicesNote = choicesNote
        self.picked = picked
        self.low = low
        self.high = high
        self.lows = lows
        self.highs = highs
        self.isOpen = isOpen
        self.onToggle = onToggle
        self.onPick = onPick
        self.onLow = onLow
        self.onHigh = onHigh
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            controls
                .fixedSize(horizontal: false, vertical: true)
                .opacity(isOpen ? 1 : 0)
                .allowsHitTesting(isOpen)
                .accessibilityShown(isOpen)
                .frame(maxWidth: .infinity)
                .frame(height: isOpen ? nil : 0, alignment: .top)
                .clipped()
        }
        .valueRowFill()
        .sensoryFeedback(.picked, trigger: picked)
    }

    private var header: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.sm))
            : AnyLayout(HStackLayout(spacing: Spacing.sm))
        return layout {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text("Target heart rate")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                if let note {
                    Text(note)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            if !stacked {
                Spacer()
            }
            ValueText(text: value, number: nil)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ValueRowFill.inset)
        .geometryGroup()
        .contentShape(.rect)
        .onTapGesture(perform: onToggle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.map { "Target heart rate, \($0)" } ?? "Target heart rate")
        .accessibilityValue(spokenValue)
        .accessibilityHint(isOpen ? "Closes its choices." : "Opens its choices.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onToggle() }
    }

    /// The largest text at which "Off" and five zones, or two numbers and "bpm", fit in a row; the
    /// value over them grows on.
    private static let largestInARow = DynamicTypeSize.accessibility2

    private var controls: some View {
        VStack(spacing: Spacing.sm) {
            SegmentedChoice(
                label: "Target heart rate",
                values: choices.map(\.id),
                selection: picked,
                // Words, not zones' numbers, are too wide side by side.
                isStacked: dynamicTypeSize.isAccessibilitySize && choices.count < 3,
                pick: onPick,
            ) { id, isPicked in
                let choice = choices.first { $0.id == id }
                SegmentTitle(title: choice?.title ?? "", isPicked: isPicked)
                    .accessibilityLabel(choice?.spoken ?? "")
            }
            .dynamicTypeSize(...(choices.count < 3 ? .accessibility5 : Self.largestInARow))
            if let choicesNote {
                Text(choicesNote)
                    .font(.ppRowDetail)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, ValueRowFill.inset - ValueRowFill.controlInset)
            }
            RangeWheels(
                lower: low,
                upper: high,
                lowerValues: lows,
                upperValues: highs,
                words: .init(
                    unit: String(localized: "bpm"),
                    spokenUnit: String(localized: "beats per minute"),
                    lower: String(localized: "Lowest"),
                    upper: String(localized: "Highest"),
                ),
                onLower: onLow,
                onUpper: { $0.map(onHigh) },
            )
            .dynamicTypeSize(...Self.largestInARow)
        }
        .padding([.bottom, .horizontal], ValueRowFill.controlInset)
    }
}

#Preview {
    @Previewable @State var isOpen = true
    @Previewable @State var picked: Int? = 2
    HeartRateTargetRow(
        note: picked.map { "Zone \($0)" } ?? "Your own range",
        value: "121–138",
        spokenValue: "121 to 138 beats per minute",
        choices: [.init(id: 0, title: "Off", spoken: "Off")]
            + (1 ... 5).map { .init(id: $0, title: "\($0)", spoken: "Zone \($0)") },
        picked: picked,
        low: 121,
        high: 138,
        lows: Array(30 ... 249),
        highs: Array(31 ... 250),
        isOpen: isOpen,
        onToggle: { withAnimation(.tapChange) { isOpen.toggle() } },
        onPick: { picked = $0 },
        onLow: { _ in picked = nil },
        onHigh: { _ in picked = nil },
    )
    .padding()
    .background(Color.pp(.background))
}
#endif
