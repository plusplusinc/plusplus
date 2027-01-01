#if os(iOS)
import SwiftUI

/// The filled circle with a check at the end of a row, shown while it `isChecked`. Unchecked it has
/// no empty circle, as a tap on such a row acts at once, but keeps the circle's room, so no name
/// rewraps as the check moves from one row to another.
public struct RowCheck: View {
    private let isChecked: Bool

    public init(isChecked: Bool) {
        self.isChecked = isChecked
    }

    public var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .checkOnAccent()
            .font(.ppCheckMark)
            .opacity(isChecked ? 1 : 0)
            .accessibilityHidden(true)
    }
}

/// A row's name over its detail line, and its check (`RowCheck`). The name wraps where its own
/// size runs out of room, unlike a workout's row (`RowLabel`), whose name breaks where it will
/// once it has grown.
public struct CheckedRowLabel: View {
    private let title: String
    private let detail: String?
    private let isChecked: Bool

    public init(title: String, detail: String?, isChecked: Bool) {
        self.title = title
        self.detail = detail
        self.isChecked = isChecked
    }

    public var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                Text(title)
                    .font(.ppRowTitle)
                    .foregroundStyle(.pp(.textPrimary))
                detail.map {
                    Text($0)
                        .font(.ppRowDetail)
                        .foregroundStyle(.pp(.textSecondary))
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            RowCheck(isChecked: isChecked)
        }
    }
}

/// An exercise's row in a progression's card (`RowCard`): its name over its equipment, the one
/// being swapped or customized checked (`CheckedRowLabel`), with a grip where a hold moves it
/// (`GripRow`).
public struct ProgressionRow: View {
    private let name: String
    private let equipment: String?
    private let isChecked: Bool
    private let hasGrip: Bool

    public init(_ name: String, equipment: String?, isChecked: Bool, hasGrip: Bool = false) {
        self.name = name
        self.equipment = equipment
        self.isChecked = isChecked
        self.hasGrip = hasGrip
    }

    public var body: some View {
        GripRow(hasGrip: hasGrip) {
            CheckedRowLabel(title: name, detail: equipment, isChecked: isChecked)
                .padding(.vertical, Spacing.sm + Spacing.xs)
        }
    }
}

#Preview {
    VStack(spacing: Spacing.sm + Spacing.xs) {
        RowCard(
            "Bench press",
            menuID: "more",
            hasRows: true,
            addTitle: "Add exercise",
            addID: "add",
            add: { },
            menu: { Button("Rename…", systemImage: "pencil") { } },
            middle: { },
            rows: {
                ProgressionRow(
                    "Dumbbell bench press",
                    equipment: "Bench, dumbbells",
                    isChecked: true,
                    hasGrip: true,
                )
                ProgressionRow(
                    "Barbell bench press",
                    equipment: "Barbell, bench",
                    isChecked: false,
                    hasGrip: true,
                )
                .environment(\.isLastRow, true)
            },
        )
        AddPill("Add to another progression") { }
    }
    .padding(Spacing.md)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Color.pp(.background))
}
#endif
