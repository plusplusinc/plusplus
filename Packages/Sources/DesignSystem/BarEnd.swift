#if os(iOS)
import SwiftUI

/// The bar's trailing end: a workout's day (`BarDay`) and right after it what ends the row, •••
/// or the workout's time, all from the trailing edge. They are one item, so the bar draws
/// one pill of its glass around them, and one view: a day past the end of its item, where a
/// hidden ••• was, took no taps there.
///
/// `beside` is how wide the last button is when the day shows, 0 with none: the day keeps its
/// place by that as another, wider one fades in there, and slides over as it changes.
///
/// It is always `room` wide, all the row has for it, for the item to frame at its trailing edge
/// (`inBarEndItem(width:animation:)`): the bar resizes an item on the frame, and what animated
/// inside
/// one, placed from its leading edge, jumped as it did.
public struct BarEnd: Layout {
    private var beside: CGFloat
    private let room: CGFloat

    /// How much wider the bar draws its glass than the item in it, half at each side.
    public static let glass: CGFloat = 8

    /// The gap between two buttons in the bar, as the system sets them.
    public static let gap: CGFloat = 12

    public init(beside: CGFloat, room: CGFloat) {
        self.beside = Self.taken(beside)
        self.room = max(0, room)
    }

    /// How wide the item is: the last button, or the day and what is beside it. `day` is nil
    /// while it doesn't show.
    public static func width(day: CGFloat?, last: CGFloat, beside: CGFloat) -> CGFloat {
        guard let day, day > 0 else { return last }
        return max(last, day + taken(beside))
    }

    private static func taken(_ button: CGFloat) -> CGFloat {
        max(0, button)
    }

    /// What an end of the bar takes of the row, with a button `button` wide there or, at 0, none:
    /// the screen's margin, the button, and the gap after it.
    fileprivate static func taken(atEnd button: CGFloat) -> CGFloat {
        Spacing.md + (button > 0 ? button + gap : 0)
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

    /// The workout's name in the bar's title, from the leading button, `leading` wide or 0, to the
    /// trailing ones, `trailing` wide. The room is worked out, not taken from the item, which the
    /// bar resizes on the frame as its buttons change.
    public func inBarTitle(
        screenWidth: CGFloat,
        leading: CGFloat,
        trailing: CGFloat,
    ) -> some View {
        let start = BarEnd.taken(atEnd: leading)
        let width = max(0, screenWidth - start - BarEnd.taken(atEnd: trailing))
        // The bar leaves out a title item wider than the room it finds, which beside its own back
        // button was less than there is to draw in, so the item asks for a point and the name
        // draws, and takes taps, past it.
        return Color.clear
            .frame(width: 1, height: Touch.minimum)
            .overlay {
                frame(width: width)
                    .visualEffect { name, proxy in
                        name.offset(x: start - proxy.frame(in: .global).minX)
                    }
                    // At once: a line that wrapped in the old room and not in the new one had its
                    // words slide apart.
                    .animation(nil, value: [start, width])
            }
    }
}
#endif
