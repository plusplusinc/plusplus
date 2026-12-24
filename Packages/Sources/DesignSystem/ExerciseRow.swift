import SwiftUI

/// An exercise in a finished workout's page (`HeartRateScroll`): its row, and what a tap on it
/// opens under it, both on one card while it is open (`exerciseCard(_:isOpen:)`). `opened` and
/// its state are there only until it has shut.
public struct ExerciseRow<Opened: View>: View {
    private let id: String
    private let isOpen: Bool
    private let row: (_ toggle: @escaping () -> Void) -> LogRow
    private let opened: Opened

    @Environment(\.pageScroll) private var pageScroll

    /// `row` gives the exercise's own, which opens with the closure it is handed.
    public init(
        _ id: String,
        isOpen: Bool,
        row: @escaping (_ toggle: @escaping () -> Void) -> LogRow,
        @ViewBuilder opened: () -> Opened,
    ) {
        self.id = id
        self.isOpen = isOpen
        self.row = row
        self.opened = opened()
    }

    public var body: some View {
        RailStack {
            row { pageScroll.toggle(id) }
            Fold(isOpen: isOpen) {
                opened
                    .padding(.bottom, Spacing.md)
                    .tellsHeight(of: .opened)
            }
        }
        .environment(\.exerciseInScroll, id)
        .exerciseCard(id, isOpen: isOpen)
        .heartRateRow(id)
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
