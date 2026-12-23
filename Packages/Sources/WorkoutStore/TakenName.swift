import Foundation

/// Whether `name` is one of `names`, the one rule for a name already taken, an exercise's or a
/// piece of equipment's: compared by letters and digits alone, ignoring case and diacritics, so
/// "pull up" is Pull-up and "Block" is not Blocks. A name with no letters or digits, such as
/// "💪", folds to nothing, so it is compared whole, trimmed.
func isName(_ name: String, among names: some Sequence<String>) -> Bool {
    let folded = lettersAndDigits(name)
    guard !folded.isEmpty else {
        let whole = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !whole.isEmpty && names.contains(whole)
    }
    return names.contains {
        lettersAndDigits($0)
            .compare(folded, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// A name's letters and digits alone, as search and `isName(_:among:)` compare names; a typed
/// word's offer folds the same way (`FilterOffer`). The marks letters carry stay, as Hindi and
/// Arabic need them, but not a variation selector: the invisible mark after many emoji, such
/// as ❤️ and ☀️, would leave two names of emoji alone folded to the same mark.
func lettersAndDigits(_ text: String) -> String {
    let kept = text.unicodeScalars.filter {
        CharacterSet.alphanumerics.contains($0) && !$0.properties.isVariationSelector
    }
    return String(String.UnicodeScalarView(kept))
}
