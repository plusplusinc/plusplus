import DesignSystem
import SwiftUI

extension WeekScreen {
    /// The Workouts card: `rows` in a scroll view of their own, which the page caps
    /// (`CappedStack`) so Shuffle's card stays on the screen, then "Add workout", fixed at the
    /// card's foot under a line across the card's whole width, there only while a row `hasRows`
    /// above it, outside the scroll. The scroll view spans the card's width,
    /// so a held row's card, wider than its row, is never cut at the sides; it clips only above
    /// and below. It bounces only while the rows overflow it, showing nothing but the card's own
    /// well past an end, and shades the edge a row runs on past (`scrollEdgeShades`).
    func listCard(hasRows: Bool, @ViewBuilder rows: () -> some View) -> some View {
        Card("Workouts") {
            ScrollView {
                rows()
                    .padding(.horizontal, Spacing.md)
            }
            .padding(.horizontal, -Spacing.md)
            .scrollBounceBehavior(.basedOnSize)
            // An added row's place opening at the end grows the rows up, so it opens in sight.
            .defaultScrollAnchor(isEntering ? .bottom : nil, for: .sizeChanges)
            .scrollClipDisabled()
            .mask { Rectangle().padding(.horizontal, -Spacing.xl) }
            .scrollPosition($scrollPosition)
            // A held row scrolls the list while it overflows, else the page (`body`).
            .railAutoscroll($scrollPosition, isEnabled: listOverflows)
            .onScrollGeometryChange(for: Bool.self, of: \.isAtEnd) { isListEndInView = $1 }
            .onScrollGeometryChange(for: Bool.self, of: \.overflows) { listOverflows = $1 }
            .scrollEdgeShades(topRadius: Radius.card)
            addRow(hasRows: hasRows)
        }
        .sensoryFeedback(.rowPlaced, trigger: landings)
    }

    /// The least the Workouts card is capped to: one and a half rows of the list, and "Add
    /// workout".
    var listMinimum: CGFloat {
        rowHeight * 1.5 + addRowHeight
    }

    private func addRow(hasRows: Bool) -> some View {
        Button {
            addDetent = .medium
            isAdding = true
        } label: {
            HStack(alignment: .center, spacing: 0) {
                GripPlace {
                    Image(systemName: "plus")
                        .foregroundStyle(.pp(.accent))
                        .accessibilityHidden(true)
                }
                Text("Add workout")
                    .font(.ppWorkoutName)
                    .foregroundStyle(.pp(.textPrimary))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Spacing.md)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        // Edge to edge across the card, under the rows, whose own lines stay inset; none with
        // no row above it, fading as the first row enters or the last leaves.
        .overlay(alignment: .top) {
            RowLine()
                .padding(.horizontal, -Spacing.md)
                .opacity(hasRows ? 1 : 0)
                .animation(reduceMotion ? .fade : .railChange, value: hasRows)
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.height) { addRowHeight = $0 }
        .onScrollVisibilityChange(threshold: 0.9) { isAddRowInView = $0 }
        .accessibilityIdentifier("week.add")
    }
}

extension ScrollGeometry {
    /// Whether the content's end is in sight.
    fileprivate var isAtEnd: Bool {
        contentSize.height - visibleRect.maxY <= 1
    }

    /// Whether the content is taller than the scroll view, so it scrolls.
    fileprivate var overflows: Bool {
        contentSize.height > containerSize.height + 1
    }
}
