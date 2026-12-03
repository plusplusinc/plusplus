import DesignSystem
import SwiftUI

extension WeekScreen {
    /// The Workouts card: `rows` in a scroll view of their own, which the page caps
    /// (`CappedStack`) so Shuffle's card stays on the screen, then "Add workout", fixed at the
    /// card's foot under a line across the card's whole width, there only while a row `hasRows`
    /// above it, outside the scroll. The scroll view spans the card's width,
    /// so a held row's card, wider than its row, is never cut at the sides; it clips only above
    /// and below. It bounces only while the rows overflow it, and shades the edge a row runs on
    /// past (`scrollEdgeShades`). Pulled past an end, it shows a few words there, as tall as the
    /// row beside them (`PastEndNote`), a fresh pick each pull (`pullWords`).
    func listCard(hasRows: Bool, @ViewBuilder rows: () -> some View) -> some View {
        Card("Workouts") {
            ScrollView {
                rows()
                    .pastEnd(
                        .top,
                        words: pullWords.above.map { Self.wordsAbove[$0] },
                        height: rowHeight,
                    )
                    .pastEnd(
                        .bottom,
                        words: pullWords.below.map { wordsBelow[$0 % wordsBelow.count] },
                        height: lastRowHeight,
                    )
                    .padding(.horizontal, Spacing.md)
            }
            .padding(.horizontal, -Spacing.md)
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled()
            .mask { Rectangle().padding(.horizontal, -Spacing.xl) }
            .scrollPosition($scrollPosition)
            .onScrollGeometryChange(for: ScrollExtent.self, of: ScrollExtent.init) {
                keepEndInView($1)
            }
            // A held row scrolls the list while it overflows, else the page (`body`).
            .railAutoscroll($scrollPosition, isEnabled: listOverflows)
            .onScrollGeometryChange(for: Bool.self, of: \.isAtEnd) { isListEndInView = $1 }
            .onScrollGeometryChange(for: Bool.self, of: \.overflows) { listOverflows = $1 }
            .onScrollGeometryChange(for: PullWords.Pulled.self, of: PullWords.Pulled.init) {
                pullWords.pull($0, to: $1, belowCount: wordsBelow.count)
            }
            .scrollEdgeShades(topRadius: Radius.card)
            addRow(hasRows: hasRows)
        }
        .sensoryFeedback(.rowPlaced, trigger: landings)
    }

    /// While an added row's place opens, scrolls with it, a frame at a time, so the list's end,
    /// in sight as the entry starts, stays in sight as the rows grow, and as the card grows to
    /// its cap and the rows begin to overflow it: the whole row ends in sight. It follows every
    /// change short of the end, not only growths, since a growth is reported before the scroll
    /// view has taken it (as the workout screen's `keepEndInView`).
    private func keepEndInView(_ extent: ScrollExtent) {
        guard isEntering, extent.scrolledY < extent.endY else { return }
        withTransaction(\.disablesAnimations, true) {
            scrollPosition.scrollTo(y: extent.endY)
        }
    }

    /// What shows past the list's top as it is pulled down.
    static let wordsAbove = [
        "the before-times",
        "long, long ago",
        "everything leading up to this moment",
        "day zero",
        "hey, eyes forward",
        "in the books",
        "--",
    ]

    /// What shows past the list's end as it is pulled up; with Shuffle on, one more.
    var wordsBelow: [String] {
        [
            "and so on and so forth",
            "++",
            "onwards and upwards",
            "keep at it",
            "once more into the fray",
            "\u{1F4C8}",
        ] + (session.weekPlan.ordering == .shuffle ? ["I don't know. Let's find out."] : [])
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

/// The words past each end of Routine's list, as indices into its phrases: a new pick, at
/// random and never the last one again, each time a pull past that end starts, kept while it
/// shows.
struct PullWords {
    private(set) var above: Int?
    private(set) var below: Int?

    /// Whether the list is pulled past its top, and past its end; only a list that overflows,
    /// and so bounces, is.
    struct Pulled: Equatable {
        let top: Bool
        let bottom: Bool

        init(_ geometry: ScrollGeometry) {
            let isBouncing = geometry.overflows
            top = isBouncing && geometry.visibleRect.minY < -0.5
            bottom = isBouncing && geometry.visibleRect.maxY > geometry.contentSize.height + 0.5
        }
    }

    mutating func pull(_ old: Pulled, to new: Pulled, belowCount: Int) {
        var generator = SystemRandomNumberGenerator()
        if new.top, !old.top {
            above = PastEndNote.pick(
                among: WeekScreen.wordsAbove.count,
                after: above,
                using: &generator,
            )
        }
        if new.bottom, !old.bottom {
            below = PastEndNote.pick(among: belowCount, after: below, using: &generator)
        }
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
