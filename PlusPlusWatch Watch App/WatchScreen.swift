import DesignSystem
import SwiftUI

/// What every page of the Watch app shares: how far its words and its key stand from the
/// screen's edges, as the boards draw them, fitted to the screen's corners.
enum WatchPage {
    /// From the screen's sides to a page's words.
    static let sideInset: CGFloat = 20
    /// From the screen's top to a page's first line.
    static let topInset: CGFloat = 30
    /// The least room between a page's top group, its middle, and its key (`WatchScreen`).
    static let leastGap: CGFloat = 4
    /// The least room between the set page's caption, cut at its baseline, and its middle:
    /// `leastGap` and the 3 its line keeps under the baseline at the default text size.
    static let captionGap: CGFloat = 7
    /// The least room between two parts' ink, where their frames are cut to it.
    static let leastInk: CGFloat = 6
    /// The least room between the set page's figures or count and the key under them, their
    /// digits cut to their own height (`ppWatchDigits`): 8 between the ink, and 1 for a round
    /// digit's foot, which dips under the baseline.
    static let keyClearance: CGFloat = 9
    /// From the screen's bottom to the foot of a scrolled list's clear band, above the page
    /// dots.
    static let listFoot: CGFloat = 22
    /// A page's key on a screen whose corners have `cornerRadius`: as wide as the page's words,
    /// `sideInset` from the screen's sides and as far from its bottom where its corners follow
    /// the screen's, else just clear of the page dots (`WatchKeyGeometry.aboveDots`), as on the
    /// 40 mm SE.
    static func key(cornerRadius: CGFloat) -> WatchKeyGeometry {
        WatchKeyGeometry(cornerRadius: cornerRadius, inset: sideInset)
    }

    /// The room a page's first line leaves at its end for the clock, on a screen whose corners
    /// have `cornerRadius`. Round corners as wide as the 49 mm Ultra's (57 points) set the clock
    /// low enough to meet a line `topInset` down, so the line stops short of the clock's left
    /// edge, 162 points across its 211; on the 40 mm SE (28 points) the clock sits above it.
    static func clockRoom(cornerRadius: CGFloat) -> CGFloat {
        cornerRadius >= 40 ? 33 : 0
    }

    /// How far a first line that runs full width comes down, where the clock comes down to its
    /// row (`clockRoom`), to start under the clock's digits.
    static let underClock: CGFloat = 10

    /// From the screen's top to a page's first line: under the clock where the clock comes down
    /// to its row (`clockRoom`).
    static func firstLineTop(clockRoom: CGFloat) -> CGFloat {
        topInset + (clockRoom > 0 ? underClock : 0)
    }

    /// Between a line beside the clock and the first line under it (`WatchScreen`): 5, which
    /// sets a caption's baseline on the clock's, within a point, on the 40 mm and the 46 mm.
    static let besideClockGap: CGFloat = 5

    /// The lines an exercise's name may take on a screen `height` points tall, where the clock
    /// comes down to its row: two where a second line leaves the figures their full size (the
    /// 46 mm's 248 points and the 49 mm's 257), else one (the 42 mm's 223).
    static func nameLines(height: CGFloat, clockRoom: CGFloat) -> Int {
        clockRoom > 0 && height >= 240 ? 2 : 1
    }
}

extension EnvironmentValues {
    /// The screen's corner radius, read at the app's root (`readsScreenCorners()`).
    @Entry var watchCornerRadius: CGFloat = 0
    /// The size and corners a page gives its keys (`WatchPage.key(cornerRadius:)`).
    @Entry var watchKey = WatchPage.key(cornerRadius: 57)
    /// The room a page's first line leaves for the clock (`WatchPage.clockRoom(cornerRadius:)`).
    @Entry var watchClockRoom: CGFloat = 0
    /// The lines an exercise's name may take (`WatchPage.nameLines(height:clockRoom:)`).
    @Entry var watchNameLines = 1
}

extension View {
    /// A page's first line, ending short of the clock where the clock comes down to it.
    func clearOfClock() -> some View {
        modifier(ClearOfClock())
    }
}

private struct ClearOfClock: ViewModifier {
    @Environment(\.watchClockRoom) private var room

    func body(content: Content) -> some View {
        content.padding(.trailing, room)
    }
}

extension View {
    /// A page's first line, full width, starting under the clock where the clock comes down to
    /// it (`WatchPage.underClock`).
    func underClock() -> some View {
        modifier(UnderClock())
    }
}

private struct UnderClock: ViewModifier {
    @Environment(\.watchClockRoom) private var room

    func body(content: Content) -> some View {
        content.padding(.top, room > 0 ? WatchPage.underClock : 0)
    }
}

/// The whole screen, edge to edge, with what its corners give a page: its keys' shape and its
/// first line's room for the clock. The corner radius is the screen's, read at the app's root
/// (`readsScreenCorners()`): 57 points on the 49 mm Ultra, 28 on the 40 mm SE.
struct WholeScreen<Content: View>: View {
    @ViewBuilder let content: (_ size: CGSize, _ key: WatchKeyGeometry) -> Content

    @Environment(\.watchCornerRadius) private var radius

    var body: some View {
        GeometryReader { proxy in
            let key = WatchPage.key(cornerRadius: radius)
            let clockRoom = WatchPage.clockRoom(cornerRadius: radius)
            content(proxy.size, key)
                .environment(\.watchKey, key)
                .environment(\.watchClockRoom, clockRoom)
                .environment(
                    \.watchNameLines,
                    WatchPage.nameLines(height: proxy.size.height, clockRoom: clockRoom),
                )
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Reads the screen's corner radius once, here, where the container is the whole screen,
    /// for the pages under it (`WholeScreen`). A page inside the paged `TabView` cannot read it
    /// itself: its container's corners follow the page as it moves, so a page swiped away and
    /// back can be left with the reading it took off to one side, where its leading corners met
    /// no screen corner at all (0 points).
    func readsScreenCorners() -> some View {
        modifier(ScreenCorners())
    }
}

private struct ScreenCorners: ViewModifier {
    @State private var radius: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.watchCornerRadius, radius)
            .background {
                // Edge to edge, as the pages are: inside the safe area the corners read smaller.
                GeometryReader { _ in
                    Color.clear
                        .onGeometryChange(for: CGFloat.self) { proxy in
                            proxy.containerCornerInsets.bottomLeading.height
                        } action: { radius in
                            self.radius = radius
                        }
                }
                .ignoresSafeArea()
            }
    }
}

/// A page laid out on the whole screen: its top group `WatchPage.topInset` down, its key (or
/// keys) at the foot (`WatchPage.key(cornerRadius:)`), and its middle centered between them. With
/// `clipsUnderClock`, for a page whose first line starts under the clock (`underClock()`),
/// nothing of it draws above that line, so a part moving up out of it ends at its edge rather
/// than cross the clock. `besideClock` sits on the clock's row, left of it, just over the top
/// group's first line: outside the clip, and taking none of the page's room. Nor does `overTop`,
/// given all of it from the first line to the middle, for what shows in the top group's place.
struct WatchScreen<
    Top: View, Middle: View, Keys: View, BesideClock: View, OverTop: View,
>: View {
    let clipsUnderClock: Bool
    /// The least room between the top group and the middle.
    let topGap: CGFloat
    /// The least room between the middle and the keys; with room to spare the middle is
    /// centered all the same.
    let keyGap: CGFloat
    @ViewBuilder let top: Top
    @ViewBuilder let middle: Middle
    @ViewBuilder let keys: Keys
    @ViewBuilder let besideClock: BesideClock
    @ViewBuilder let overTop: OverTop
    @Environment(\.watchCornerRadius) private var radius

    var body: some View {
        WholeScreen { size, key in
            VStack(alignment: .leading, spacing: 0) {
                top
                    .padding(.horizontal, WatchPage.sideInset)
                Spacer(minLength: topGap)
                middle
                    .anchorPreference(key: MiddleBounds.self, value: .bounds) { $0 }
                    .padding(.horizontal, WatchPage.sideInset)
                Spacer(minLength: keyGap)
                keys
                    .padding(.horizontal, key.inset)
                    .padding(.bottom, key.bottomInset)
            }
            .padding(.top, WatchPage.topInset)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .modifier(ClippedUnderClock(isOn: clipsUnderClock))
            .overlay(alignment: .topLeading) {
                BesideClockRow { besideClock }
            }
            .overlayPreferenceValue(MiddleBounds.self) { middle in
                if let middle {
                    GeometryReader { proxy in
                        overTop
                            .padding(.horizontal, WatchPage.sideInset)
                            .frame(
                                height: max(
                                    0,
                                    proxy[middle].minY - overTopEdge
                                        - WatchPage.leastInk,
                                ),
                            )
                            .offset(y: overTopEdge)
                    }
                }
            }
        }
    }

    private var overTopEdge: CGFloat {
        WatchPage.firstLineTop(clockRoom: WatchPage.clockRoom(cornerRadius: radius))
    }
}

extension WatchScreen where BesideClock == EmptyView, OverTop == EmptyView {
    /// A page with nothing beside the clock: every page's defaults are here.
    init(
        clipsUnderClock: Bool = false,
        topGap: CGFloat = WatchPage.leastGap,
        keyGap: CGFloat = WatchPage.leastGap,
        @ViewBuilder top: () -> Top,
        @ViewBuilder middle: () -> Middle,
        @ViewBuilder keys: () -> Keys,
    ) {
        self.init(
            clipsUnderClock: clipsUnderClock,
            topGap: topGap,
            keyGap: keyGap,
            top: top,
            middle: middle,
            keys: keys,
            besideClock: { EmptyView() },
            overTop: { EmptyView() },
        )
    }
}

/// What sits on the clock's row, left of it: its foot `WatchPage.besideClockGap` over the
/// page's first line.
private struct BesideClockRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.watchClockRoom) private var room

    var body: some View {
        content
            .padding(.leading, WatchPage.sideInset)
            .frame(
                height: WatchPage.firstLineTop(clockRoom: room) - WatchPage.besideClockGap,
                alignment: .bottomLeading,
            )
    }
}

/// Where the clock comes down to a page's first row, the page cut off above the line its
/// first line starts on under the clock (`WatchPage.underClock`).
private struct ClippedUnderClock: ViewModifier {
    let isOn: Bool
    @Environment(\.watchClockRoom) private var room

    func body(content: Content) -> some View {
        if isOn, room > 0 {
            content.mask(alignment: .top) {
                Rectangle().padding(.top, WatchPage.firstLineTop(clockRoom: room))
            }
        } else {
            content
        }
    }
}

/// Where a page's middle is, the foot of `WatchScreen.overTop`.
private struct MiddleBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension WatchScreen where Middle == EmptyView, BesideClock == EmptyView, OverTop == EmptyView {
    init(@ViewBuilder top: () -> Top, @ViewBuilder keys: () -> Keys) {
        self.init(top: top, middle: { EmptyView() }, keys: keys)
    }
}
