#if os(iOS)
import SwiftUI

/// A list pushed from one of New exercise's rows, Muscle groups or Equipment: every item, any
/// number checked, a tap toggling one. A plain list, its rows straight on the screen's
/// background with no card around them, as Add exercise's are. Rows with their own marks rather
/// than
/// `List(selection:)`, which needs edit mode on iPhone. Every row ends in a circle: empty and
/// gray while unchecked, so an untouched list already says any number can be checked, and
/// filled green with a cut-out check once checked.
/// The two crossfade in the same spot on the tap's quick curve, so a row's text never moves. Each
/// tap plays the system's selection tick. No note under the list: the
/// screen's title says what it is.
///
/// Given `create`, the list ends in a row that makes a new item: a green + and the row's
/// words in the rows' own color and weight ("Create equipment", or Create "Blocks"), under a line
/// that starts where the rows' words do, at the +, not past it. Given `menu`, holding an item that
/// has one opens the system's context
/// menu: Edit… and, where it can go, in red, Delete. Muscle groups have neither, and draw as
/// before. An item `choice` gives one shows it as a menu before its circle while it does, or
/// under its name where the two don't fit on a line (`ChecklistChoice`); a tap on it opens it, and
/// one anywhere else on the row toggles the item. Given a `revealed` item, the list scrolls it to
/// the middle, or as near as its ends allow, once it is in the list: an item just created, which
/// would otherwise sit below the fold as search closes and the list fills back in from its top.
public struct Checklist<Item: Hashable>: View {
    let title: String
    let items: [Item]
    @Binding var checked: Set<Item>
    let name: (Item) -> String
    let create: ChecklistCreate?
    let menu: ((Item) -> ChecklistMenu?)?
    let choice: ((Item) -> ChecklistChoice?)?
    let revealed: Item?

    /// A line of a row's words, about: what the choice's menu takes of the row's height, its touch
    /// reaching past it, so the row is as tall with it as without.
    @ScaledMetric(relativeTo: .body) private var lineHeight: CGFloat = 20

    public init(
        title: String,
        items: [Item],
        checked: Binding<Set<Item>>,
        create: ChecklistCreate? = nil,
        menu: ((Item) -> ChecklistMenu?)? = nil,
        choice: ((Item) -> ChecklistChoice?)? = nil,
        revealed: Item? = nil,
        name: @escaping (Item) -> String,
    ) {
        self.title = title
        self.items = items
        _checked = checked
        self.create = create
        self.menu = menu
        self.choice = choice
        self.revealed = revealed
        self.name = name
    }

    public var body: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(items, id: \.self) { item in
                    row(item)
                        .modifier(ChecklistHold(menu: menu?(item)))
                        // No line over the first row, ruling off the title, as in Add exercise.
                        .listRowSeparator(item == items.first ? .hidden : .automatic, edges: .top)
                }
                create.map(createRow)
            }
            .listStyle(.plain)
            .headerGround()
            // Once the item is in the list: a created item can reach `items` an update after
            // it is revealed, and a scroll to an id the list lacks does nothing.
            .onChange(of: revealed.flatMap { items.contains($0) ? $0 : nil }) { _, item in
                guard let item else { return }
                withAnimation(.scroll) { proxy.scrollTo(item, anchor: .center) }
            }
        }
        .sensoryFeedback(.picked, trigger: checked)
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func createRow(_ create: ChecklistCreate) -> some View {
        Button(action: create.action) {
            HStack(spacing: Spacing.md) {
                GreenPlus()
                Text(create.title)
                    .foregroundStyle(Color.pp(.textPrimary))
            }
        }
        // The line above it starts at the row's edge, not at its words past the +, as Add
        // exercise's Create row's does; none under it, which would close the list.
        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
        .listRowBackground(Color.pp(.background))
        .listRowSeparator(.hidden, edges: items.isEmpty ? .all : .bottom)
        .accessibilityIdentifier("checklist.create")
    }

    private func row(_ item: Item) -> some View {
        let isChecked = checked.contains(item)
        let choice = choice?(item)
        return HStack {
            LineOrStack(spacing: choice == nil ? 0 : Spacing.sm) {
                // The list gives it the whole row's taps but the menu's. The menu is beside it,
                // not in its label, which would make the row a pop-up button to VoiceOver.
                Button {
                    if isChecked {
                        checked.remove(item)
                    } else {
                        checked.insert(item)
                    }
                } label: {
                    Text(name(item))
                        .foregroundStyle(Color.pp(.textPrimary))
                }
                // Beside a menu, VoiceOver's target would be no more than the words.
                .contentShape(.accessibility, .rect.inset(by: -Spacing.md))
                .accessibilityAddTraits(isChecked ? .isSelected : [])
                ZStack {
                    if let choice {
                        choiceMenu(choice)
                    }
                }
            }
            ZStack {
                Image(systemName: "circle")
                    .foregroundStyle(Color.pp(.textSecondary))
                    .opacity(isChecked ? 0 : 1)
                Image(systemName: "checkmark.circle.fill")
                    .checkOnAccent()
                    .opacity(isChecked ? 1 : 0)
            }
            .font(.ppCheckMark)
            // Set where it is drawn: a tap's own animation is lost on the way back to a pushed
            // list whose `checked` is the state of the screen under it, and so is one set on the
            // whole row.
            .animation(.tapChange, value: isChecked)
            .accessibilityHidden(true)
        }
        .listRowBackground(Color.pp(.background))
    }

    private func choiceMenu(_ choice: ChecklistChoice) -> some View {
        ChoiceMenu(
            title: choice.title,
            value: choice.picked,
            values: Array(choice.options.indices),
        ) { choice.options[$0] }
            .frame(height: lineHeight)
    }
}

/// A choice a checked item of a `Checklist` has: how many dumbbells, One or Two.
public struct ChecklistChoice {
    /// What is chosen, "How many dumbbells", which only VoiceOver reads.
    let title: LocalizedStringKey
    let options: [String]
    /// The place in `options` of the one picked.
    let picked: Binding<Int>

    public init(_ title: LocalizedStringKey, options: [String], picked: Binding<Int>) {
        self.title = title
        self.options = options
        self.picked = picked
    }
}

extension Image {
    /// A filled check mark, its check dark on the green, as a + is: cut out of the fill, it was
    /// the row's white on the green in Light, too faint to read.
    fileprivate func checkOnAccent() -> some View {
        symbolRenderingMode(.palette)
            .foregroundStyle(Color.pp(.onAccent), Color.pp(.accent))
    }
}

/// A checklist's last row, which makes a new item: its words and what it does.
public struct ChecklistCreate {
    let title: String
    let action: () -> Void

    public init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
}

/// What holding a checklist's item offers: Edit… and, for one that can go, Delete.
public struct ChecklistMenu {
    let onEdit: () -> Void
    let onDelete: (() -> Void)?

    public init(onEdit: @escaping () -> Void, onDelete: (() -> Void)?) {
        self.onEdit = onEdit
        self.onDelete = onDelete
    }
}

/// The system's context menu on an item that has one; nothing on one that doesn't.
private struct ChecklistHold: ViewModifier {
    let menu: ChecklistMenu?

    func body(content: Content) -> some View {
        if let menu {
            content.contextMenu {
                Group {
                    Button("Edit…", systemImage: "pencil", action: menu.onEdit)
                    if let onDelete = menu.onDelete {
                        Button(
                            "Delete",
                            systemImage: "trash",
                            role: .destructive,
                            action: onDelete,
                        )
                    }
                }
                // The system's colors, not the list's green, as Add exercise's hold menu.
                .tint(nil)
            }
        } else {
            content
        }
    }
}

#Preview {
    @Previewable @State var checked: Set = ["Back", "Shoulders"]
    NavigationStack {
        Checklist(
            title: "Muscle groups",
            items: ["Chest", "Back", "Shoulders", "Arms", "Legs", "Core"],
            checked: $checked,
        ) { $0 }
    }
}

#Preview("Equipment of your own") {
    @Previewable @State var checked: Set = ["Dowel", "Dumbbells"]
    @Previewable @State var picked = 1
    NavigationStack {
        Checklist(
            title: "Equipment",
            items: ["Balance board", "Blocks", "Dowel", "Dumbbells", "Pull-up bar", "Rings"],
            checked: $checked,
            create: ChecklistCreate(title: "Create equipment") { },
            menu: { item in
                ["Blocks", "Dowel"].contains(item)
                    ? ChecklistMenu(onEdit: { }, onDelete: { }) : nil
            },
            choice: { item in
                item == "Dumbbells" && checked.contains(item)
                    ? ChecklistChoice(
                        "How many dumbbells",
                        options: ["One", "Two"],
                        picked: $picked,
                    ) : nil
            },
            name: { $0 },
        )
    }
}
#endif
