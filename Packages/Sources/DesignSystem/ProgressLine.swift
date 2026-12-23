import SwiftUI

/// Which set or round the current exercise is on, as its caption line shows it at the
/// accessibility sizes and for a set done a side at a time (`SetLine` labels the sets otherwise):
/// "Set 2 of 3",
/// and while resting after that set, "Set 2 of 3 done". At the accessibility sizes, "2 of 3"
/// alone, the bars over it saying what it counts.
public struct SetPlace: Equatable {
    /// The word that names where it is: "Set", or "Round" in a superset.
    public var word: String
    public var number: Int
    public var total: Int
    /// Whether the set is done, resting after it: "done" shows after the line.
    public var isDone: Bool
    public var locale: Locale

    public init(
        word: String,
        number: Int,
        total: Int,
        isDone: Bool = false,
        locale: Locale = .current,
    ) {
        self.word = word
        self.number = number
        self.total = total
        self.isDone = isDone
        self.locale = locale
    }

    var numberText: String {
        number.formatted(.number.locale(locale))
    }

    var totalText: String {
        total.formatted(.number.locale(locale))
    }

    /// "Set 2 of 3", or "Set 2 of 3 done", as VoiceOver reads it.
    public var text: String {
        "\(word) \(numberText) of \(totalText)\(isDone ? " done" : "")"
    }
}

/// What the lead of the current exercise's caption line reads, part by part, as `ProgressLine`
/// draws it: "Set", "2", "of 3", then at its end "done" while resting after the set, else the
/// side, "Left", else nothing.
struct ProgressWords: Equatable {
    enum End: Equatable {
        case done
        case side(String)
    }

    var word: String
    var number: String
    var total: String
    var end: End?

    init(_ focus: RowFocus) {
        word = focus.place.word
        number = focus.place.numberText
        total = focus.place.totalText
        end = focus.place.isDone ? .done : focus.side.map(End.side)
    }
}

/// The lead of the current exercise's caption line: "Set 1 of 3", then, in one place, "done"
/// while resting after the set, or the side, "· Left", set off in the name's color; the two
/// never show together. As the sets go by only the number changes, rolling as a count's digits
/// do (`RestBlock.countdown`, Dave, 2026-11-20): "Set", "of 3" hold still, and "done" keeps its
/// room and fades, so nothing beside it moves; that room may sit under the line's end words,
/// which fade while it shows (`CaptionLine`), so "then rest 0:05" stays beside "Round 1 of 3"
/// at the default size, as before "done". Changed with no animation, as a relaunch or End's
/// set-back does, every part changes at once. With Reduce Motion the number changes in place and
/// "done" shows or goes at once. The words wrap between words, as at the accessibility sizes,
/// "done" with them; a side, or "done" in its place, goes beside the set where it fits, else
/// under it (`FigureLayout`).
struct ProgressLine: View {
    let focus: RowFocus
    /// Whether "done" keeps its room; without it, the line as it reads while a set is current,
    /// the width `CaptionLine` fits its end words by (`besideEnds()`), and the line of a set with
    /// nothing after it, which "done" never follows (`FocusCaption`).
    var keepsDoneRoom = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// Whether "done", with no side, starts a row of its own, read from where the flow put it.
    @State private var doneHasOwnRow = false

    var body: some View {
        let words = ProgressWords(focus)
        let showsDone = words.end == .done
        let isLarge = dynamicTypeSize.isAccessibilitySize
        if let side = focus.side {
            let showsSide = !showsDone
            // At the accessibility sizes, the side on a line of its own, with no dot.
            (
                isLarge
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                    : AnyLayout(FigureLayout(spacing: 0)),
            ) {
                FlowLayout(spacing: 0) {
                    placeWords(words)
                }
                // The side laid out while hidden too, so the line keeps its room through a rest.
                ZStack(alignment: .topLeading) {
                    done(showsDone, on: sharedDoneFade)
                    SideWord(side: side, isDotted: !isLarge)
                        // Within a set, Left fades to Right; a side changed as it hides, the
                        // next set's taking the place of the one just done, changes at once.
                        .transaction(value: side) {
                            if !showsSide {
                                $0.animation = nil
                            }
                        }
                        // It goes at once as "done" comes in, and comes back once "done" has gone.
                        .fading(
                            showsSide,
                            on: reduceMotion || !showsSide ? nil : Fade.inAfterOut,
                        )
                }
            }
        } else {
            // "done" one more word, kept laid out: beside "of 3" where it fits, else on a row of
            // its own, which the caption line's end words, faded while it shows, share
            // (`CaptionLine`), at the accessibility sizes or in a narrow column.
            FlowLayout(spacing: 0) {
                placeWords(words)
                done(showsDone, on: doneHasOwnRow ? sharedDoneFade : plainFade)
                    .onGeometryChange(for: Bool.self) {
                        $0.frame(in: .named(Self.flow)).minX < 1
                    } action: {
                        doneHasOwnRow = $0
                    }
            }
            .coordinateSpace(.named(Self.flow))
        }
    }

    /// Nonisolated, as the geometry closure that reads it is Sendable.
    private nonisolated static let flow = "ProgressLine.flow"

    /// "done", kept laid out while `keepsDoneRoom`, fading on `animation`. None at the
    /// accessibility sizes, where it took a line of its own under "1 of 3" through every set:
    /// the bar turning purple says it (as drawn and picked 2026-12-23).
    @ViewBuilder
    private func done(_ isShown: Bool, on animation: Animation?) -> some View {
        if keepsDoneRoom, !dynamicTypeSize.isAccessibilitySize {
            word("done").fading(isShown, on: animation)
        }
    }

    /// "done" in and out beside "of 3", where nothing else takes its place.
    private var plainFade: Animation? {
        reduceMotion ? nil : Fade.in
    }

    /// "done" in and out where it shares its place, with a side, or on a row of its own with the
    /// line's end words under the set (`CaptionLine`): it goes as quickly as they do, and
    /// comes in once they have gone, so the two are never seen over each other.
    private var sharedDoneFade: Animation? {
        guard !reduceMotion else { return nil }
        return focus.place.isDone ? Fade.inAfterOut : Fade.out
    }

    /// "Set 1 of 3 ", a word to a part, each with the space after it, so each is its own part of
    /// the flow it is put in; at the accessibility sizes "1 of 3 ", the bars over it saying what
    /// it counts (as drawn and picked 2026-12-23). The number's digits are of one width, so "of 3"
    /// holds
    /// still as it rolls.
    @ViewBuilder
    private func placeWords(_ words: ProgressWords) -> some View {
        if !dynamicTypeSize.isAccessibilitySize {
            word("\(words.word) ")
        }
        word("\(words.number) ")
            .monospacedDigit()
            // Its own roll, whatever curve else the update animates on.
            .rollsCharacters(
                on: focus.place.number,
                number: Double(focus.place.number),
                reduceMotion: reduceMotion,
            )
        word("of ")
        word("\(words.total) ")
    }

    private func word(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.ppCurrentProgress)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize()
    }
}

/// How the words at the line's end come and go: out quickly, as a leaving part does, and in over
/// the roll, once the word before them has gone.
enum Fade {
    static let out = Animation.easeOut(duration: SetMotion.leaveFade)
    static let `in` = Animation.easeOut(duration: SetMotion.roll)
    static let inAfterOut = `in`.delay(SetMotion.leaveFade)
}

extension View {
    /// Shown while `isShown`, kept laid out; a change in a motion fades on `animation`, whatever
    /// the motion's curve, and one with no animation, at once.
    func fading(_ isShown: Bool, on animation: Animation?) -> some View {
        opacity(isShown ? 1 : 0)
            .transaction(value: isShown) {
                if $0.animation != nil {
                    $0.animation = animation
                }
            }
    }
}

/// "· Left": the dot in the set's gray, the side in the name's color. Left to Right, the old side
/// fades out where it stands and the new one fades in once it has gone, so the two are never seen
/// over each other and no letter is cut, as a push clipped them, "Right" losing its g for six
/// frames. With Reduce Motion the side changes in place.
private struct SideWord: View {
    let side: String
    /// Whether the dot sets it off: not on a line of its own.
    let isDotted: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            if isDotted {
                Text(verbatim: "·\(noBreakSpace)")
                    .foregroundStyle(.pp(.textSecondary))
            }
            ZStack(alignment: .topLeading) {
                Text(verbatim: side)
                    .foregroundStyle(.pp(.textPrimary))
                    .id(side)
                    .transition(reduceMotion ? .identity : Self.swap)
            }
        }
        .font(.ppCurrentProgress)
        .fixedSize()
    }

    private static let swap = AnyTransition.asymmetric(
        insertion: .opacity.animation(Fade.inAfterOut),
        removal: .opacity.animation(Fade.out),
    )
}

#Preview {
    let line = { (number: Int, isDone: Bool, side: String?) in
        ProgressLine(focus: RowFocus(
            place: SetPlace(word: "Set", number: number, total: 3, isDone: isDone),
            side: side,
            figures: [],
            spokenFigures: "",
        ))
    }
    VStack(alignment: .leading, spacing: Spacing.md) {
        line(1, false, nil)
        line(1, true, nil)
        line(2, false, "Left")
        line(2, true, "Right")
    }
    .padding()
    .background(Color.pp(.background))
}
