import SwiftUI

/// The current exercise's caption line: its first subview at the leading edge, "Set 1 of 3", and
/// each one after it, "next rest 1:00", at the trailing edge where it fits beside the first with
/// `spacing` between them; else under the first, at the leading edge. Each end subview is placed
/// by its own width, so words that fit stay on the line even where wider words the line keeps
/// room for (hidden subviews) would not; the line is as tall as its tallest end needs.
///
/// A hidden subview marked `besideEnds()` is the lead as it reads while an end shows, "Round 1
/// of 3" without the "done" that shows only while the ends are faded: the ends fit by its width,
/// and the lead's room past it may sit under them, so "done" kept laid out never pushes "then
/// rest 0:05" under the line, nor moves it as it comes and goes. Ends under the lead go under it
/// as it reads beside them, so in a narrow column "done"'s own line is the first line of
/// "next rest 0:05", not a blank line over it.
struct CaptionLine: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache _: inout ()) -> CGSize {
        frames(proposal.width, subviews).size
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal _: ProposedViewSize,
        subviews: Subviews,
        cache _: inout (),
    ) {
        let frames = frames(bounds.width, subviews)
        for (subview, (origin, offer)) in zip(subviews, frames.placed) {
            subview.place(
                at: CGPoint(x: bounds.minX + origin.x, y: bounds.minY + origin.y),
                proposal: offer,
            )
        }
    }

    private func frames(
        _ width: CGFloat?,
        _ subviews: Subviews,
    ) -> (placed: [(CGPoint, ProposedViewSize)], size: CGSize) {
        guard let lead = subviews.first else { return ([], .zero) }
        let leadIdeal = lead.sizeThatFits(.unspecified)
        let besideEnds = subviews.dropFirst().first { $0[BesideEnds.self] }
        let besideWidth = besideEnds?.sizeThatFits(.unspecified).width ?? leadIdeal.width
        // The lead's room that shows only while the ends don't.
        let hang = max(leadIdeal.width - besideWidth, 0)
        let ends = subviews.dropFirst().filter { !$0[BesideEnds.self] }
        let endSizes = ends.map { $0.sizeThatFits(.unspecified) }
        let width = width ?? (leadIdeal.width + spacing + (endSizes.map(\.width).max() ?? 0))
        func fits(_ endWidth: CGFloat) -> Bool {
            besideWidth + spacing + endWidth <= width
        }
        let full = ProposedViewSize(width: width, height: nil)
        // The lead keeps clear of the widest end beside it, bar its hang; with none beside it,
        // the whole line. Either way it is as tall as at the whole line's width, so an end under
        // it goes there.
        let leadOffer = endSizes.map(\.width).filter(fits).max()
            .map { ProposedViewSize(width: min(width - spacing - $0 + hang, width), height: nil) }
            ?? full
        let leadHeight = lead.sizeThatFits(leadOffer).height
        // An end under the lead goes under the lead as it reads beside the ends: the rows the
        // lead needs only while they are faded, "done" on a line of its own in a narrow
        // column, sit under the ends, which never show with it.
        let endsTop = besideEnds?.sizeThatFits(leadOffer).height ?? leadHeight
        var placed = [(CGPoint.zero, leadOffer)]
        var height = leadHeight
        var endFrames = zip(ends, endSizes).makeIterator()
        for subview in subviews.dropFirst() {
            if subview[BesideEnds.self] {
                placed.append((.zero, leadOffer))
            } else if let (end, size) = endFrames.next() {
                if fits(size.width) {
                    placed.append((CGPoint(x: width - size.width, y: 0), .unspecified))
                    height = max(height, size.height)
                } else {
                    placed.append((CGPoint(x: 0, y: endsTop), full))
                    height = max(height, endsTop + end.sizeThatFits(full).height)
                }
            }
        }
        return (placed, CGSize(width: width, height: height))
    }

    fileprivate struct BesideEnds: LayoutValueKey {
        static let defaultValue = false
    }
}

/// The current exercise's caption line as `RowLabel` draws it for a set done a side at a time:
/// "Set 1 of 3" (`ProgressLine`), and at its end "next rest 1:00" (`CaptionEndWords`), fitted
/// by the lead without "done"; at the accessibility sizes, "1 of 3" alone. While a
/// list crossfades by identity, the caption as the screen has it now (`CaptionInPlace`) in place
/// of its own.
struct FocusCaption: View {
    let focus: RowFocus
    let isResting: Bool
    /// A timed set's time in words, "30 seconds", during its "Start in"; nil otherwise.
    var startInTime: String?

    @Environment(\.captionInPlace) private var captionInPlace
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let focus = captionInPlace?.focus ?? focus
        let isResting = captionInPlace?.isResting ?? isResting
        if dynamicTypeSize.isAccessibilitySize {
            // "1 of 3" alone: what follows the set, kept laid out under it, held the figures
            // up to four lines lower through every set (as drawn and picked 2026-12-23). A timed
            // set's time, "30 seconds", stays under it through its "Start in", which says
            // nothing else of the set, its line kept through the exercise so nothing moves.
            VStack(alignment: .leading, spacing: 0) {
                ProgressLine(focus: focus, keepsDoneRoom: false)
                // `afterRoom` is kept for a timed set alone.
                if !focus.afterRoom.isEmpty {
                    ZStack(alignment: .topLeading) {
                        ForEach(focus.afterRoom, id: \.self) { AfterText(after: $0).hidden() }
                        startInTime.map { AfterText(after: .init($0)) }
                    }
                }
            }
        } else {
            line(focus, isResting: isResting)
        }
    }

    private func line(_ focus: RowFocus, isResting: Bool) -> some View {
        CaptionLine(spacing: Spacing.md) {
            // "done" follows only a set with a rest after it, which the end words say.
            ProgressLine(focus: focus, keepsDoneRoom: focus.after != nil || focus.place.isDone)
            ProgressLine(focus: focus, keepsDoneRoom: false)
                .hidden()
                .besideEnds()
            CaptionEndWords(focus: focus, isResting: isResting)
        }
    }
}

/// The current exercise's caption line as the screen has it now, which a list crossfading by
/// identity draws in its copy going out too (`FocusCaption`): with Reduce Motion, a rest's start
/// and end crossfade the whole list, and the line changes in place in it, rather than the old
/// words, "· Left", fading out over the new, "done"; at the default sizes, the labels under the
/// bars, their numbers and colors changing in place. Only the line: the rest of the copy going
/// out, VoiceOver's label included, keeps what it had as it fades.
public struct CaptionInPlace: Equatable {
    var focus: RowFocus
    var isResting: Bool

    public init(focus: RowFocus, setRest: SlotCount?) {
        self.focus = focus
        isResting = setRest?.isResting == true
    }
}

extension EnvironmentValues {
    /// Set while a list crossfades between two states of one current exercise.
    @Entry public var captionInPlace: CaptionInPlace?
}

extension View {
    /// Marks a hidden subview of `CaptionLine` as its lead as it reads while an end shows.
    func besideEnds() -> some View {
        layoutValue(key: CaptionLine.BesideEnds.self, value: true)
    }
}

extension SlotCount {
    /// A timed set's time in words, "30 seconds", during its "Start in"; nil otherwise.
    var startInTime: String? {
        guard case let .startIn(time) = kind else { return nil }
        return time
    }
}

/// The words at the caption line's end, "next rest 1:00", "30 seconds", or "last set": laid out
/// through a rest too, faded, so the line keeps its height, and with all the words it keeps room
/// for (`RowFocus.afterRoom`) laid out unseen, so the line is as tall in each of a set's states:
/// "30 seconds" stays beside "Round 1 of 3 · Left" where "next rest 0:30" will wrap under it,
/// and the line holds that second line's height throughout. Words that change fade where each
/// is placed, the old gone before the new show, never legible together, both within the slot's
/// swap (`SetMotion.restSwap`, `SetRoom.handOff`); each words a view of their own, so an unseen
/// "next rest" never shows as it gives way. Subviews of `CaptionLine`, after its lead.
struct CaptionEndWords: View {
    let focus: RowFocus
    let isResting: Bool

    var body: some View {
        ForEach(focus.afterRoom, id: \.self) { AfterText(after: $0).hidden() }
        // None with nothing after the set, so no empty line sits under the lead.
        focus.after.map { after in
            AfterText(after: after)
                .opacity(focus.showsAfter ? 1 : 0)
                .modifier(SetRoomGoing(isResting: isResting))
                .id(after)
                .transition(Self.change)
        }
    }

    /// The old words fade over the swap's first part, the new over the next, as the figures
    /// and a wait swap.
    private static var change: AnyTransition {
        let part = SetMotion.roll * SetRoom.handOff
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: part).delay(part)),
            removal: .opacity.animation(.easeIn(duration: part)),
        )
    }
}

/// What follows a set, in the caption line's type: "next" dimmer than what it names, as on the
/// Lock Screen card; words with no label in one gray.
struct AfterText: View {
    let after: RowFocus.After

    var body: some View {
        let words = Text(AttributedString.monoNumbers(after.text, font: .ppCurrentProgress))
        Group {
            if let label = after.label {
                let next = Text(label).foregroundStyle(Color.pp(.textTertiary))
                Text("\(next) \(words.foregroundStyle(Color.pp(.textPrimary)))")
            } else {
                words.foregroundStyle(.pp(.textSecondary))
            }
        }
        .font(.ppCurrentProgress)
    }
}
