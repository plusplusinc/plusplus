import SwiftUI

/// Which side of a set done one side at a time the numbers under it change: "Left" and "Right",
/// each over its own numbers, "10 × 30 lb", in the look of `PlanChoice`. A tap picks a side. At
/// the accessibility sizes the two stack.
public struct SideChoice<ID: Hashable>: View {
    public struct Side: Identifiable {
        public let id: ID
        let name: String
        let numbers: String
        /// "10 reps, 30 pounds", for VoiceOver.
        let spoken: String

        public init(id: ID, name: String, numbers: String, spoken: String) {
            self.id = id
            self.name = name
            self.numbers = numbers
            self.spoken = spoken
        }
    }

    private let sides: [Side]
    private let picked: ID
    private let pick: (ID) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(_ sides: [Side], picked: ID, pick: @escaping (ID) -> Void) {
        self.sides = sides
        self.picked = picked
        self.pick = pick
    }

    public var body: some View {
        SegmentedChoice(
            label: "Side",
            values: sides.map(\.id),
            selection: picked,
            isInRow: false,
            isStacked: dynamicTypeSize.isAccessibilitySize,
            pick: pick,
        ) { id, isPicked in
            sides.first { $0.id == id }.map { side in
                SegmentNumbers(
                    title: side.name,
                    lines: [side.numbers],
                    isPicked: isPicked,
                ) { numbers, font in
                    var text = AttributedString.monoNumbers(numbers, font: font)
                    text.foregroundColor = .pp(.textPrimary)
                    return text
                }
                .accessibilityLabel("\(side.name), \(side.spoken)")
            }
        }
        // Both as tall as the taller.
        .fixedSize(horizontal: false, vertical: true)
    }
}

#Preview {
    @Previewable @State var picked = 0
    SideChoice(
        [
            .init(id: 0, name: "Left", numbers: "10 × 30 lb", spoken: "10 reps, 30 pounds"),
            .init(id: 1, name: "Right", numbers: "8 × 25 lb", spoken: "8 reps, 25 pounds"),
        ],
        picked: picked,
    ) { side in
        withAnimation(.quickChange) { picked = side }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
