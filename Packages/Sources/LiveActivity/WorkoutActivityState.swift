import Foundation

/// What the Live Activity shows of a workout in progress, on the Lock Screen, in the Dynamic
/// Island, and in a paired Watch's Smart Stack: one small value, sent to the system at each
/// change and drawn by the widget extension with no rules of its own: what it draws once the
/// content is stale is `drawn(isStale:)`'s.
///
/// It is right with no update: a count it shows runs from dates the system ticks with the app
/// asleep, and while resting its line already names the set that comes next, so a rest run out
/// to 0:00 still reads "this is next". It changes only as the workout does: a log, a rest's
/// +15 s or skip, a count begun, a pause, an edit, and a rest or count moving on in the app.
public struct WorkoutActivityState: Codable, Hashable, Sendable {
    /// One set bar, the Watch app's too: a set logged (purple), the one up (green), or one to do
    /// (gray). Coded by name.
    public enum Bar: String, Codable, Equatable, Sendable {
        case done
        case current
        case toDo
    }

    /// A count the system runs: a rest, or a timed set's own count.
    public struct Count: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case rest
            case timedSet
        }

        public var kind: Kind
        /// When it reads its full length and when it reads 0:00, as the workout's clock runs on
        /// from the update with no pause.
        public var start: Date
        public var end: Date
        /// The seconds it holds instead of running, while paused or before it is begun; nil
        /// while it runs.
        public var held: Double?

        package init(
            kind: Kind,
            start: Date,
            end: Date,
            held: Double? = nil,
        ) {
            self.kind = kind
            self.start = start
            self.end = end
            self.held = held
        }

        /// Whether it runs at this update, rather than holding.
        public var runs: Bool {
            held == nil
        }
    }

    /// One of the set's numbers with what it counts: "5" "reps", "45" "lb", "45" "seconds". A
    /// time of a minute or more is written "1:00" and needs no "min" after it, so its unit is
    /// only "per side" or empty.
    public struct Figure: Codable, Hashable, Sendable {
        public var number: String
        public var unit: String

        package init(
            number: String,
            unit: String,
        ) {
            self.number = number
            self.unit = unit
        }
    }

    /// Where the set stands in its exercise, "Set 2 of 3", or "Round 2 of 3" in a superset.
    public struct Place: Codable, Hashable, Sendable {
        /// "Set", or "Round" in a superset of more than one.
        public var word: String
        public var number: Int
        public var total: Int

        package init(
            word: String,
            number: Int,
            total: Int,
        ) {
            self.word = word
            self.number = number
            self.total = total
        }
    }

    /// What's next: "next", dimmer, before what it names, or with no label, "last set".
    public struct Next: Codable, Hashable, Sendable {
        public var label: String?
        public var text: String
        /// Under what it names, that exercise's numbers, "12 reps 10 lb/side": only resting
        /// before another exercise, where `text` is its name.
        public var detail: String?

        package init(
            label: String? = nil,
            text: String,
            detail: String? = nil,
        ) {
            self.label = label
            self.text = text
            self.detail = detail
        }

        /// What's next under the label "next".
        public static func named(_ text: String, detail: String? = nil) -> Self {
            .init(label: String(localized: "next"), text: text, detail: detail)
        }

        /// Read as one line, "next rest 2:30".
        public var whole: String {
            [label, text, detail].compactMap(\.self).joined(separator: " ")
        }
    }

    /// What to do next: the exercise's name, or "Finish workout" once every set is logged.
    public var line: String
    /// What the set asks for, the reps or time first; empty after the last set.
    public var figures: [Figure]
    /// The line's exercise's sets in order, each one bar, or a pair for a set done a side at a
    /// time.
    public var bars: [[Bar]]
    /// Under the bars, where the set stands; nil for an exercise of one set, where "Set 1 of 1"
    /// would say nothing. After the last set, the last one's, which reads as done.
    public var place: Place?
    /// The side a set done a side at a time works, "Left".
    public var side: String?
    /// What's next, small at the large row's end: during a set, what follows it, "next rest
    /// 2:30", "last set" on the workout's last, or in a superset the member done next in the
    /// same round, "next Pull-up"; resting, what the set named asks for, "next 10 reps 25 lb",
    /// "next 1:00". Nil for nothing, and after the last set.
    public var next: Next?
    /// Resting, what's next once the set named is up, which the card shows past the rest's end
    /// (its stale date) with the app asleep; nil otherwise.
    public var nextOnceUp: Next?
    /// When the workout's time stood at zero, as if there had been no pauses: its time counts up
    /// from here.
    public var timeStart: Date
    /// The workout's time while paused, which then holds.
    public var heldTime = 0.0
    /// The count that runs or holds large, if any.
    public var count: Count?
    /// A "Start in" running before a timed set, to the moment it reads 0:00; nil otherwise.
    public var startInEnd: Date?
    /// "Start in"'s seconds left while paused.
    public var heldStartIn: Double?
    /// Resting before a timed set, the set's count as it will run once the rest moves on, with
    /// no update from the app asleep: the card draws it from the rest's end (its stale date),
    /// reading its full length through any "Start in" before it. Nil otherwise, and while
    /// paused, when no date holds. The "Start in" itself isn't carried: drawn once, by a stale
    /// date the system reaches when it will, it would read 0:00 beside the set's count for good.
    public var nextCount: Count?
    /// During a timed set's running count, the activity once the count runs out and the set is
    /// logged, the rest after it, the next set, or "Finish workout", which the card shows past
    /// the count's end (its stale date) with the app asleep. At most one: an array, since a
    /// value can't hold its own type directly. Empty otherwise.
    public var whenCountEnds: [Self] = []
    /// The heart rate from the Watch, in whole beats a minute, while its reading is fresh; nil
    /// with none, and after the last set. Never in `whenCountEnds`, drawn with the app asleep,
    /// when the reading's age isn't known.
    public var heartRate: Int?
    /// Whether the Watch has sent this workout a reading, fresh or not. From then on the card
    /// keeps the line that holds only the heart rate, so its height stays as the number comes
    /// and goes; a workout with no Watch never has that line.
    public var hadHeartRate: Bool {
        get { heartRateLine != nil }
        set { heartRateLine = newValue ? .kept : nil }
    }

    /// Optional, so a card a build without it started still reads after an update mid-workout.
    private var heartRateLine: HeartRateLine?

    private enum HeartRateLine: String, Codable {
        case kept
    }

    public var isPaused = false
    public var isResting = false
    /// Resting before another exercise, a superset's next round included: the card is titled
    /// "Rest", a bar fills over the rest in place of the set bars, and what's next names
    /// the exercise with its numbers under it (`Next.detail`). The line, bars, and place are
    /// still the coming set's, which the card shows once the rest moves on.
    public var isRestBeforeExercise = false
    public var isFinishing = false

    /// The set to do, with nothing counting, paused, or finishing: those are set after.
    package init(
        line: String,
        figures: [Figure],
        bars: [[Bar]],
        place: Place?,
        side: String?,
        next: Next?,
        timeStart: Date,
    ) {
        self.line = line
        self.figures = figures
        self.bars = bars
        self.place = place
        self.side = side
        self.next = next
        self.timeStart = timeStart
    }
}

extension WorkoutActivityState {
    /// What the set asks for in a line, its numbers each with its unit, "10 reps 25 lb", "1:00".
    package var figuresText: String {
        Self.text(of: figures)
    }

    package static func text(of figures: [Figure]) -> String {
        figures
            .map { $0.unit.isEmpty ? $0.number : "\($0.number) \($0.unit)" }
            .joined(separator: " ")
    }
}
