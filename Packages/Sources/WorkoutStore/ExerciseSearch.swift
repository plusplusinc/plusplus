import Foundation

/// What someone typed to find an exercise, and whether a name answers it.
///
/// A name answers when it contains all of the typed text, folded as every search folds
/// (`lettersAndDigits`), or when each typed word starts a word of the name, in any order: "press
/// bench" finds Barbell bench press. Words count as typed or joined, as "pullup" is. A plural
/// finds the singular ("rows", "lunges"), but only as a whole word, so "rows" is not
/// Rowing.
struct ExerciseSearch {
    /// The typed text's letters and digits.
    private let typed: String
    private let words: [TypedWord]

    init(_ query: String) {
        typed = lettersAndDigits(query)
        words = Self.words(in: query).map(TypedWord.init)
    }

    /// Whether nothing was typed that a name could contain, so every exercise matches.
    var isBlank: Bool {
        typed.isEmpty
    }

    /// Whether `exercise`'s name answers, or one of its other names does by its words.
    func finds(_ exercise: Exercise) -> Bool {
        lettersAndDigits(exercise.name).localizedStandardContains(typed)
            || findsWords(in: exercise.name)
            || exercise.otherNames.contains(where: findsWords(in:))
    }

    private func findsWords(in name: String) -> Bool {
        guard !words.isEmpty else { return false }
        let name = NameWords(Self.words(in: name))
        return words.allSatisfy { $0.isFound(in: name) }
    }

    /// `text`'s words, folded: a space or a mark ends one, but an apostrophe, so "farmer's" is one
    /// word.
    private static func words(in text: String) -> [String] {
        text.split { character in
            character.isWhitespace
                || (character.isPunctuation && !["'", "\u{2019}"].contains(character))
        }
        .map(FilterOffer.folded)
        .filter { !$0.isEmpty }
    }

    /// A typed word, and what it is the plural of, if it could be one.
    private struct TypedWord {
        let word: String
        let singulars: [String]

        init(_ word: String) {
            self.word = word
            singulars = ["s", "es"]
                .filter { word.hasSuffix($0) && !word.hasSuffix("ss") }
                .map { String(word.dropLast($0.count)) }
                .filter { !$0.isEmpty }
        }

        func isFound(in name: NameWords) -> Bool {
            name.fromEachWord.contains { $0.hasPrefix(word) }
                || singulars.contains(where: name.runs.contains)
        }
    }

    /// A name's words, joined as someone might type them together.
    private struct NameWords {
        /// The name from each of its words on: "bench press" and "press".
        let fromEachWord: [String]
        /// Every run of whole words: "bench", "bench press", and "press".
        let runs: Set<String>

        init(_ words: [String]) {
            fromEachWord = words.indices.map { words[$0...].joined() }
            runs = Set(words.indices.flatMap { start in
                (start ..< words.endIndex).map { words[start ... $0].joined() }
            })
        }
    }
}
