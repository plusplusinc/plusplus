import Foundation

/// Whether `name` is one of `names`, the one rule for a name already taken, an exercise's or a
/// piece of equipment's: compared by letters and digits alone, ignoring case and diacritics, so
/// "pull up" is Pull-up and "Block" is not Blocks. A name with no letter or digit, such as "💪"
/// or "❤️", is compared whole, trimmed, with no variation selector, the invisible mark after many
/// emoji: the marks such a name keeps in the fold, as ❤️ and ☀️ both keep that selector, would
/// make different names the same.
func isName(_ name: String, among names: some Sequence<String>) -> Bool {
    guard let folded = letterFold(name) else {
        let whole = wholeName(name)
        return !whole.isEmpty && names.contains { wholeName($0) == whole }
    }
    return names.contains {
        letterFold($0)?
            .compare(folded, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// `name`'s letters and digits, the marks they carry with them, as Hindi and Arabic need; nil
/// when it has no letter or digit.
private func letterFold(_ name: String) -> String? {
    let folded = lettersAndDigits(name)
    return folded.unicodeScalars
        .contains { $0.properties.isAlphabetic || $0.properties.numericType != nil }
        ? folded : nil
}

private func wholeName(_ name: String) -> String {
    String(String.UnicodeScalarView(
        name.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars
            .filter { !$0.properties.isVariationSelector },
    ))
}

/// A name's letters and digits alone, as search and `isName(_:among:)` compare names; a typed
/// word's offer folds the same way (`FilterOffer`). No variation selector, as `isName` ignores
/// it: a search of ❤️ then matches what ❤ does, as one of 💪 does, so a name taken is never
/// hidden from the search that finds it taken.
func lettersAndDigits(_ text: String) -> String {
    let kept = text.unicodeScalars.filter {
        CharacterSet.alphanumerics.contains($0) && !$0.properties.isVariationSelector
    }
    return String(String.UnicodeScalarView(kept))
}

extension Sequence {
    /// The elements whose `name` contains the query, in order: how the searches of Equipment and
    /// the Workouts screen match. It ignores case, diacritics, and everything but letters and
    /// digits; a query with nothing left to match matches them all. Add exercise's finds more
    /// (`ExerciseSearch`).
    func matching(_ query: String, name: (Element) -> String) -> [Element] {
        let query = lettersAndDigits(query)
        guard !query.isEmpty else { return Array(self) }
        return filter { lettersAndDigits(name($0)).localizedStandardContains(query) }
    }
}
