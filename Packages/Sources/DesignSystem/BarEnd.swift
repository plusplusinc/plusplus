#if os(iOS)
import SwiftUI

/// The bar's trailing end: a workout's day (`BarDay`) and, `gap` after it, what ends the row, •••
/// or Done or the workout's time, all from the trailing edge. In one item with them, not in the
/// bar's title, which the bar draws and takes taps in 36 pt tall, so it cut the day's glass off
/// above and below, and which it centers between its buttons, away from •••.
///
/// `beside` is how wide the last button is when the day shows, 0 with none: the day keeps its
/// place by that as another, wider one fades in there, and slides over as it changes.
public struct BarEnd: Layout {
    private var beside: CGFloat
    private let target: CGFloat
    private let dayRoom: CGFloat
    private let showsDay: Bool

    /// The gap between two buttons in the bar, as the system sets them.
    public static let gap: CGFloat = 12

    /// `dayRoom` is what the row has for the day and `beside`; the day takes none of it from the
    /// bar unless `showsDay`, which leaves it to the name.
    public init(beside: CGFloat, dayRoom: CGFloat, showsDay: Bool) {
        let taken = beside > 0 ? beside + Self.gap : 0
        self.beside = taken
        target = taken
        self.dayRoom = max(0, dayRoom - taken)
        self.showsDay = showsDay
    }

    public var animatableData: CGFloat {
        get { beside }
        set { beside = newValue }
    }

    private var dayOffer: ProposedViewSize {
        ProposedViewSize(width: dayRoom, height: Touch.minimum)
    }

    public func sizeThatFits(
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) -> CGSize {
        let ends = subviews.dropFirst().map { $0.sizeThatFits(.unspecified).width }
        let day = showsDay ? subviews.first?.sizeThatFits(dayOffer).width ?? 0 : 0
        return CGSize(
            width: max(ends.max() ?? 0, day > 0 ? day + target : 0),
            height: Touch.minimum,
        )
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(
            at: CGPoint(x: bounds.maxX - beside, y: bounds.midY),
            anchor: .trailing,
            proposal: dayOffer,
        )
        for end in subviews.dropFirst() {
            end.place(
                at: CGPoint(x: bounds.maxX, y: bounds.midY),
                anchor: .trailing,
                proposal: .unspecified,
            )
        }
    }
}

extension View {
    /// The workout's name in the bar's title: centered on the screen, or, too long for that, as
    /// near as the buttons at the ends, `leading` and `trailing` wide, let it. The room is worked
    /// out, not taken from the item, which gets less of it while the day shows and as it goes.
    public func inBarTitle(
        screenWidth: CGFloat,
        leading: CGFloat,
        trailing: CGFloat,
    ) -> some View {
        let room = BarTitleRoom(screenWidth: screenWidth, leading: leading, trailing: trailing)
        return Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: Touch.minimum)
            .overlay {
                visualEffect { name, proxy in
                    let middle = room.middle(for: proxy.size.width)
                    return name.offset(x: middle - proxy.frame(in: .global).midX)
                }
                .frame(width: room.width)
            }
    }
}

/// Where the bar's title can be, between the buttons at its ends.
nonisolated struct BarTitleRoom {
    let screenWidth: CGFloat
    let start: CGFloat
    let end: CGFloat

    init(screenWidth: CGFloat, leading: CGFloat, trailing: CGFloat) {
        func taken(_ button: CGFloat) -> CGFloat {
            Spacing.md + (button > 0 ? button + BarEnd.gap : 0)
        }
        self.screenWidth = screenWidth
        start = taken(leading)
        end = max(start, screenWidth - taken(trailing))
    }

    var width: CGFloat {
        end - start
    }

    /// The middle of a title `width` wide: the screen's, or as near as keeps it in the room.
    func middle(for width: CGFloat) -> CGFloat {
        let half = min(width, self.width) / 2
        return min(max(screenWidth / 2, start + half), end - half)
    }
}
#endif
