import SwiftUI

/// An exercise's `ValueRow`s as tiles side by side, each its label and its value on one line, all
/// one size, but for one whose words need more than its share, which takes it from the others.
/// The open one's stepper sits under them at the full width, on a fill of its own, the tile
/// outlined to say whose it is. Where their words don't all fit in one row, open or shut, each
/// takes the whole width, its stepper right under it. One alone, and any number of them at the
/// accessibility sizes, are plain rows.
public struct ValueTiles<Rows: View>: View {
    private let count: Int
    private let rows: Rows

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// `rows` are `count` `ValueRow`s with no footer.
    public init(count: Int, @ViewBuilder rows: () -> Rows) {
        self.count = count
        self.rows = rows()
    }

    public var body: some View {
        let isTiled = count > 1 && !dynamicTypeSize.isAccessibilitySize
        let layout = isTiled ? AnyLayout(TileLayout(spacing: Spacing.sm))
            : AnyLayout(VStackLayout(spacing: Spacing.sm))
        layout { rows }
            .environment(\.valueRowIsTile, isTiled)
    }
}

extension EnvironmentValues {
    /// Whether a `ValueRow` is a tile, its stepper apart from it (`ValueTiles`).
    @Entry var valueRowIsTile = false
    /// What a tile and its stepper are known as to the page they are in (`PageScroll`).
    @Entry public var valueTileID: AnyHashable?
}

/// Tiles and their steppers, handed over in turn: a tile, its stepper, the next tile.
nonisolated struct TileLayout: Layout {
    let spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        return CGSize(width: width, height: frames(width, subviews).last?.maxY ?? 0)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        for (subview, frame) in zip(subviews, frames(bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size),
            )
        }
    }

    /// How wide each tile is in one row, given how wide its words need it: the same, but for one
    /// that needs more, which has just that. Nil where they don't fit.
    static func columns(_ needed: [CGFloat], in width: CGFloat, spacing: CGFloat) -> [CGFloat]? {
        let room = width - spacing * CGFloat(needed.count - 1)
        guard !needed.isEmpty, needed.reduce(0, +) <= room else { return nil }
        // Each round sets aside the ones over an even share of what is left.
        var wide: Set<Int> = []
        while true {
            let left = room - wide.map { needed[$0] }.reduce(0, +)
            let share = left / CGFloat(max(needed.count - wide.count, 1))
            let more = needed.indices.filter { !wide.contains($0) && needed[$0] > share }
            if more.isEmpty {
                return needed.indices.map { wide.contains($0) ? needed[$0] : share }
            }
            wide.formUnion(more)
        }
    }

    /// Each one's frame, in the order handed over, the last ending lowest.
    private func frames(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        let tiles = stride(from: 0, to: subviews.count, by: 2)
        let columns = Self.columns(
            tiles.map { subviews[$0].sizeThatFits(.unspecified).width },
            in: width,
            spacing: spacing,
        )
        let isRow = columns != nil
        let sizes = tiles.enumerated().map { place, index in
            subviews[index].sizeThatFits(.init(width: columns?[place] ?? width, height: nil))
        }
        let tallest = sizes.map(\.height).max() ?? 0
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        for (place, index) in tiles.enumerated() {
            let size = sizes[place]
            if let columns {
                frames.append(CGRect(x: x, y: 0, width: columns[place], height: tallest))
                x += columns[place] + spacing
            } else {
                y += place > 0 ? spacing : 0
                frames.append(CGRect(x: 0, y: y, width: width, height: size.height))
                y += size.height
            }
            guard subviews.indices.contains(index + 1) else { continue }
            if isRow {
                y = max(y, tallest)
            }
            // A shut stepper takes no room, nor a gap over it.
            let height = subviews[index + 1]
                .sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            y += min(height, spacing)
            frames.append(CGRect(x: 0, y: y, width: width, height: height))
            y += height
        }
        return frames
    }
}

/// Keeps a tile's value the room `text` takes, whatever it says now.
struct RoomForValue: ViewModifier {
    let text: String?

    func body(content: Content) -> some View {
        ZStack(alignment: .trailing) {
            if let text {
                ValueText(text: text, number: nil)
                    .hidden()
            }
            content
        }
    }
}

/// The outline that says which of the tiles the stepper under them belongs to.
struct ValueTileOutline: View {
    let isShown: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: ValueRowFill.cornerRadius)
            .strokeBorder(.pp(.textSecondary), lineWidth: 1.5)
            .opacity(isShown ? 1 : 0)
            .allowsHitTesting(false)
    }
}

#Preview {
    @Previewable @State var open = 1
    ValueTiles(count: 2) {
        ForEach(0 ..< 2) { index in
            ValueRow(
                label: ["Reps", "Weight"][index],
                value: ["10", "45 lb"][index],
                spokenValue: "10 reps",
                isOpen: open == index,
                canDecrease: true,
                canIncrease: true,
                onToggle: { withAnimation(.tapChange) { open = open == index ? -1 : index } },
                onStep: { _ in },
            )
        }
    }
    .padding(Spacing.md)
    .background(Color.pp(.background))
}
