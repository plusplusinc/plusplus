#if os(iOS)
import SwiftUI

/// A named card of rows, always open, as a subroutine's on Routine (`SubroutineCard`): its name
/// and its menu (`RowCardHeader`); under them, the `middle`, if the card has one; the `rows`
/// given (`GripRow`); and at its foot a button that adds one (`AddToCardRow`). The lines over the
/// first row and over the foot run edge to edge across the card, one line with no row between
/// them; those between the rows are inset.
public struct RowCard<MenuItems: View, Middle: View, Rows: View>: View {
    private let name: String
    private let menuID: String
    private let hasRows: Bool
    private let addTitle: LocalizedStringKey
    private let addID: String
    private let add: () -> Void
    private let menu: MenuItems
    private let middle: Middle
    private let rows: Rows

    /// `menuID` and `addID` are the accessibility identifiers of its menu and of the button at its
    /// foot, whose words are `addTitle`. `hasRows` is whether any of `rows` shows.
    public init(
        _ name: String,
        menuID: String,
        hasRows: Bool,
        addTitle: LocalizedStringKey,
        addID: String,
        add: @escaping () -> Void,
        @ViewBuilder menu: () -> MenuItems,
        @ViewBuilder middle: () -> Middle,
        @ViewBuilder rows: () -> Rows,
    ) {
        self.name = name
        self.menuID = menuID
        self.hasRows = hasRows
        self.addTitle = addTitle
        self.addID = addID
        self.add = add
        self.menu = menu()
        self.middle = middle()
        self.rows = rows()
    }

    public var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                RowCardHeader(name: name, menuID: menuID, menu: menu)
                middle
            }
            .overlay(alignment: .bottom) { fullLine.opacity(hasRows ? 1 : 0) }
            rows
            AddToCardRow(title: addTitle, add: add)
                .accessibilityIdentifier(addID)
                .overlay(alignment: .top) { fullLine }
        }
    }

    /// A line past the card's padding, to its edges.
    private var fullLine: some View {
        RowLine().padding(.horizontal, -Spacing.md)
    }
}

/// The top of a card of rows: its name on one line, cut where it runs out, which VoiceOver reads
/// as the card's header, and at the other end its menu.
private struct RowCardHeader<MenuItems: View>: View {
    let name: String
    let menuID: String
    let menu: MenuItems

    var body: some View {
        HStack(spacing: Spacing.sm) {
            Text(name)
                .font(.ppCardName)
                .foregroundStyle(.pp(.textPrimary))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            Menu {
                menu
            } label: {
                Image(systemName: "ellipsis")
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textSecondary))
                    .frame(
                        minWidth: Touch.minimum,
                        minHeight: Touch.minimum,
                        alignment: .trailing,
                    )
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            // In this order where it opens upward too.
            .menuOrder(.fixed)
            .accessibilityLabel("More")
            .accessibilityIdentifier(menuID)
        }
        .padding(.vertical, Spacing.xs)
    }
}

/// The last row of a card of rows, such as "Add workout", a button all across: a green + centered
/// where the rows' grips are, and its words where their names start beside one.
private struct AddToCardRow: View {
    let title: LocalizedStringKey
    let add: () -> Void

    var body: some View {
        Button(action: add) {
            GripRoom(shown: 1) {
                DotGrip()
                    .hidden()
                    .overlay { GreenPlus() }
                Text(title)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .font(.ppWorkoutName)
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

#Preview("No middle") {
    RowCard(
        "Push-ups",
        menuID: "more",
        hasRows: true,
        addTitle: "Add exercise",
        addID: "add",
        add: { },
        menu: { Button("Rename…", systemImage: "pencil") { } },
        middle: { },
        rows: {
            SubroutineRow("Incline push-up", place: 1)
            SubroutineRow("Push-up", place: 2).environment(\.isLastRow, true)
        },
    )
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
#endif
