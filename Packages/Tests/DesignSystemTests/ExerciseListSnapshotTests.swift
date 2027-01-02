// Runs only where UIKit exists, so `swift test` on macOS compiles it away and stays fast.
#if canImport(UIKit) && !os(watchOS)

import SwiftUI
import Testing
@testable import DesignSystem

/// The parts of Add exercise drawn here: the bar's search, closed and open, with the leading
/// button it covers, the checklist Customize pushes, and the filters' row of buttons (the
/// Workouts list's too), chips, offer line, Create row, and Also needs heading. The screens live in
/// the
/// app, which has no test target; the search's motion, its glass (which a snapshot doesn't
/// draw), and Add exercise's title (placed from the item's measured frame, which a snapshot
/// draws before it is measured) are checked on the simulator.
@Suite("Exercise list")
struct ExerciseListSnapshotTests {
    private static let screenWidth: CGFloat = 390

    /// The bar's item, between the bar's margins, over the screen's background.
    private func bar(isOpen: Bool, @ViewBuilder leading: () -> some View) -> some View {
        BarSearchField(
            text: .constant(""),
            phase: .constant(isOpen ? .open : .closed),
            prompt: "Search",
            width: Self.screenWidth - 2 * Spacing.md,
            leading: leading,
        )
        .padding(Spacing.md)
        .frame(maxWidth: .infinity)
        .background(Color.pp(.background))
    }

    /// Close as Add exercise draws it: the system's X in a glass circle.
    private var close: some View {
        Button(role: .close) { } label: {
            Label("Close", systemImage: "xmark").labelStyle(.iconOnly)
        }
        .font(.body.weight(.medium))
        .buttonStyle(.barGlass(width: 0))
    }

    @Test("Closed with Close: the system's X leads the bar, as Add exercise's")
    func closedBesideClose() {
        assertThemedSnapshots(of: bar(isOpen: false) { close }, width: Self.screenWidth)
    }

    @Test("Open, the field spans the bar in Close's place, its X where the search button was")
    func openOverClose() {
        assertThemedSnapshots(of: bar(isOpen: true) { close }, width: Self.screenWidth)
    }

    @Test("The checklist: an empty gray circle per row, filled green with a check once checked")
    func checklist() {
        let groups = ["Chest", "Back", "Shoulders", "Arms", "Legs", "Core"]
        assertThemedSnapshots(
            of: NavigationStack {
                Checklist(
                    title: "Muscle groups",
                    items: groups,
                    checked: .constant(["Back", "Shoulders"]),
                ) { $0 }
            }
            .frame(height: 560),
            width: Self.screenWidth,
        )
    }

    /// Customize's Equipment from Medicine ball down: pieces of the person's own among the
    /// built-ins by name, each with a hold menu, ending in the row that creates one.
    private func equipment(
        _ items: [String],
        checked: Set<String>,
        create: String,
        choice: ((String) -> ChecklistChoice?)? = nil,
    ) -> some View {
        NavigationStack {
            Checklist(
                title: "Equipment",
                items: items,
                checked: .constant(checked),
                create: ChecklistCreate(title: create) { },
                menu: { _ in ChecklistMenu(onEdit: { }, onDelete: { }) },
                choice: choice,
                name: { $0 },
            )
        }
    }

    @Test("Rows on the background, no card, then Create equipment, its line from the row's edge")
    func checklistWithOwnPieces() {
        assertThemedSnapshots(
            of: equipment(
                ["Medicine ball", "Pull-up bar", "Rings", "TRX"],
                checked: ["TRX"],
                create: "Create equipment",
            )
            // Room for Create equipment at AX5 too.
            .frame(height: 720),
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("Dumbbells' menu of how many before its check, the row no taller; at AX5, under its name")
    func checklistWithChoice() {
        let choice = ChecklistChoice(
            "How many dumbbells",
            options: ["One", "Two"],
            picked: .constant(1),
        )
        assertThemedSnapshots(
            of: equipment(
                ["Bench", "Dumbbells", "Kettlebell"],
                checked: ["Bench", "Dumbbells"],
                create: "Create equipment",
                choice: { $0 == "Dumbbells" ? choice : nil },
            )
            // Room for Create equipment at AX5 too.
            .frame(height: 720),
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("The checklist narrowed to a name no piece has: its Create row alone, with the name")
    func checklistCreateTyped() {
        assertThemedSnapshots(
            of: equipment([], checked: [], create: "Create equipment \u{201C}Foam roller\u{201D}")
                // Room for the whole row at AX5 too.
                .frame(height: 360),
            width: Self.screenWidth,
        )
    }

    private static func properties(hasWeight: Binding<Bool>?, unit: String?) -> some View {
        Form {
            EquipmentProperties(
                hasWeight: hasWeight,
                unit: .constant(unit),
                appUnit: "Pounds",
                of: ["Pounds", "Kilograms"],
            ) { $0 }
        }
        .scrollContentBackground(.hidden)
        .background(Color.pp(.background))
        .frame(height: 400)
    }

    @Test("Create equipment's Properties: Weight, its switch on, then Weight unit, as the app's")
    func equipmentProperties() {
        assertThemedSnapshots(
            of: Self.properties(hasWeight: .constant(true), unit: nil),
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("With Weight off there is no unit to choose; a built-in has only its unit")
    func equipmentPropertiesAlone() {
        assertThemedSnapshots(
            of: HStack(spacing: 0) {
                Self.properties(hasWeight: .constant(false), unit: "Kilograms")
                Self.properties(hasWeight: nil, unit: "Kilograms")
            },
            width: Self.screenWidth * 2,
        )
    }

    /// The filter buttons in the row both bars share (`FilterButtonRow`), its room under them
    /// included: one line that scrolls sideways, led by Clear while a filter is on.
    private func filterRow(_ labels: [(String, Bool)]) -> some View {
        let isOn = labels.contains { $0.1 }
        return FilterButtonRow(isOn: isOn, shows: isOn) { } buttons: {
            ForEach(labels, id: \.0) { FilterLabel($0.0, choice: $0.1 ? $0.0 : nil) }
        }
    }

    @Test("The filter buttons, off: three alike, a capsule each, name and chevron, in light too")
    func filtersOff() {
        assertThemedSnapshots(
            of: filterRow([("Muscle", false), ("Kind", false), ("Equipment", false)])
                .padding(.top, Spacing.sm)
                .background(Color.pp(.background)),
            width: Self.screenWidth,
            includingLight: true,
        )
    }

    @Test("The filter buttons with choices, light, after Clear's ×, a circle their height")
    func filtersOn() {
        assertThemedSnapshots(
            of: filterRow([("Chest, Back", true), ("Mobility", true), ("Dumbbells, Bench", true)])
                .padding(.top, Spacing.sm)
                .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }

    @Test("One offer under the filter buttons: its button beside the words, alone at AX5")
    func oneOffer() {
        assertThemedSnapshots(
            of: VStack(alignment: .leading, spacing: 0) {
                filterRow([("Muscle", false), ("Kind", false), ("Equipment", false)])
                // As Add exercise's bar spaces the line under the row.
                FilterOfferLine(offers: [.init(title: "Back", filterName: "Muscle") { }])
                    .padding(.horizontal, Spacing.md)
                    .padding(.top, Spacing.xs)
                    .padding(.bottom, Spacing.sm)
            }
            .padding(.top, Spacing.sm)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }

    @Test("Two offers: a row right after the words, alone one under another at AX5")
    func twoOffers() {
        assertThemedSnapshots(
            of: FilterOfferLine(offers: [
                .init(title: "Back", filterName: "Muscle") { },
                .init(title: "Dumbbells", filterName: "Equipment") { },
            ])
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }

    @Test("Three long offers, too wide for a row beside the words, show alone")
    func threeLongOffers() {
        assertThemedSnapshots(
            of: FilterOfferLine(offers: [
                .init(title: "Medicine ball", filterName: "Equipment") { },
                .init(title: "Balance board", filterName: "Equipment") { },
                .init(title: "Mobility", filterName: "Kind") { },
            ])
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }

    @Test("The equipment chips wrap, the chosen ones light; the title and the × stack at AX5")
    func equipmentChips() {
        let items = [
            "No equipment", "Dumbbells", "Kettlebell", "Barbell", "Medicine ball",
            "Bench", "Band", "Pull-up bar", "Rings", "Balance board",
        ]
        assertThemedSnapshots(
            of: ChipSheet(
                title: "Equipment",
                items: items,
                chosen: .constant(["No equipment", "Dumbbells"]),
                name: { $0 },
                onDone: { },
            )
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }

    @Test("Nothing matching: Create with what it carries, over Also needs a bench and its row")
    func nothingMatching() {
        assertThemedSnapshots(
            of: VStack(alignment: .leading, spacing: Spacing.md) {
                CreateLabel(title: "Create exercise", detail: "Chest, Dumbbells")
                NeedsHeader(needed: "a bench", addTitle: "Bench") { }
                RowLabel(title: "Dumbbell bench press", detail: "Dumbbells, bench")
            }
            .padding(Spacing.md)
            .background(Color.pp(.background)),
            width: Self.screenWidth,
        )
    }
}

#endif
