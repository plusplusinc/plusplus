import DesignSystem
import SwiftUI

/// A key at a page's foot, in the shape the screen's corners give it (`WatchKeyGeometry`), or
/// one side of that shape split between two keys (`part`): cream for the one primary key, dark
/// otherwise, with the share of a count run filling it purple from its leading edge. Over the
/// fill its word turns the cream key's dark, switching where the fill's edge crosses it, as the
/// phone's count key does (`PrimaryKeyButtonStyle.countKey`). A new word fades in over the old
/// as the key changes (Pause to Continue), the key staying.
struct WatchKey: View {
    let title: String
    var fill: Double?
    var isPrimary = false
    var isSmall = false
    /// A dark key whose word is red: Discard, beside Finish.
    var isDestructive = false
    var part = WatchKeyPart.whole
    let action: () -> Void
    /// As the page sets it from the screen's corners (`WatchPage.key(cornerRadius:)`).
    @Environment(\.watchKey) private var key

    init(
        _ title: LocalizedStringResource,
        fill: Double? = nil,
        isPrimary: Bool = false,
        isSmall: Bool = false,
        isDestructive: Bool = false,
        part: WatchKeyPart = .whole,
        action: @escaping () -> Void,
    ) {
        self.title = String(localized: title)
        self.fill = fill
        self.isPrimary = isPrimary
        self.isSmall = isSmall
        self.isDestructive = isDestructive
        self.part = part
        self.action = action
    }

    var body: some View {
        Button(role: isDestructive ? .destructive : nil, action: action) {
            KeyFace(
                title: title,
                fill: fill,
                isPrimary: isPrimary,
                isSmall: isSmall,
                isDestructive: isDestructive,
                part: part,
            )
            .contentShape(key.shape(part))
        }
        .buttonStyle(.plain)
        .frame(height: key.height)
    }
}

/// Two keys side by side, `gap` apart: halves while each word fits its half; else the shorter
/// word's key as wide as its word needs and the other the rest, where its word shrinks a step if
/// it must (`KeyFace`): on the SE's 40 mm screen "Continue" in half a row read "Contin…". With
/// `snug`, the shorter word's key is as wide as its word needs whatever the room, so the other
/// reads as the main key on every Watch. One key takes the whole row.
struct KeyPair: Layout {
    var gap: CGFloat = 5
    var snug = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        let width = proposal.width ?? subviews.map { $0.sizeThatFits(.unspecified).width }
            .reduce(gap * CGFloat(max(0, subviews.count - 1)), +)
        // As tall as its keys, as an HStack of them is, whatever room is offered.
        let height = subviews.map { $0.sizeThatFits(.unspecified).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let widths = Self.widths(
            needs: subviews.map { $0.sizeThatFits(.unspecified).width },
            in: bounds.width,
            gap: gap,
            snug: snug,
        )
        var x = bounds.minX
        for (subview, width) in zip(subviews, widths) {
            subview.place(
                at: CGPoint(x: x, y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: nil),
            )
            x += width + gap
        }
    }

    /// Each key's width in `width`, from what each word needs.
    static func widths(
        needs: [CGFloat],
        in width: CGFloat,
        gap: CGFloat,
        snug: Bool = false,
    ) -> [CGFloat] {
        guard needs.count == 2 else { return needs.map { _ in width } }
        let half = (width - gap) / 2
        guard snug || needs.contains(where: { $0 > half }) else { return [half, half] }
        let shorter = needs[0] <= needs[1] ? 0 : 1
        // Never narrower than a finger, as an × alone would be.
        let short = min(max(needs[shorter], Touch.minimum), half)
        let long = width - gap - short
        return shorter == 0 ? [short, long] : [long, short]
    }
}

/// A key's face (`WatchKey`), drawn to fill the frame it is given in the key's shape, or its
/// `part` of it.
struct KeyFace: View {
    let title: String
    var fill: Double?
    var isPrimary = false
    var isSmall = false
    var isDestructive = false
    var part = WatchKeyPart.whole
    @Environment(\.watchKey) private var key

    /// Wrist down, an outline with a gray word, no fill and no purple: the fill and the outline
    /// are both drawn, one faded out, so the wrist's move crossfades them (`dimOpacity`).
    var body: some View {
        word(in: textColor)
            .overlay {
                if let fill {
                    word(in: Color.pp(.onPrimaryKey))
                        .mask(alignment: .leading) { filled(fill) }
                        .dimOpacity(up: 1, down: 0)
                        .accessibilityHidden(true)
                }
            }
            .background {
                key.shape(part)
                    .fill(Color.pp(isPrimary ? .primaryKey : .surface))
                    .dimOpacity(up: 1, down: 0)
                key.shape(part)
                    .strokeBorder(Color.pp(.borderStrong), lineWidth: 1.5)
                    .dimOpacity(up: 0, down: 1)
                if let fill {
                    filled(fill)
                        .foregroundStyle(Color.pp(.done))
                        .clipShape(key.shape(part))
                        .dimOpacity(up: 1, down: 0)
                }
            }
            .watchAnimation(WatchMotion.change, value: isPrimary)
    }

    /// The word, swapped in place on the key's change: the old one gone before the new one
    /// shows, so the two never overlap.
    private func word(in color: Color) -> some View {
        Text(verbatim: title)
            .ppWatchFont(isSmall ? .pairKey : .key)
            .dimForeground(color, dimmed: .pp(.textSecondary))
            .lineLimit(1)
            // Down to half, read whole rather than cut: "Discard" beside Finish on the 40 mm SE at
            // the largest text size with Bold Text on.
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 8)
            .watchSwap(on: title, alignment: .center, rises: false)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The share `fill` of the key, from its leading edge.
    private func filled(_ fill: Double) -> some View {
        GeometryReader { proxy in
            Rectangle()
                .frame(width: proxy.size.width * fill)
                .animation(WatchMotion.fillTick, value: fill)
        }
    }

    private var textColor: Color {
        if isDestructive {
            return .red
        }
        return .pp(isPrimary ? .onPrimaryKey : .textPrimary)
    }
}
