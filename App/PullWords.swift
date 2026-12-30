import DesignSystem
import SwiftUI

/// The words past the end of Routine's page (`PastEndNote`): a new pick, at random and never the
/// last one again, each time a finger's pull past that end starts, there only while the page is
/// pulled past it, so they never draw under a card as it grows.
struct PullWords {
    private(set) var shown: String?
    private var last: String?
    /// Whether a finger is on the page (`ScrollPhase.interacting`).
    var isTouched = false

    /// A finger's pull past the page's end that starts, `isPulled`, picks one of `words`; the page
    /// back at its end drops it.
    mutating func pull(isPulled: Bool, among words: [String]) {
        guard isPulled else {
            shown = nil
            return
        }
        guard shown == nil, isTouched else { return }
        var generator = SystemRandomNumberGenerator()
        shown = PastEndNote.pick(among: words, after: last, using: &generator)
        last = shown
    }

    /// What there is to say, one more with Shuffle on.
    static func words(isShuffled: Bool) -> [String] {
        [
            "and so on and so forth",
            "++",
            "onwards and upwards",
            "keep at it",
            "once more into the fray",
            "\u{1F4C8}",
        ] + (isShuffled ? ["I don't know. Let's find out."] : [])
    }
}
