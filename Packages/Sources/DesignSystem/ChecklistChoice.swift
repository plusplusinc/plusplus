#if os(iOS)
import SwiftUI

/// A choice a checked item of a `Checklist` opens under its row: how many dumbbells, One or Two.
public struct ChecklistChoice {
    /// What is chosen, "How many dumbbells", which only VoiceOver reads.
    let label: String
    let options: [String]
    /// The place in `options` of the one picked.
    let picked: Binding<Int>

    public init(label: String, options: [String], picked: Binding<Int>) {
        self.label = label
        self.options = options
        self.picked = picked
    }
}

/// The choice as a row of its own, close under the item's with no line between, so the two read
/// as one row grown taller while a tap here can't uncheck the item. It runs from the item's name
/// to its circle.
struct ChecklistChoiceRow: View {
    let choice: ChecklistChoice

    /// The picked part shows once the options have their places. It is laid out from theirs, and
    /// there from the start it swept in from the whole width: UIKit animates everything that
    /// moves in a row it is inserting, past SwiftUI's own animations.
    @State private var isLaidOut = false

    var body: some View {
        SegmentedChoice(
            label: choice.label,
            values: Array(choice.options.indices),
            selection: isLaidOut ? choice.picked.wrappedValue : nil,
            isInRow: false,
            pick: { choice.picked.wrappedValue = $0 },
            part: { SegmentTitle(title: choice.options[$0], isPicked: $1) },
        )
        .animation(.tapChange, value: choice.picked.wrappedValue)
        .onAppear { isLaidOut = true }
        .sensoryFeedback(.picked, trigger: choice.picked.wrappedValue)
        // The line under it starts where the other rows' do, not at the first option's word.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .listRowInsets(.top, 0)
        .listRowInsets(.bottom, Spacing.md)
        .listRowBackground(Color.pp(.background))
        .listRowSeparator(.hidden, edges: .top)
    }
}

#Preview {
    @Previewable @State var checked: Set = ["Dumbbells"]
    @Previewable @State var picked = 0
    NavigationStack {
        Checklist(
            title: "Equipment",
            items: ["Bench", "Dumbbells", "EZ bar", "Kettlebell"],
            checked: $checked,
            choice: { item in
                item == "Dumbbells" && checked.contains(item)
                    ? ChecklistChoice(
                        label: "How many dumbbells",
                        options: ["One", "Two"],
                        picked: $picked,
                    ) : nil
            },
            name: { $0 },
        )
    }
}
#endif
