import SwiftUI

/// The count in the current exercise's figures' slot, in their place (`SetRoom`): the rest between
/// two of its sets, a set's "Start in", or a timed set's own count (`Kind`). A rest is "Rest" in a
/// caption's style over the countdown in a figure's, white while paused.
/// Logging the set swaps the two on one curve from the tap (`SetMotion.restSwap`): the set's
/// parts fade as they drop a few points, "next rest 1:00" at the caption line's end with them,
/// then the rest's fade in as they rise into place; at the rest's end they swap back the same
/// way. Skip rest, filling, and +15 s are at the bottom, in the key's place (`CountKeys`).
public struct SlotCount {
    /// The count's length, which the countdown shows before it runs.
    let length: Int
    /// Where the count stands. Paused, it stays white, as the workout's paused time does (decided
    /// 2026-11-24). Over, it is swapping back: the countdown holds still as it goes, never rolling
    /// its last figure, at 0:00, or, cut short by Skip rest, at the time it had left.
    let state: CountState
    /// Whether each second and +15 s turn the countdown's figure: once it is up. Turning as it
    /// came in, its end set at the log, it rolled from its length to itself.
    let turns: Bool
    /// What waits in the slot: a rest, a set's "Start in", or a timed set's own count.
    public let kind: Kind

    /// Whether the count is in the slot: begun and not over.
    public var isRunning: Bool {
        state.isUnderWay
    }

    /// Whether the countdown's figure turns: once it is up (`turns`), and over, as it goes. Not
    /// turning in the change that ends it, a rest run out took the swap's animation and rolled
    /// down to 0:00 as it went, where its last change is at once. Skip rest's holds its time.
    var turnsFigure: Bool {
        turns || state.isOver
    }

    /// Whether a rest runs in the slot: "next rest 1:00" goes for a rest only, and stays through
    /// "Start in" and a set's count, as through a reps set.
    var isResting: Bool {
        isRunning && kind == .rest
    }

    /// Whether the set's segment is green, as the set is under way: not through a rest, nor
    /// through a set's "Start in", but while its count runs, and held where its log
    /// stopped it until the segment turns purple.
    var isOnSet: Bool {
        switch kind {
        case .rest: !isRunning
        case .startIn: false
        case .count: true
        }
    }

    /// "start in 5 seconds", for the exercise's label during "Start in"; nil otherwise.
    var spokenStartIn: String? {
        guard case .startIn = kind else { return nil }
        return String(localized: "start in \(length) seconds")
    }

    /// What a wait in the figures' slot is.
    public enum Kind: Equatable, Sendable {
        /// "Rest" over the countdown.
        case rest
        /// "Start in" over the short count, nothing under it: a timed set's time in words ("30
        /// seconds"), `time`, is at the caption line's end; a reps set has none.
        case startIn(time: String? = nil)
        /// A timed set's own count where the figures stand, with no word over it and no bar.
        case count
    }

    public init(length: Int, state: CountState, turns: Bool = false, kind: Kind = .rest) {
        self.length = length
        self.state = state
        self.turns = turns
        self.kind = kind
    }

    /// The wait as VoiceOver reads it while it runs: its own element after the exercise's label,
    /// which holds every other part of the current exercise as one, "Rest", "Start in", or, for
    /// a timed set's own count, "Time left", its time left as its value, changing as the
    /// countdown does. Nothing before it runs, or once it is over.
    public var spoken: some View {
        SpokenRest(block: block, label: kind.spokenAs, shown: kind.shown(length: length))
            .opacity(isRunning ? 1 : 0)
            .accessibilityHidden(!isRunning)
    }

    /// The rest as a block, for its countdown: unseen before it runs, its length on the
    /// countdown, so it comes in on its time.
    var block: RestBlock {
        RestBlock(stage: isRunning ? .open : .none, length: length, state: state)
    }
}

/// The current exercise's figures slot, the same height during a set and during a rest between
/// sets: during a set, the figures and their captions; during a rest, "Rest" over the countdown,
/// its line in place of the captions', over an unseen caption's line, as under every wait's
/// countdown. There is no bar: Skip rest fills instead. "Rest" starts where the figures do, its
/// capitals' tops at theirs, and the countdown stands a line lower than the figures, which the
/// swap's fade and rise carry, the figures gone before it shows. The number row is as tall as the
/// taller of its two states, so nothing below moves as they swap. Where the sets are labeled
/// (`SetLine`), what follows the set, "next rest 2:00", sits on a line under the figures'
/// captions, in that unseen line's room, and goes with the figures for a rest or "Start in";
/// under a timed set's own count it stays, as it stays beside a reps set's figures.
///
/// `swap` runs from 0, the set up, to 1, the rest up, on the row's animation, and each part's fade
/// and rise is worked out from it, so the two swap as one move on its curve, the one going gone
/// before the one coming shows.
struct SetRoom: View, Animatable {
    let figures: [RowFocus.Figure]
    let rest: SlotCount?
    /// Where the set's line labels its sets (`SetLine`), the set whose words follow it, "then
    /// rest 2:00", "last set", on a line under the figures' units, going with them; nil where
    /// the caption line says them.
    let under: RowFocus?
    /// A timed set's time in words, which at the accessibility sizes is under its "Start in", its
    /// room kept there, under the count too, so nothing moves between them.
    let time: String?
    var swap: CGFloat

    @ScaledMetric(relativeTo: CurrentFigure.textStyle) private var size = CurrentFigure.size
    /// `ppFigureCaption`'s point size, the body style's at the default size.
    @ScaledMetric(relativeTo: .body) private var captionSize: CGFloat = 17
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize.isAccessibilitySize) private var isLarge

    init(
        figures: [RowFocus.Figure],
        rest: SlotCount?,
        under: RowFocus? = nil,
        time: String? = nil,
    ) {
        self.figures = figures
        self.rest = rest
        self.under = under
        self.time = time
        swap = rest?.isRunning == true ? 1 : 0
    }

    var animatableData: CGFloat {
        get { swap }
        set { swap = newValue }
    }

    var body: some View {
        let going = RestRoomFade.fade(swap, from: 0, width: Self.handOff)
        let coming = RestRoomFade.fade(swap, from: Self.handOff, width: 1 - Self.handOff)
        let block = rest?.block
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                CurrentFigures(figures: figures, takesTaps: rest?.isRunning != true)
                    .going(going)
                if let rest, let block {
                    // "Rest" over the countdown, as over the rest between exercises: its line
                    // takes the place of the caption's under the figures.
                    // A wait of one kind giving way to another ("Start in" reaching 0, a rest
                    // ending on a timed set's count) swaps as the figures and a rest do.
                    VStack(alignment: .leading, spacing: Spacing.sm) {
                        // Its capitals' tops where the figures' are, as far under the caption
                        // line, not the font's room over them lower.
                        // Over a timed set's own count, unseen, so the count stands where
                        // "Start in"'s did and nothing below moves between them.
                        Text(Self.word(rest.kind) ?? "Start in")
                            .font(.ppFigureCaption)
                            .foregroundStyle(.pp(.textSecondary))
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, -Self.overCapitals(size: captionSize))
                            .opacity(Self.word(rest.kind) == nil ? 0 : 1)
                            .accessibilityHidden(Self.word(rest.kind) == nil)
                        // With Reduce Motion the figure changes at once.
                        CountdownFit(size: size, seconds: rest.length) {
                            WaitCountdown(
                                block: block,
                                size: size,
                                turns: rest.turnsFigure && !reduceMotion,
                                shown: rest.kind.shown(length: rest.length),
                                label: rest.kind.spokenAs,
                            )
                        }
                    }
                    .id(rest.kind.swapID)
                    .transition(Self.kindSwap)
                    .coming(coming)
                }
            }
            if let under, rest != nil || under.after != nil || !under.afterRoom.isEmpty {
                // What follows the set, in the caption line's room under the countdown, which
                // the rest's state keeps unseen, so the slot is one height in both, as on a row
                // with the caption line. With no wait and no words, no room.
                ZStack(alignment: .topLeading) {
                    Text(verbatim: " ")
                        .font(.ppFigureCaption)
                        .accessibilityHidden(true)
                    CaptionEndWords(focus: under, isResting: rest?.isResting == true)
                        .going(Self.underGoing(going, rest: rest))
                }
                .padding(.top, Spacing.sm)
            } else if let rest, rest.isRunning || rest.kind != .rest || !isLarge {
                // Under a wait's countdown, an unseen line, so a timed slot keeps its height as a
                // rest gives way to its count; at the largest sizes none under a rest not begun.
                ZStack(alignment: .topLeading) {
                    Text(verbatim: " ")
                        .font(.ppFigureCaption)
                    if isLarge, let time {
                        AfterText(after: .init(time))
                            .opacity(rest.kind.isStartIn ? coming : 0)
                    }
                }
                .padding(.top, Spacing.sm)
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// One wait giving way to another in the slot: the one going fades as it drops, over the
    /// swap's first part, then the one coming fades in as it rises, on the change's own curve
    /// (`SetMotion.restSwap`), as the figures and a rest swap.
    private static var kindSwap: AnyTransition {
        .asymmetric(
            insertion: .modifier(
                active: KindSwap(swap: 0, isComing: true),
                identity: KindSwap(swap: 1, isComing: true),
            ),
            removal: .modifier(
                active: KindSwap(swap: 1, isComing: false),
                identity: KindSwap(swap: 0, isComing: false),
            ),
        )
    }

    /// How far the words under the figures have gone, `going` being the figures': with them
    /// under a rest and "Start in", never under a timed set's own count, which they follow as
    /// they follow a reps set's figures ("next rest 0:06").
    static func underGoing(_ going: CGFloat, rest: SlotCount?) -> CGFloat {
        rest?.kind == .count ? 0 : going
    }

    /// The word over the countdown: none over a timed set's own count.
    private static func word(_ kind: SlotCount.Kind) -> LocalizedStringKey? {
        switch kind {
        case .rest: "Rest"
        case .startIn: "Start in"
        case .count: nil
        }
    }

    /// The room a line of the system font at `size` leaves over its capitals.
    static func overCapitals(size: CGFloat) -> CGFloat {
        #if canImport(UIKit)
        let font = UIFont.systemFont(ofSize: size)
        return font.ascender - font.capHeight
        #else
        return 0
        #endif
    }

    /// Where in the swap the figures have gone and the rest starts to come in, or back.
    static let handOff = SetMotion.restHandOff
}

/// A wait going or coming in the figures' slot as another kind takes its place, `swap` from 0 to
/// 1, its fade and drop or rise worked out as `SetRoom`'s are.
private struct KindSwap: ViewModifier, Animatable {
    var swap: CGFloat
    let isComing: Bool

    var animatableData: CGFloat {
        get { swap }
        set { swap = newValue }
    }

    func body(content: Content) -> some View {
        if isComing {
            content.coming(RestRoomFade.fade(
                swap,
                from: SetRoom.handOff,
                width: 1 - SetRoom.handOff,
            ))
        } else {
            content.going(RestRoomFade.fade(swap, from: 0, width: SetRoom.handOff))
                // Going, its count holds where it stood: still ticking, a count cut short read
                // one second less as it went.
                .environment(\.waitLeaves, swap > 0)
        }
    }
}

/// A wait's countdown in the figures' slot, held where it stood once it is going
/// (`waitLeaves`).
private struct WaitCountdown: View {
    let block: RestBlock
    let size: CGFloat
    let turns: Bool
    let shown: ClosedRange<Double>
    let label: LocalizedStringKey

    @Environment(\.locale) private var locale
    @Environment(\.waitLeaves) private var leaves
    @Environment(\.restSkips) private var skips
    @State private var leftAt: Date?

    var body: some View {
        (leaves ? block.holding(at: leftAt ?? .now) : block)
            .countdown(
                size: size,
                locale: locale,
                turns: turns,
                skips: skips,
                shown: shown,
                label: label,
            )
            .onChange(of: leaves, initial: true) {
                leftAt = leaves ? .now : nil
            }
            // Read by its own element (`SlotCount.spoken`); named for its kind all the same, as
            // automation reads hidden elements too.
            .accessibilityHidden(true)
    }
}

extension EnvironmentValues {
    /// Whether a wait in the figures' slot is going, as another kind takes its place.
    @Entry var waitLeaves = false
}

extension SlotCount.Kind {
    fileprivate var isStartIn: Bool {
        if case .startIn = self { true } else { false }
    }

    /// The seconds left a countdown of this kind shows, `length` long. "Start in" reads at most
    /// its length, as it counts from after the slot has come in, so its 0:05 shows a full second
    /// at full strength; it reaches 0:00 and holds it a second before its set begins
    /// (`LiveWorkout.startInHold`).
    func shown(length: Int) -> ClosedRange<Double> {
        if case .startIn = self {
            0 ... Double(length)
        } else {
            0 ... .infinity
        }
    }

    /// What VoiceOver calls the countdown: a set's own count is read as the time it has left,
    /// never as a rest.
    var spokenAs: LocalizedStringKey {
        switch self {
        case .rest: "Rest"
        case .startIn: "Start in"
        case .count: "Time left"
        }
    }

    /// Which wait this is in the slot: a change swaps one for the other.
    var swapID: Int {
        switch self {
        case .rest: 0
        case .startIn: 1
        case .count: 2
        }
    }
}

/// A part of the set outside the figures slot, "next rest 1:00" at the caption line's end, going
/// as the rest comes in and back as it ends, on the slot's own fade, in place: words at the line's
/// end never move or cross the words beside them. `swap` as `SetRoom`'s.
struct SetRoomGoing: ViewModifier, Animatable {
    var swap: CGFloat

    init(isResting: Bool) {
        swap = isResting ? 1 : 0
    }

    var animatableData: CGFloat {
        get { swap }
        set { swap = newValue }
    }

    func body(content: Content) -> some View {
        content.opacity(1 - RestRoomFade.fade(swap, from: 0, width: SetRoom.handOff))
    }
}

extension View {
    /// A part of the set going as the rest comes in, `going` from 0 to 1: fading as it drops.
    fileprivate func going(_ going: CGFloat) -> some View {
        opacity(1 - going).offset(y: going * SetMotion.arriveRise)
    }

    /// A part of the rest coming in, `coming` from 0 to 1: fading in as it rises into place.
    func coming(_ coming: CGFloat) -> some View {
        opacity(coming).offset(y: (1 - coming) * SetMotion.arriveRise)
    }
}

/// A part's fade over a change from 0 to 1: 0 until `start`, 1 `width` later, and whole by the
/// change's end however late `start` is.
public enum RestRoomFade {
    public static func fade(_ share: CGFloat, from start: CGFloat, width: CGFloat) -> CGFloat {
        ((share - min(start, 1 - width)) / width).clamped(to: 0 ... 1)
    }
}
