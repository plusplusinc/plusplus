import DesignSystem
import SwiftUI
import WorkoutStore

/// The set page's motion, the phone's (`SetMotion`) with no rail and so no pulse:
/// - **Within one exercise** (a set to its rest and back, a "Start in" to its set, the last set
///   to Finish, a pause), the middle swaps in its slot as the phone's figures and rest do, on
///   one curve (`SetMotion.restSwap`): the one going fades as it drops a few points over the
///   swap's first part (`SetMotion.restHandOff`), then the one coming fades in as it rises. The
///   key changes shape on that curve, a bar its color, the caption its words; the name, the
///   bars, and the caption stay where they are.
/// - **To another exercise**: **leave**, the key then the rest of the page, bottom first, each
///   fading as it drops (`SetMotion.leaveFade`, `leaveDrop`, `leaveStagger`); **shift**, the
///   name moving up once out of its place as the next comes up into it from below, back down
///   up a superset's loop, on the phone's shift (`SetMotion.shiftCurve`); **arrive**, top first,
///   the bars and caption, the middle, then the key, each fading as it rises
///   (`SetMotion.arriveDelay(_:way:)`, `arriveFade`, `arriveRise`). With no pulse to land, the
///   shift starts at the change, as the phone's does once its pulse has landed.
/// With Reduce Motion, parts fade in place, as on the phone. Wrist down, nothing moves, and the
/// first frame after the wrist comes up is drawn settled. The look itself, a key's fill to its
/// outline and white figures to gray, crossfades as the wrist goes down and comes up
/// (`dimFade`, `dimForeground(_:dimmed:)`, `dimOpacity(up:down:)`), with Reduce Motion too, as
/// it is a fade; whatever changed while the wrist was down is drawn at once.
enum WatchMotion {
    /// The wrist-down look coming and going.
    static let dimFade = Animation.easeInOut(duration: 0.25)

    /// A key's shape, a bar's color, a caption's words changing within one exercise: on the
    /// phone's swap.
    static var change: Animation {
        SetMotion.restSwap
    }

    /// How far the name moves in the shift: from its place up past the screen's top edge.
    static let shift = WatchPage.topInset

    /// From the change to the last part in place on a move to another exercise.
    static let move = max(
        SetMotion.moveShift,
        SetMotion.arriveDelay(.equipment) + SetMotion.arriveFade,
    )

    /// When `part` starts to leave on a move: the key first, then the rest, bottom first.
    static func leaveDelay(_ part: SetMotion.Part) -> Double {
        part == .equipment ? 0 : SetMotion.leaveStagger
    }
}

extension EnvironmentValues {
    /// Where the exercise's parts stand in a move to another (`View.watchMove(on:)`).
    @Entry var movePhase = TransitionPhase.identity
}

extension View {
    /// Changing on `value` with `animation`, or at once with none; none wrist down, or as the
    /// wrist comes up.
    func watchAnimation(_ animation: Animation?, value: some Equatable) -> some View {
        modifier(WatchAnimation(animation: animation, value: value))
    }

    /// A new view in the slot each time `key` changes, swapped as the phone swaps its figures
    /// and a rest (`SetMotion.restSwap`): the old one going over the swap's first part, the new
    /// one coming over the rest, in one stack so neither moves the other. With `rises` off,
    /// they fade in place: a key's word.
    func watchSwap(
        on key: some Hashable,
        alignment: Alignment = .leading,
        rises: Bool = true,
    ) -> some View {
        let swap = AnyTransition.asymmetric(
            insertion: .modifier(
                active: SlotSwap(swap: 0, isComing: true, rises: rises),
                identity: SlotSwap(swap: 1, isComing: true, rises: rises),
            ),
            removal: .modifier(
                active: SlotSwap(swap: 1, isComing: false, rises: rises),
                identity: SlotSwap(swap: 0, isComing: false, rises: rises),
            ),
        )
        return ZStack(alignment: alignment) {
            id(key).transition(swap)
        }
        .watchAnimation(SetMotion.restSwap, value: key)
    }

    /// The page, a new one each time `exercise` changes, its parts moving as the phone's do
    /// between exercises: the old ones leaving, the new ones arriving (`watchPart(_:)`,
    /// `watchShift(cameBy:leavesBy:)`), the two pages in one stack so neither moves the other.
    /// Set on the whole page: set on each of its header, middle, and key, only the header moved,
    /// the other two changing at once.
    func watchMove(on exercise: some Hashable, alignment: Alignment = .leading) -> some View {
        ZStack(alignment: alignment) {
            id(exercise).transition(MoveTransition())
        }
        .watchAnimation(.linear(duration: WatchMotion.move), value: exercise)
    }

    /// The set page's top out of a rest before another exercise into that exercise's first set,
    /// or back: its parts moving to their new places on the swap's curve, the count going as the
    /// name comes up into its place; with Reduce Motion, the two tops crossfading in place.
    func nextTurn(isNext: Bool) -> some View {
        modifier(NextTurn(isNext: isNext))
    }

    /// One of the exercise's parts under its name in a move: leaving bottom first, fading as it
    /// drops, and arriving top first, fading as it rises.
    func watchPart(_ part: SetMotion.Part) -> some View {
        modifier(MovePart(part: part))
    }

    /// The name in a move: shifting up out of its place as the next comes up into it, the
    /// other way up a superset's loop.
    func watchShift(cameBy: WatchFace.Way, leavesBy: WatchFace.Way) -> some View {
        modifier(MoveShift(cameBy: cameBy, leavesBy: leavesBy))
    }

    /// In `color` wrist up and `dimmed` wrist down, crossfading between them as the wrist moves
    /// (`WatchMotion.dimFade`); a change of `color` itself is drawn at once.
    func dimForeground(_ color: Color, dimmed: Color) -> some View {
        modifier(DimForeground(color: color, dimmed: dimmed))
    }

    /// At opacity `up` wrist up and `down` wrist down, fading between them as the wrist moves
    /// (`WatchMotion.dimFade`).
    func dimOpacity(up: Double, down: Double) -> some View {
        modifier(DimOpacity(up: up, down: down))
    }

    /// One of the finished page's parts, hidden each time `trigger` goes up until the finish's
    /// burst and its rest are over, then arriving as an exercise's parts do, top first.
    func finishArrival(_ part: SetMotion.Part, trigger: Int) -> some View {
        modifier(FinishArrival(part: part, trigger: trigger))
    }
}

/// A finished page's part coming in after the burst. A keyframe animation rests at its initial
/// value, here the part in place, so the page is drawn settled until a finish plays.
private struct FinishArrival: ViewModifier {
    let part: SetMotion.Part
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var isWristDown

    /// From the finish to the parts starting to arrive: the burst, then the phone's rest after
    /// it.
    private static let start = PrimaryKeyButtonStyle.finishBurst
        + PrimaryKeyButtonStyle.finishRest

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { content, shown in
            let shown = isWristDown ? 1 : shown
            content
                .opacity(shown)
                .offset(y: reduceMotion ? 0 : (1 - shown) * SetMotion.arriveRise)
        } keyframes: { _ in
            MoveKeyframe(0)
            LinearKeyframe(0, duration: Self.start + SetMotion.arriveDelay(part))
            LinearKeyframe(1, duration: SetMotion.arriveFade, timingCurve: .easeOut)
        }
    }
}

/// A part of the slot going or coming, `swap` from 0 to 1 on the swap's curve, as the phone's
/// figures and rest swap (`SetRest`).
private struct SlotSwap: ViewModifier, Animatable {
    var swap: CGFloat
    let isComing: Bool
    let rises: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var animatableData: CGFloat {
        get { swap }
        set { swap = newValue }
    }

    func body(content: Content) -> some View {
        let handOff = SetMotion.restHandOff
        let shown = isComing
            ? RestRoomFade.fade(swap, from: handOff, width: 1 - handOff)
            : 1 - RestRoomFade.fade(swap, from: 0, width: handOff)
        // Going, it drops as it fades; coming, it rises into place.
        content
            .opacity(shown)
            .offset(y: reduceMotion || !rises ? 0 : (1 - shown) * SetMotion.arriveRise)
    }
}

private struct NextTurn: ViewModifier {
    let isNext: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        Group {
            if reduceMotion {
                // One stack, so the going top and the coming one overlap rather than stack.
                ZStack(alignment: .topLeading) {
                    content.id(isNext).transition(.opacity)
                }
            } else {
                content
            }
        }
        .watchAnimation(WatchMotion.change, value: isNext)
    }
}

/// Hands a move's phase to the parts, which each move on their own clock.
private struct MoveTransition: Transition {
    func body(content: Content, phase: TransitionPhase) -> some View {
        content.environment(\.movePhase, phase)
    }
}

private struct MovePart: ViewModifier {
    let part: SetMotion.Part
    @Environment(\.movePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .offset(y: reduceMotion ? 0 : offset)
            .animation(animation, value: phase)
    }

    private var offset: CGFloat {
        switch phase {
        case .willAppear: SetMotion.arriveRise
        case .didDisappear: SetMotion.leaveDrop
        case .identity: 0
        }
    }

    private var animation: Animation {
        if phase == .didDisappear {
            .easeIn(duration: SetMotion.leaveFade).delay(WatchMotion.leaveDelay(part))
        } else {
            .easeOut(duration: SetMotion.arriveFade).delay(SetMotion.arriveDelay(part))
        }
    }
}

private struct MoveShift: ViewModifier {
    let cameBy: WatchFace.Way
    let leavesBy: WatchFace.Way
    @Environment(\.movePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .offset(y: reduceMotion ? 0 : offset)
            .animation(SetMotion.shiftCurve, value: phase)
    }

    /// Down the workout, the name leaves up and the next comes from below; up a loop, the
    /// other way.
    private var offset: CGFloat {
        switch phase {
        case .willAppear: cameBy == .down ? WatchMotion.shift : -WatchMotion.shift
        case .didDisappear: leavesBy == .down ? -WatchMotion.shift : WatchMotion.shift
        case .identity: 0
        }
    }
}

/// The animation scoped to the look's own modifiers (`animation(_:body:)`), so it alone fades
/// on the wrist's move, under `WatchAnimation`'s "nothing else moves" then.
private struct DimForeground: ViewModifier {
    let color: Color
    let dimmed: Color
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    func body(content: Content) -> some View {
        let isDimmed = isWristDown || forcesDim
        content.animation(WatchMotion.dimFade) { content in
            content.modifier(ColorMix(dim: isDimmed ? 1 : 0, color: color, dimmed: dimmed))
        }
    }
}

/// `color` mixed toward `dimmed` by `dim`, which alone animates.
private struct ColorMix: ViewModifier, Animatable {
    var dim: Double
    let color: Color
    let dimmed: Color

    var animatableData: Double {
        get { dim }
        set { dim = newValue }
    }

    func body(content: Content) -> some View {
        content.foregroundStyle(color.mix(with: dimmed, by: dim))
    }
}

private struct DimOpacity: ViewModifier {
    let up: Double
    let down: Double
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    func body(content: Content) -> some View {
        let isDimmed = isWristDown || forcesDim
        content.animation(WatchMotion.dimFade) { $0.opacity(isDimmed ? down : up) }
    }
}

private struct WatchAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation?
    let value: Value
    @Environment(\.isLuminanceReduced) private var isWristDown
    @Environment(\.forcesDim) private var forcesDim

    func body(content: Content) -> some View {
        let isStill = isWristDown || forcesDim
        content
            // Nearer the content, so it has the last word: as the wrist comes up, whatever
            // changed while it was down is drawn at once.
            .transaction(value: isStill) { $0.animation = nil }
            .animation(isStill ? nil : animation, value: value)
    }
}
