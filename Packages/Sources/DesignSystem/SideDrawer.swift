import SwiftUI

/// A drawer under the screen: opening it slides the screen right, leaving a sliver of it in
/// view. A swipe in from the left edge opens it, following the finger; a tap on the sliver, a
/// swipe left, or VoiceOver's escape closes it. With Reduce Motion the screen moves at once and
/// the drawer fades in beside it, or out before it moves back.
/// The screen dims as the drawer opens (`dim`); in Void the dim is a gray that lifts the black
/// screen above the black drawer (`Palette.voidUnderDrawer`). A haptic plays the moment the
/// drawer starts to open, and another, firmer, the moment it starts to shut; a swipe plays one only
/// as it is let go,
/// and a swipe that springs back to where it began plays none.
///
/// Whoever keeps `isOpen` may refuse an open: the drawer then goes back closed, never resting
/// open over a screen that reads it shut. `isHeld` is true while a finger holds the drawer, so
/// what keeps it can treat a swipe under way as the drawer asked for.
///
/// The drawer is in the hierarchy only while it shows, so what it holds, a pushed screen
/// included, starts fresh each time it opens.
public struct SideDrawer<Drawer: View, Content: View>: View {
    @Binding private var isOpen: Bool
    @Binding private var isHeld: Bool
    /// Whether a swipe in from the left edge opens the drawer, off where the edge goes back.
    private let swipeOpens: Bool
    private let drawer: Drawer
    private let content: Content

    /// Where the drawer is, or is going. What is drawn while it settles is `drawn`.
    @State private var phase: DrawerPhase
    /// How far open the drawer is drawn, mid-settle included, where a swipe starts from.
    @State private var drawn: DrawnProgress
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        isOpen: Binding<Bool>,
        isHeld: Binding<Bool> = .constant(false),
        swipeOpens: Bool = true,
        @ViewBuilder drawer: () -> Drawer,
        @ViewBuilder content: () -> Content,
    ) {
        self.init(
            isOpen: isOpen,
            isHeld: isHeld,
            swipeOpens: swipeOpens,
            progress: nil,
            drawer: drawer,
            content: content,
        )
    }

    /// With a `progress`, held that far open, 0 to 1, for a snapshot; nil follows `isOpen`.
    init(
        isOpen: Binding<Bool>,
        isHeld: Binding<Bool> = .constant(false),
        swipeOpens: Bool = true,
        progress: CGFloat?,
        @ViewBuilder drawer: () -> Drawer,
        @ViewBuilder content: () -> Content,
    ) {
        _isOpen = isOpen
        _isHeld = isHeld
        self.swipeOpens = swipeOpens
        let side = isOpen.wrappedValue
        let phase: DrawerPhase = progress.map { .held(progress: $0, start: $0, side: side) }
            ?? .side(open: side)
        _phase = State(initialValue: phase)
        _drawn = State(initialValue: DrawnProgress(value: phase.progress))
        self.drawer = drawer()
        self.content = content()
    }

    public var body: some View {
        GeometryReader { proxy in
            let drawerWidth = max(proxy.size.width - DrawerMetrics.sliver, 0)
            ZStack(alignment: .leading) {
                // Behind the drawer while it fades, with Reduce Motion.
                Color.pp(.background).ignoresSafeArea()
                drawer
                    .frame(width: drawerWidth)
                    .background { Color.pp(.background).ignoresSafeArea() }
                    .accessibilityAddTraits(.isModal)
                    .accessibilityAction(.escape) { isOpen = false }
                    .modifier(DrawerPresence(phase: phase, reduceMotion: reduceMotion))
                content
                    .frame(width: proxy.size.width)
                    .allowsHitTesting(!isOpen && phase.swipeStart == nil)
                    .accessibilityShown(!isOpen)
                    // The screen's bars, hosted apart from it, take their part from here.
                    .environment(\.isBehindOpenDrawer, isOpen)
                    // UIKit lists scroll bars for VoiceOver apart from the content.
                    .scrollIndicators(isOpen ? .hidden : .automatic)
                    .overlay {
                        if isOpen {
                            Color.clear
                                .contentShape(.rect)
                                .ignoresSafeArea()
                                .onTapGesture { isOpen = false }
                                .accessibilityShown(false)
                        }
                    }
                    .modifier(DrawerSlide(
                        phase: phase,
                        width: drawerWidth,
                        drawn: drawn,
                        reduceMotion: reduceMotion,
                    ))
            }
            // Played as the drawer starts toward a new side: `phase.isOpen` changes only then, so
            // a swipe that springs back, or a finger still dragging, plays nothing.
            .sensoryFeedback(trigger: phase.isOpen) { _, open in
                open ? .drawerOpened : .drawerClosed
            }
            #if os(iOS)
            .gesture(DrawerSwipe(opens: true, isEnabled: swipeOpens && !isOpen) { swipe in
                follow(swipe, width: drawerWidth)
            })
            .gesture(DrawerSwipe(opens: false, isEnabled: isOpen) { swipe in
                follow(swipe, width: drawerWidth)
            })
            #endif
        }
        // Not where a swipe made the change: it has settled the drawer already.
        .onChange(of: isOpen) { _, open in
            if open != phase.isOpen {
                settle(open: open)
            }
        }
    }

    /// Moves the drawer with a swipe, and settles it where the swipe leaves it.
    private func follow(_ swipe: DrawerDrag.Phase, width: CGFloat) {
        let start = phase.swipeStart ?? drawn.value
        switch swipe {
        case let .changed(translation):
            if !isHeld {
                isHeld = true
            }
            // With Reduce Motion nothing follows the finger: the release fades.
            guard !reduceMotion else { return }
            let progress = DrawerDrag.progress(translation: translation, width: width, from: start)
            withTransaction(Transaction(animation: nil)) {
                phase = .held(progress: progress, start: start, side: phase.isOpen)
            }
        case let .ended(translation, velocity):
            isHeld = false
            if reduceMotion {
                settle(open: DrawerDrag.swipeOpens(translation: translation, fromOpen: isOpen))
                return
            }
            let progress = DrawerDrag.progress(translation: translation, width: width, from: start)
            let opens = DrawerDrag.settlesOpen(progress: progress, velocity: velocity)
            settle(open: opens, speed: DrawerDrag.releaseSpeed(
                velocity: velocity, progress: progress, opens: opens, width: width,
            ))
        case .cancelled:
            isHeld = false
            settle(open: isOpen)
        }
    }

    /// Slides the drawer open or closed, leaving at `speed` (lengths of its way a second). With
    /// Reduce Motion only opacity animates: opening, the screen and its dim take their place
    /// beside the drawer at once and the drawer fades in; closing, the drawer fades out and the
    /// screen goes back once it has. An open that `isOpen`'s keeper refuses settles closed.
    private func settle(open asked: Bool, speed asSwiped: CGFloat = 0) {
        let open = settledSide(asking: asked, of: $isOpen)
        // A release toward an open that was refused springs back from rest.
        let speed = open == asked ? asSwiped : 0
        let slide = Animation.interpolatingSpring(DrawerMetrics.slide, initialVelocity: speed)
        withAnimation(reduceMotion ? .fade : slide) { phase = .side(open: open) }
    }
}

/// The side a drawer asked to settle `open` comes to rest on: what `isOpen` holds once asked.
/// Its keeper may refuse an open, as the workout's session does once a row's sheet has been
/// asked for; a drawer that settled where it was asked then rested open, drawn over a screen that
/// read it shut, its title and swipe dead.
func settledSide(asking open: Bool, of isOpen: Binding<Bool>) -> Bool {
    isOpen.wrappedValue = open
    return isOpen.wrappedValue
}

/// How far open a `SideDrawer` is drawn, written as each frame is drawn and read only as a
/// swipe begins, so it is a plain reference: a change to it redraws nothing.
final class DrawnProgress {
    var value: CGFloat

    init(value: CGFloat) {
        self.value = value
    }
}

/// Slides the screen aside by how far open the drawer is, dimming it and casting its shadow on
/// the drawer, and records that progress as each frame draws it, a settle's spring included. It
/// draws the offset itself: a modifier that only passed its content through had its body skipped,
/// so it recorded nothing as the spring ran.
struct DrawerSlide: ViewModifier, Animatable {
    private let phase: DrawerPhase
    private let width: CGFloat
    private let drawn: DrawnProgress
    private let reduceMotion: Bool
    /// How far open the drawer is drawn, this frame.
    private var progress: CGFloat

    init(phase: DrawerPhase, width: CGFloat, drawn: DrawnProgress, reduceMotion: Bool) {
        self.phase = phase
        self.width = width
        self.drawn = drawn
        self.reduceMotion = reduceMotion
        progress = phase.progress
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        drawn.value = progress
        let slide = phase.slide(drawn: progress, reduceMotion: reduceMotion)
        return content
            .background {
                Color.pp(.background)
                    .shadow(
                        color: .pp(.shadow).opacity(slide),
                        radius: DrawerMetrics.shadowRadius,
                        x: DrawerMetrics.shadowOffset,
                    )
                    .ignoresSafeArea()
            }
            .overlay {
                Color.pp(.dim)
                    .opacity(slide)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .accessibilityShown(false)
            }
            .offset(x: slide * width)
            // With Reduce Motion the screen jumps aside in the update that starts the drawer's
            // fade, whose animation slid it there.
            .transaction(value: reduceMotion ? slide : 0) { $0.animation = nil }
    }
}

/// Keeps the drawer in the hierarchy only while it shows, read from how far open it is drawn each
/// frame, and with Reduce Motion fades it by the same. It comes and goes with no transition of its
/// own: on removal an opacity transition dropped it in one frame.
private struct DrawerPresence: ViewModifier, Animatable {
    private let phase: DrawerPhase
    private let reduceMotion: Bool
    /// How far open the drawer is drawn, this frame.
    private var progress: CGFloat

    init(phase: DrawerPhase, reduceMotion: Bool) {
        self.phase = phase
        self.reduceMotion = reduceMotion
        progress = phase.progress
    }

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        if phase.showsDrawer(drawn: progress, reduceMotion: reduceMotion) {
            content
                .opacity(reduceMotion ? progress : 1)
                .transition(.identity)
        }
    }
}

extension View {
    /// Leaves VoiceOver while a `SideDrawer` is open beside it, for a control in a bar of the
    /// screen: the navigation bar and a `safeAreaBar` are hosted apart from the screen, out of
    /// reach of the drawer's modal trait and of `accessibilityHidden` on the screen, and they
    /// ignore `accessibilityHidden` on the control too, so it goes through `accessibilityShown`.
    /// `primaryKeyBar` applies it; a toolbar item has to itself.
    public func hiddenBehindDrawer() -> some View {
        modifier(HiddenBehindDrawer())
    }
}

private struct HiddenBehindDrawer: ViewModifier {
    @Environment(\.isBehindOpenDrawer) private var isBehindOpenDrawer

    func body(content: Content) -> some View {
        content.accessibilityShown(!isBehindOpenDrawer)
    }
}

extension EnvironmentValues {
    /// Whether the view is on the screen beside an open `SideDrawer`.
    @Entry var isBehindOpenDrawer = false
}

/// The motion of a trip to a place by way of the drawer: the mark of the place showing slides to
/// the place chosen and rests there, and then the drawer closes, so the change is seen before the
/// drawer goes. A drawer row tapped starts at the slide; Log's Go to Workouts, and a finish once
/// its "++" has gone, first open the drawer with its own motion. The beats a keeper of the drawer
/// sleeps to, from the start.
public enum DrawerTripMotion {
    /// When the drawer's opening has visibly arrived: its slide's duration, after which the
    /// spring's tail is too small to see, or with Reduce Motion its fade's.
    public static func arrival(reduceMotion: Bool) -> Duration {
        .seconds(reduceMotion ? Motion.fade : DrawerMetrics.slide.duration)
    }

    /// A drawer opened for the person, not by them, is held open longer, at the ++ button's
    /// pace both ways, long enough to read where the mark was and where it went: `holdBefore`
    /// with the mark still on the place showing once the opening has arrived, and `holdAfter`
    /// with it on the new place once it has landed, before the close. A drawer row tapped holds
    /// neither: the person chose, and the drawer closes once the mark has rested `landedHold`.
    public static let holdBefore = Duration.milliseconds(450)
    public static let holdAfter = Duration.milliseconds(400)
    /// On every trip, a row tapped included: the mark rests on its new place this long before the
    /// drawer closes, on top of `holdAfter` where the drawer was opened for the person. Closing
    /// as the mark arrived read as too fast (Dave, 2026-11-23).
    public static let landedHold = Duration.milliseconds(270)

    /// How long the mark takes to visibly arrive at its new place, which the drawer waits for
    /// before closing: the slide's duration, not its settle, whose tail is too small to see.
    /// With Reduce Motion the mark changes rows at once and the drawer waits a moment so the
    /// change is seen.
    public static func markWait(reduceMotion: Bool) -> Duration {
        .seconds(reduceMotion ? markPause : markSlideDuration)
    }

    /// The mark sliding from one place to the next: easing in, so it is seen to leave its row,
    /// then quick through the middle and landing softly, stopping dead. On `.snappy` it was off
    /// the mark at full speed, and eased evenly in and out it felt soft. Nil with Reduce Motion:
    /// it changes rows at once.
    public static func markSlide(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .timingCurve(0.5, 0, 0.2, 1, duration: markSlideDuration)
    }

    private static let markSlideDuration = 0.12
    /// With Reduce Motion, the new mark held in view before the drawer closes.
    private static let markPause = 0.2
}

enum DrawerMetrics {
    /// How much of the screen stays in view beside the open drawer.
    static let sliver: CGFloat = 78
    /// The shadow the screen casts on the drawer: a hint of depth at its trailing edge.
    static let shadowRadius: CGFloat = 10
    static let shadowOffset: CGFloat = -6
    /// Opening and closing: quick and without bounce, as a key answers a tap.
    static let slide = Spring(duration: Motion.tapChange, bounce: 0)
}

#Preview {
    @Previewable @State var isOpen = true
    SideDrawer(isOpen: $isOpen) {
        Text(verbatim: "Drawer")
    } content: {
        Button("Open") { isOpen = true }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
