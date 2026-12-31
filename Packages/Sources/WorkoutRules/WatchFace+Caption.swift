import Foundation

// The set page's caption: its runs, each in its color, and how much of it shows.

extension WatchFace {
    /// A stretch of the caption, in the color of the bar it names ("**1** of 3  **Left**":
    /// green while that set or side is up, purple once done), or gray (`bar` nil). A spoken-only
    /// run ("Set ") is heard by VoiceOver and not shown: beside the bars the bare numbers say
    /// enough, without them they say too little. Where the whole caption doesn't fit on one line,
    /// runs leave it in turn (`captionFits`); VoiceOver hears them always.
    public struct CaptionRun: Hashable, Sendable {
        /// When a run goes to keep the caption on one line, in the order they go.
        enum Leaving: Comparable {
            case first
            case second
            case never
        }

        public var text: String
        public var bar: Bar?
        public var isSpokenOnly: Bool
        /// The weight to have in hand for the coming set, white where the rest is gray.
        public var isWeight = false
        var leaving: Leaving
        /// The run as VoiceOver hears it, where it is not as it shows.
        var spoken: String

        init(
            _ text: String,
            _ bar: Bar? = nil,
            spokenOnly: Bool = false,
            leaving: Leaving = .never,
            spoken: String? = nil,
        ) {
            self.text = text
            self.bar = bar
            isSpokenOnly = spokenOnly
            self.leaving = leaving
            self.spoken = spoken ?? text
        }

        func leaving(_ leaving: Leaving) -> Self {
            var run = self
            run.leaving = leaving
            return run
        }

        /// Sets a side apart from its set by space, which VoiceOver hears as a comma. A caption
        /// that wraps (the 40 mm SE) breaks after it, the second line starting with the side.
        static let gap = Self(noBreakSpace + "\u{2002}", spoken: ", ")
    }

    /// The caption's runs that show, without those VoiceOver alone hears ("Set ").
    public var shownRuns: [CaptionRun] {
        captionRuns.filter { !$0.isSpokenOnly }
    }

    /// The ways the caption can show, the whole one first, each shorter than the one before; the
    /// page shows the first that fits on one line, else the last: "1 of 3, 3 × 8/side × 30 lb",
    /// "1 of 3, 30 lb", "30 lb". The weight is in each, since it is what the person has to fetch,
    /// and the bars over it say the place too.
    public var captionFits: [[CaptionRun]] {
        let shown = shownRuns
        return Set(shown.map(\.leaving)).sorted().map { step in
            shown.filter { $0.leaving >= step }
        }
    }

    /// Whether the caption has a weight to fetch: it keeps to one line, shrinking at a larger text
    /// size, since its shortest way, "102.5 lb/side", would break within it.
    public var fetchesWeight: Bool {
        captionRuns.contains(where: \.isWeight)
    }

    /// The caption as it reads: "2 of 3  Left".
    public var caption: String {
        Self.words(of: shownRuns)
    }

    /// The runs' words in one line, as they show.
    public static func words(of runs: [CaptionRun]) -> String {
        runs.map(\.text).joined()
    }

    /// The caption as VoiceOver hears it: "Set 2 of 3, Left".
    public var spokenCaption: String {
        captionRuns.map(\.spoken).joined()
    }
}
