import SwiftUI

/// A row's name over an optional detail line, given in parts. With no parts there is no line at
/// all, not an empty one. VoiceOver reads it as one element, "name, detail", with the detail in
/// words when `spokenDetail` is given.
///
/// Given a `focus`, it is the current exercise of a workout: the name grows large, its note, if
/// any, shows whole under it, a tap on it opening the exercise's sheet with the note being
/// written, and the detail gives way to, top to bottom, its sets as a bar of segments, each
/// labeled under it (`SetLine`), the set's own figures, large, side by side, with chevrons
/// (`CurrentFigures`, in `SetRoom`), and what follows the set under them, "then rest 1:00" or
/// "last set", the label growing to their height. For an exercise done a side at a time, the
/// segments go unlabeled (`SetSegments`) over a caption line, "Set 1 of 3 · Left"
/// (`ProgressLine`) with what follows at its end (`CaptionLine`), and the figures stand alone.
/// At the accessibility sizes the caption is "1 of 3" alone, its side on a line under it, the
/// figures stand one over the other, and the logged sets are listed under them (`LoggedSets`).
/// A tap on a set or a figure opens the set's sheet (`setTargets()`), on
/// any other part the row's own. Changed in an animation, the
/// name scales between its two sizes (`GrowingName`), and the parts under it come in, and go, in
/// turn (`SetMotion`).
///
/// A finished exercise (`isDone`) goes quiet: its name in `textSecondary`, its detail in
/// `textTertiary`. The exercise next after a rest between two exercises (`isNextUp`) grows a
/// step for the rest's length, its name part of the way to the current exercise's size
/// (`nextGrowth`).
public struct RowLabel: View {
    private let title: String
    private let detail: [String]
    private let spokenDetail: String?
    private let focus: RowFocus?
    /// How far the exercise is through its sets in a workout, shown as bars at the trailing
    /// end of its detail line, or as segments on the current exercise.
    private let bars: SetProgress?
    /// On the current exercise, the rest between its sets, which takes the figures' slot.
    private let setRest: SetRest?
    private let isDone: Bool
    /// Whether it is the exercise next after the rest running, which grows a step.
    private let isNextUp: Bool

    /// How far the name of the exercise next after a rest grows toward the current exercise's
    /// size: about 22 pt from a row's 17 and the current exercise's 28, as in the drawing picked.
    static let nextGrowth: CGFloat = 5 / 11

    /// The label's height as a row, which its height runs from and back to, so the
    /// label grows and shrinks over the whole animation, on its curve.
    @State private var restingHeight: CGFloat = 0
    /// The label's height as the current exercise, which the height runs from as it shrinks back:
    /// by then its column has given up the parts that made it that tall.
    @State private var grownHeight: CGFloat = 0

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.restingLabelFloor) private var restingLabelFloor
    @Environment(\.exerciseMoveWay) private var exerciseMoveWay

    public init(
        title: String,
        detail: [String],
        spokenDetail: String? = nil,
        focus: RowFocus? = nil,
        bars: SetProgress? = nil,
        setRest: SetRest? = nil,
        isDone: Bool = false,
        isNextUp: Bool = false,
    ) {
        self.setRest = setRest
        self.isDone = isDone
        self.isNextUp = isNextUp
        self.title = title
        self.detail = detail
        self.spokenDetail = spokenDetail
        self.focus = focus
        self.bars = bars
    }

    /// A row whose detail is one line, or none.
    public init(title: String, detail: String?) {
        self.init(title: title, detail: detail.map { [$0] } ?? [])
    }

    public var body: some View {
        let detailText = Self.detailText(detail, stacked: dynamicTypeSize.isAccessibilitySize)
        content(detailText)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenLabel)
    }

    /// The name stays where it is as the row grows: the label stands at its height from the start,
    /// from its top, and the progress line and the numbers come in below the name inside it.
    private func content(_ detailText: String?) -> some View {
        StandingHeight(
            growth: focus == nil ? 0 : 1,
            isCurrent: focus != nil,
            // On a rail, a row stands at least as tall as two lines: growing from its own
            // height, the label's first points of growth, and a shrink's last, moved nothing,
            // so the rows below ran ahead of the growth and came back as it ended.
            restingHeight: max(restingHeight, restingLabelFloor),
            grownHeight: grownHeight,
        ) {
            column(detailText)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                    if focus == nil {
                        restingHeight = height
                    } else {
                        grownHeight = height
                    }
                }
        }
        // Nothing under the name shows past the height it stands at, so as it opens each part
        // shows only once the rows below have made room for it, and as it closes, a part still
        // going is cut off by its bottom, never over them.
        .clipShape(BottomClip())
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func column(_ detailText: String?) -> some View {
        let nameGrowth = focus != nil ? 1 : isNextUp ? Self.nextGrowth : 0
        return VStack(alignment: .leading, spacing: Spacing.xxs) {
            GrowingName(
                title: title,
                growth: nameGrowth,
                color: isDone ? .textSecondary : .textPrimary,
            )
            // Only the current exercise's, whole, wrapped by the system; with none, the column
            // is as it was before notes.
            if let note = focus?.note {
                Text(note)
                    .font(.ppNote)
                    .foregroundStyle(.pp(.textSecondary))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    // With the stack's spacing, the drawing's 4 pt under the name.
                    .padding(.top, Spacing.xxs)
                    .setTarget(
                        .note,
                        spoken: String(localized: "Note, \(note)"),
                        hint: String(localized: "Edits this exercise's note"),
                    )
                    .part(.note)
            }
            // Out of a workout, a row with no detail has nothing under its name, not even
            // spacing.
            if detailText != nil || focus != nil {
                VStack(alignment: .leading, spacing: focus == nil ? Spacing.sm : Spacing.lg) {
                    // The detail line gives way to the segments and the caption line, in the
                    // same place; a row's bars are at the detail line's trailing end: beside it,
                    // or under it at the accessibility sizes, where beside it eight bars squeezed
                    // the line to nothing.
                    linesAndBars {
                        lines(detailText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let bars, focus == nil {
                            barsOnFirstLine(bars)
                                .part(.progress)
                        }
                    }
                    if let focus {
                        SetRoom(
                            figures: focus.figures,
                            rest: setRest,
                            under: focus.showsSetLine(bars, size: dynamicTypeSize) ? focus : nil,
                        )
                        .part(.figures)
                        // None for a set done a side at a time, as it has no set line: its mark
                        // gives one side's numbers as the whole set's.
                        if dynamicTypeSize.isAccessibilitySize, !focus.sets.isEmpty,
                           bars?.sidesDone == nil
                        {
                            LoggedSets(marks: focus.sets)
                                .part(.figures)
                        }
                    }
                }
            }
        }
    }

    /// The lines and the bars beside them, or, at the accessibility sizes, the bars under them.
    private var linesAndBars: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .trailing, spacing: Spacing.xxs))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Spacing.sm))
    }

    /// The detail line and the progress line, one over the other, as one gives way to the other.
    private func lines(_ detailText: String?) -> some View {
        ZStack(alignment: .topLeading) {
            if let detailText {
                Text(AttributedString.monoNumbers(
                    detailText,
                    font: .ppRowDetailNumber,
                ))
                .font(.ppRowDetail)
                .foregroundStyle(.pp(isDone ? .textTertiary : .textSecondary))
                // Never over the progress line: back once it has gone, and gone as the name
                // starts to grow, before the progress line comes in.
                .opacity(showsDetail ? 1 : 0)
                .animation(
                    showsDetail
                        ? SetMotion.detailIn(way: exerciseMoveWay)
                        // Out of a rest, the next exercise's line stays until the progress line
                        // comes in to take its place.
                        : isNextUp ? SetMotion.detailOutOfRest
                        : SetMotion.detailOut(way: exerciseMoveWay),
                    value: showsDetail,
                )
                // At the accessibility sizes, a part to a line, the detail stood taller than the
                // caption line taking its place, and its room, unseen, held the figures a line
                // or two lower: on the current exercise it takes none, drawn from the top as it
                // fades.
                .fixedSize(horizontal: false, vertical: true)
                .frame(
                    height: dynamicTypeSize.isAccessibilitySize && !showsDetail ? 0 : nil,
                    alignment: .top,
                )
            }
            if let focus {
                let isOnSet = setRest?.isOnSet ?? focus.isOnSet
                VStack(alignment: .leading, spacing: Spacing.sm) {
                    if let bars, focus.showsSetLine(bars, size: dynamicTypeSize) {
                        SetLine(progress: bars, marks: focus.sets, isOnSet: isOnSet)
                    } else {
                        if let bars {
                            SetSegments(progress: bars, isOnSet: isOnSet)
                        }
                        FocusCaption(
                            focus: focus,
                            isResting: setRest?.isResting == true,
                            startInTime: setRest?.startInTime,
                        )
                    }
                }
                .padding(.top, Spacing.sm)
                .part(.progress)
            }
        }
    }

    /// Whether the detail line shows: on a row at rest, its name at a row's size.
    private var showsDetail: Bool {
        focus == nil
    }

    /// The bars, centered on the first line of the line beside them: in a box as tall as one line
    /// of its text at every size.
    private func barsOnFirstLine(_ bars: SetProgress) -> some View {
        ZStack {
            Text(verbatim: "0")
                .font(.ppRowDetail)
                .hidden()
            SetBars(bars)
        }
        .fixedSize()
    }

    private var spokenLabel: String {
        let isResting = setRest?.isResting == true
        // A rest's or a set's own count reads as its own element after the label
        // (`SetRest.spoken`), in the figures' place. Landing on "Start in", the label says the
        // set's figures and "start in 5 seconds".
        let startIn = setRest?.spokenStartIn
        let hidesFigures = isResting || setRest?.kind == .count
        let parts = if let focus {
            [
                title,
                // Resting, the caption's "Set 1 of 3 done" says what the bars' words say.
                [
                    isResting && bars != nil ? nil : focus.place.text,
                    focus.showsSide ? focus.side : nil,
                ]
                .compactMap(\.self).joined(separator: ", "),
                hidesFigures ? "" : focus.spokenFigures,
                isResting || startIn != nil || !focus.showsAfter
                    ? "" : focus.spokenAfter ?? focus.after ?? "",
                startIn ?? "",
            ]
        } else {
            [title, spokenDetail ?? detail.joined(separator: ", ")]
        }
        return (parts + [bars?.spoken ?? ""]).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// The detail line from its parts, or nil for none. Joined with dots, each part kept whole,
    /// so a long line wraps between parts; stacked, at the accessibility sizes, a part to a line
    /// with no dots.
    public static func detailText(_ parts: [String], stacked: Bool) -> String? {
        guard !parts.isEmpty else { return nil }
        guard !stacked else { return parts.joined(separator: "\n") }
        // The space before a dot is no-break too, so a line never starts with one.
        return parts
            .map { $0.replacingOccurrences(of: " ", with: noBreakSpace) }
            .joined(separator: "\(noBreakSpace)· ")
    }
}

let noBreakSpace = "\u{00A0}"

/// A row grown into the current exercise of a workout: its note, its set, its figures.
public struct RowFocus: Equatable {
    /// Which set it is on: "Set 1 of 3", and "done" after it while resting.
    public var place: SetPlace
    /// The side the set works, "Left", for an exercise done one side at a time.
    public var side: String?
    public var figures: [Figure]
    /// The figures in words, for VoiceOver.
    public var spokenFigures: String
    /// What follows the set, at the caption line's end: "then rest 1:00", "last set"; nil for
    /// nothing.
    public var after: String?
    /// `after` in words, for VoiceOver, "then rest 1 minute": a clock time read as one.
    public var spokenAfter: String?
    /// The exercise's note, the person's own cues, shown whole under the name; nil for none.
    public var note: String?
    /// Whether the side shows: not while resting after the set, when "done" takes its place;
    /// unseen, it keeps its room, so the caption line keeps the height a side gives it.
    public var showsSide: Bool {
        !place.isDone
    }

    /// The set as VoiceOver hears it come up, from the parts its row's own label reads:
    /// "Dumbbell row, Set 2 of 3, Left, 10 reps, 25 pounds".
    public func spokenUpNext(title: String) -> String {
        [title, place.text, showsSide ? side : nil, spokenFigures]
            .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", ")
    }

    /// Whether `after` shows; unseen, it keeps its room, as on a set's first side, where the
    /// other side follows, so the line holds the height the second side's rest gives it.
    public var showsAfter = true
    /// Words the line's end keeps room for, unseen, in every state of the set: a timed set's
    /// time and its "then rest", so the line, and the figures under it, never move between them.
    public var afterRoom: [String] = []
    /// Each of its sets as its line labels them (`SetLine`), where `showsSetLine` says the line
    /// shows; none draws the caption line in its place.
    public var sets: [SetMark] = []
    /// Whether a bar is green, its set named: not once the set is logged and drawn done while
    /// the exercise stays current, before the move on, as through a rest after it.
    public var isOnSet = true

    /// Whether its sets read as a labeled line, with what follows the set under the figures,
    /// rather than the caption line: at the default sizes, on an exercise not done a side at a
    /// time.
    func showsSetLine(_ bars: SetProgress?, size: DynamicTypeSize) -> Bool {
        !sets.isEmpty && bars?.sidesDone == nil && bars != nil && !size.isAccessibilitySize
    }

    public init(
        place: SetPlace,
        side: String? = nil,
        figures: [Figure],
        spokenFigures: String,
        after: String? = nil,
    ) {
        self.place = place
        self.after = after
        self.side = side
        self.figures = figures
        self.spokenFigures = spokenFigures
    }

    /// A number shown large, with what it counts: "10" "reps".
    public struct Figure: Hashable {
        public var number: String
        public var unit: String
        /// Whether a tap on it opens the set's sheet, its chevrons beside it.
        public var opens: Bool
        /// Its button as VoiceOver reads it, where it opens: "10 reps".
        public var spoken: String

        public init(number: String, unit: String, opens: Bool = false, spoken: String = "") {
            self.number = number
            self.unit = unit
            self.opens = opens
            self.spoken = spoken
        }
    }
}

#Preview {
    VStack(spacing: Spacing.md) {
        RowLabel(title: "Goblet squat", detail: "Kettlebell")
        RowLabel(
            title: "Dumbbell row",
            detail: ["3 × 10 reps per side", "50 lb"],
        )
        RowLabel(title: "Pigeon stretch", detail: ["60 s per side"])
        RowLabel(title: "Push-up", detail: nil)
        RowLabel(
            title: "Dumbbell row",
            detail: [],
            focus: RowFocus(
                place: SetPlace(word: "Set", number: 1, total: 3),
                figures: [
                    .init(number: "10", unit: "reps per side"),
                    .init(number: "50", unit: "lb"),
                ],
                spokenFigures: "",
                after: "then rest 1:00",
            ),
            bars: SetProgress(done: 1, total: 3, spoken: ""),
        )
    }
    .padding()
    .background(Color.pp(.background))
}
