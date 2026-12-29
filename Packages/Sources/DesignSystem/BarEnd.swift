#if os(iOS)
import SwiftUI

/// The bar's trailing end: a workout's day (`BarDay`) and, `gap` after it, what ends the row, •••
/// or Done or the workout's time, all from the trailing edge. In one item with them, not in the
/// bar's title, which the bar draws and takes taps in 36 pt tall, so it cut the day's glass off
/// above and below, and which it centers between its buttons, away from •••. A day past the end
/// of its item, where a hidden ••• was, took no taps there either.
///
/// `beside` is how wide the last button is when the day shows, 0 with none: the day keeps its
/// place by that as another, wider one fades in there, and slides over as it changes.
///
/// It is always `room` wide, all the row has for it, for the item to frame at its trailing edge
/// (`inBarEndItem(width:)`): the bar resizes an item on the frame, and what animated inside
/// one, placed from its leading edge, jumped as it did.
public struct BarEnd: Layout {
    private var beside: CGFloat
    private let room: CGFloat

    /// The gap between two buttons in the bar, as the system sets them.
    public static let gap: CGFloat = 12

    public init(beside: CGFloat, room: CGFloat) {
        self.beside = Self.taken(beside)
        self.room = max(0, room)
    }

    /// How wide the item is: the last button, or the day and what is beside it. `day` is nil
    /// while it doesn't show, which leaves its room to the name.
    public static func width(day: CGFloat?, last: CGFloat, beside: CGFloat) -> CGFloat {
        guard let day, day > 0 else { return last }
        return max(last, day + taken(beside))
    }

    private static func taken(_ button: CGFloat) -> CGFloat {
        max(0, button)
    }

    public var animatableData: CGFloat {
        get { beside }
        set { beside = newValue }
    }

    public func sizeThatFits(
        proposal _: ProposedViewSize,
        subviews _: Subviews,
        cache _: inout (),
    ) -> CGSize {
        CGSize(width: room, height: Touch.minimum)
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
            proposal: ProposedViewSize(width: max(0, room - beside), height: Touch.minimum),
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

/// `inBarEndItem(width:animation:)`: a frame is laid out at its new width at once, however it is
/// animated, and the bar's glass jumped to it.
private struct BarEndItem: Layout {
    var width: CGFloat

    var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func sizeThatFits(
        proposal _: ProposedViewSize,
        subviews _: Subviews,
        cache _: inout (),
    ) -> CGSize {
        CGSize(width: max(0, width), height: Touch.minimum)
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        subviews.first?.place(
            at: CGPoint(x: bounds.maxX, y: bounds.midY),
            anchor: .trailing,
            proposal: .unspecified,
        )
    }
}

extension View {
    /// The bar's trailing item, `width` wide, around its `BarEnd`: a new width is laid out on each
    /// frame of `animation`, so the bar's glass around it resizes with what is in it.
    public func inBarEndItem(width: CGFloat, animation: Animation?) -> some View {
        BarEndItem(width: width) { geometryGroup() }
            .animation(animation, value: width)
    }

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
