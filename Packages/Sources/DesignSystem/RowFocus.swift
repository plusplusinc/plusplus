import SwiftUI

/// A row grown into the current exercise of a workout: its note, its set, its figures.
public struct RowFocus: Equatable {
    /// Which set it is on: "Set 1 of 3", and "done" after it while resting.
    public var place: SetPlace
    /// The side the set works, "Left", for an exercise done one side at a time.
    public var side: String?
    public var figures: [Figure]
    /// The figures in words, for VoiceOver.
    public var spokenFigures: String
    /// What follows the set, at the caption line's end: "next rest 1:00", "last set"; nil for
    /// nothing.
    public var after: After?
    /// `after` in words, for VoiceOver, "next rest 1 minute": a clock time read as one.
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
    /// time and its "next rest", so the line, and the figures under it, never move between them.
    public var afterRoom: [After] = []
    /// A timed set's time in words, "30 seconds", in every state of the set; nil for any other.
    public var time: String?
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
        after: After? = nil,
    ) {
        self.place = place
        self.after = after
        self.side = side
        self.figures = figures
        self.spokenFigures = spokenFigures
    }

    /// The words at the caption line's end: what comes next, brighter, after a dimmer "next", as
    /// on the Lock Screen card; or, with no label, words of the set itself, "last set", "30
    /// seconds".
    public struct After: Hashable {
        public var label: String?
        public var text: String

        public init(label: String? = nil, _ text: String) {
            self.label = label
            self.text = text
        }

        /// Read as one line, "next rest 1:00".
        public var line: String {
            [label, text].compactMap(\.self).joined(separator: " ")
        }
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
