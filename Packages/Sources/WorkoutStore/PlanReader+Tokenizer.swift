import Foundation

/// Turns a line into tokens. Every number it can't place stays a plain one.
struct Tokenizer {
    let characters: [Character]
    var index = 0
    var tokens: [Token] = []

    static func tokens(of line: String) -> [Token] {
        var tokenizer = Self(characters: Array(line))
        while tokenizer.index < tokenizer.characters.count {
            tokenizer.readNext()
        }
        return tokenizer.tokens
    }

    mutating func readNext() {
        let character = characters[index]
        if character.isWhitespace {
            index += 1
        } else if character.isASCIIDigit || character == "." && peek(1)?.isASCIIDigit == true
            || character == ":" && isClockSecond()
        {
            readNumber()
        } else if character.isLetter {
            readWord()
        } else {
            readSign(character)
        }
    }

    /// ":45", with no minutes.
    func isClockSecond() -> Bool {
        let isAlone = index == 0 || characters[index - 1] == " "
        return isAlone && peek(1)?.isASCIIDigit == true && peek(2)?.isASCIIDigit == true
            && peek(3)?.isASCIIDigit != true
    }

    func peek(_ offset: Int) -> Character? {
        characters.indices.contains(index + offset) ? characters[index + offset] : nil
    }

    mutating func add(_ kind: Token.Kind, from start: Int) {
        tokens.append(Token(kind: kind, text: String(characters[start ..< index])))
    }

    // MARK: Signs

    mutating func readSign(_ character: Character) {
        let start = index
        index += 1
        switch character {
        case "×", "✕", "*": add(.by, from: start)
        case "@": add(.at, from: start)
        case ",", ";", "&": add(.comma, from: start)
        case "/": add(readSide() ? .perSide : .slash, from: start)
        case "+": add(.plus, from: start)
        case "-" where start > 0 && characters[start - 1].isASCIIDigit
            && peek(0)?.isASCIIDigit == true:
            add(.slash, from: start)
        case "(", "[": add(.open, from: start)
        case ")", "]": add(.close, from: start)
        case "-", "|", ":", "=", "•", "→", "!", ".": add(.stop, from: start)
        default: break
        }
    }

    /// "side", "leg", "arm", or "hand" next, taken with the word before it.
    mutating func readSide() -> Bool {
        var end = index
        while end < characters.count, characters[end] == " " {
            end += 1
        }
        let start = end
        while end < characters.count, characters[end].isLetter {
            end += 1
        }
        let word = String(characters[start ..< end]).lowercased()
        guard Self.sides.contains(word) else { return false }
        index = end
        return true
    }

    static let sides: Set<String> = [
        "side", "sides", "leg", "legs", "arm", "arms", "hand", "hands", "dumbbell", "db", "foot",
    ]

    // MARK: Words

    mutating func readWord() {
        let start = index
        // "x5", "xAMRAP": the x stands alone.
        if characters[index] == "x" || characters[index] == "X",
           peek(1).map({ $0.isASCIIDigit || !$0.isLetter }) ?? true || startsMost(at: index + 1)
        {
            index += 1
            return add(.by, from: start)
        }
        while let character = peek(0), character.isLetter || character.isASCIIDigit
            || ["'", "-"].contains(character) && peek(1)?.isLetter == true
            || character == "/" && index - start > 1 && isWordAfterSlash()
        {
            index += 1
        }
        let word = String(characters[start ..< index]).lowercased()
        if word == "figure", peek(0) == " ", peek(1) == "8" {
            index += 2
            return add(.word, from: start)
        }
        if word == "w", peek(0) == "/" {
            index += 1
            return add(.at, from: start)
        }
        add(kind(of: word), from: start)
    }

    /// "Barbell/kettlebell" is one word; "10/side" and "12 reps/set" aren't.
    func isWordAfterSlash() -> Bool {
        let next = String(characters[(index + 1)...].prefix { $0.isLetter }).lowercased()
        return next.count > 1 && (next == "dumbbell" || !Self.sides.contains(next)) && next != "set"
            && tokens.last?.quantity == nil
    }

    func startsMost(at index: Int) -> Bool {
        let rest = String(characters[min(index, characters.count)...].prefix(7)).lowercased()
        return rest.hasPrefix("amrap") || rest.hasPrefix("max") || rest.hasPrefix("failure")
    }

    mutating func kind(of word: String) -> Token.Kind {
        switch word {
        case "by": return .by
        case "at", "with", "using": return .at
        case "rest", "resting": return .rest
        case "per", "every": return readSide() ? .perSide : .word
        case "each", "ea": return readSide() ? .perSide : .each
        case "to", "until": return readFailure() ? .most : .word
        // "10 a side", not "calf press on leg press".
        case "a", "on": return tokens.last?.quantity != nil && readSide() ? .perSide : .word
        case "max", "amrap", "failure", "fail": return .most
        case "rpe", "rir", "tempo":
            readEffort()
            return .effort
        default: return .word
        }
    }

    /// "failure", after "to".
    mutating func readFailure() -> Bool {
        let start = index
        skipSpaces()
        for word in ["technical failure", "failure", "max"]
            where String(characters[index...].prefix(word.count)).lowercased() == word
        {
            index += word.count
            return true
        }
        index = start
        return false
    }

    /// The numbers after "RPE" or "tempo": "8", "7.5-8", "3-1-1-0", "30X1".
    mutating func readEffort() {
        var end = index
        while end < characters.count, [" ", ":", "@", "~"].contains(characters[end]) {
            end += 1
        }
        guard end < characters.count, characters[end].isASCIIDigit else { return }
        while end < characters.count, characters[end].isASCIIDigit
            || ["-", ".", "/", "x", "X"].contains(characters[end])
        {
            end += 1
        }
        while end > index, [".", "-", "/"].contains(characters[end - 1]) {
            end -= 1
        }
        index = end
    }
}
