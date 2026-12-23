import CoreGraphics

/// Where a `SideDrawer` is, as one value: at a side, or under a finger.
///
/// At a side it may still be settling there. Nothing marks the end of a settle: what is drawn
/// until then, the drawer itself included, follows from how far open the drawer is drawn, each
/// frame. Marked from `withAnimation`'s completion, which SwiftUI sometimes runs before the first
/// frame, the drawer could leave as its close began.
nonisolated enum DrawerPhase: Equatable {
    /// Closed or open, or on the way there.
    case side(open: Bool)
    /// Under a finger that holds it `progress` open, from 0 to 1: `start` is how far open it was
    /// drawn as the swipe began, and `side` where it was, or was going, before it.
    case held(progress: CGFloat, start: CGFloat, side: Bool)

    /// How far open the drawer is, or is going: a side's end from the moment a settle starts, and
    /// the finger's place during a swipe.
    var progress: CGFloat {
        switch self {
        case let .side(open): open ? 1 : 0
        case let .held(progress, _, _): progress
        }
    }

    /// The side the drawer is on or going to, a swipe leaving it as it was until let go.
    var isOpen: Bool {
        switch self {
        case let .side(open): open
        case let .held(_, _, side): side
        }
    }

    /// How far open the drawer was as the swipe following the finger began; nil with none.
    var swipeStart: CGFloat? {
        switch self {
        case .side: nil
        case let .held(_, start, _): start
        }
    }

    /// Whether the drawer shows, drawn `drawn` open: always, but closed, or closing with so
    /// little of the way left that nothing in the drawer is uncovered (`uncovered`), or with
    /// Reduce Motion, once it has faded out.
    func showsDrawer(drawn: CGFloat, reduceMotion: Bool) -> Bool {
        self != .side(open: false) || drawn > (reduceMotion ? 0 : Self.uncovered)
    }

    /// How far aside the screen is, 0 to 1, with the drawer drawn `drawn` open. With Reduce
    /// Motion the screen never slides: it is aside for as long as the drawer shows, which fades.
    func slide(drawn: CGFloat, reduceMotion: Bool) -> CGFloat {
        guard reduceMotion else { return drawn }
        return showsDrawer(drawn: drawn, reduceMotion: true) ? 1 : 0
    }

    /// The closing spring's last stretch, about 4 pt, narrower than the drawer's margin: what it
    /// uncovers is ground, the same with the drawer or without. The spring is this near its end
    /// after its duration, and takes about as long again to stop; a drawer kept until then would
    /// still be up, its last mark and all, for a ++ tapped in between.
    static let uncovered: CGFloat = 0.0136
}
