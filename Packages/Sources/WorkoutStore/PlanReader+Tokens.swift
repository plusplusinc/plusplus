import Foundation

// A line of a plan as the few things that matter in one: numbers with what they count, the
// signs between them, and words.

/// A number and what it counts: "8–12 reps", "45 lb", "1:30", "5+".
struct Quantity: Equatable {
    enum Unit: Equatable {
        case none, sets, reps, seconds, percent
        case weight(WeightUnit)
        case distance(DistanceUnit)
        case yards
        /// "40s": seconds after an x, a pair of dumbbells after the reps.
        case plural
    }

    var value: Double
    /// The far end of a range.
    var through: Double?
    var unit = Unit.none
    /// "5+": as many as you can past it.
    var isOpen = false

    var whole: Int {
        Int(min(value, 100_000).rounded())
    }

    var wholeThrough: Int? {
        through.map { Int(min($0, 100_000).rounded()) }
    }
}

struct Token: Equatable {
    enum Kind: Equatable {
        case quantity(Quantity)
        /// An x, or "by".
        case by
        /// "@", "at", "with".
        case at
        case comma, slash, plus, open, close
        /// A colon, a spaced dash, a full stop, a column.
        case stop
        case perSide, each, rest
        /// "max", "to failure".
        case most
        /// "RPE 8", "2 RIR", "tempo 3010": kept as words.
        case effort
        case word
    }

    var kind: Kind
    var text: String

    var quantity: Quantity? {
        if case let .quantity(quantity) = kind { quantity } else { nil }
    }
}

/// Turns a line into tokens. Every number it can't place stays a plain one.
struct Tokenizer {
    private let characters: [Character]
    private var index = 0
    private var tokens: [Token] = []

    static func tokens(of line: String) -> [Token] {
        var tokenizer = Self(characters: Array(line))
        while tokenizer.index < tokenizer.characters.count {
            tokenizer.readNext()
        }
        return tokenizer.tokens
    }

    private init(characters: [Character]) {
        self.characters = characters
    }

    private mutating func readNext() {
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
    private func isClockSecond() -> Bool {
        let isAlone = index == 0 || characters[index - 1] == " "
        return isAlone && peek(1)?.isASCIIDigit == true && peek(2)?.isASCIIDigit == true
            && peek(3)?.isASCIIDigit != true
    }

    private func peek(_ offset: Int) -> Character? {
        characters.indices.contains(index + offset) ? characters[index + offset] : nil
    }

    private mutating func add(_ kind: Token.Kind, from start: Int) {
        tokens.append(Token(kind: kind, text: String(characters[start ..< index])))
    }

    // MARK: Signs

    private mutating func readSign(_ character: Character) {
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
    private mutating func readSide() -> Bool {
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

    private static let sides: Set<String> = [
        "side", "sides", "leg", "legs", "arm", "arms", "hand", "hands", "dumbbell", "db", "foot",
    ]

    // MARK: Words

    private mutating func readWord() {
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
        if word == "w", peek(0) == "/" {
            index += 1
            return add(.at, from: start)
        }
        add(kind(of: word), from: start)
    }

    /// "Barbell/kettlebell" is one word; "10/side" and "12 reps/set" aren't.
    private func isWordAfterSlash() -> Bool {
        let next = String(characters[(index + 1)...].prefix { $0.isLetter }).lowercased()
        return next.count > 1 && (next == "dumbbell" || !Self.sides.contains(next)) && next != "set"
            && tokens.last?.quantity == nil
    }

    private func startsMost(at index: Int) -> Bool {
        let rest = String(characters[min(index, characters.count)...].prefix(7)).lowercased()
        return rest.hasPrefix("amrap") || rest.hasPrefix("max") || rest.hasPrefix("failure")
    }

    private mutating func kind(of word: String) -> Token.Kind {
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
    private mutating func readFailure() -> Bool {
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
    private mutating func readEffort() {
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

    // MARK: Numbers

    private mutating func readNumber() {
        let start = index
        if readTempo() {
            return add(.effort, from: start)
        }
        if let seconds = readClock() {
            let through = readRangeEnd { $0.readClock() }
            return add(
                .quantity(Quantity(value: seconds, through: through, unit: .seconds)),
                from: start,
            )
        }
        var quantity = Quantity(value: readValue())
        if !isChain() {
            quantity.through = readRangeEnd { $0.readValue() }
        }
        if peek(0) == "+" {
            quantity.isOpen = true
            index += 1
        }
        readUnit(into: &quantity)
        if quantity.unit == .seconds, let more = readSecondsAfterMinutes(quantity) {
            quantity.value += more
        }
        if isEffort(quantity) {
            return add(.effort, from: start)
        }
        add(.quantity(quantity), from: start)
    }

    /// Digits, with a point, or the comma some write for one where a unit follows: "82,5 kg".
    private mutating func readValue() -> Double {
        var digits = readDigits()
        let next = peek(1)
        if peek(0) == ".", next?.isASCIIDigit == true {
            index += 1
            digits += "." + readDigits()
        } else if peek(0) == ",", next?.isASCIIDigit == true {
            let mark = index
            index += 1
            let after = readDigits()
            var unit = Quantity(value: 0)
            let end = index
            readUnit(into: &unit)
            index = end
            switch (unit.unit, after.count) {
            case (.weight, 1 ... 2), (.distance, 1 ... 2): digits += "." + after
            case (.distance, 3): digits += after
            default: index = mark
            }
        }
        return Double(digits) ?? 0
    }

    private mutating func readDigits() -> String {
        let start = index
        while peek(0)?.isASCIIDigit == true {
            index += 1
        }
        return String(characters[start ..< index])
    }

    /// "1:30", or "1:05:00".
    private mutating func readClock() -> Double? {
        let start = index
        var parts = [readDigits()]
        while parts.count < 3, peek(0) == ":", peek(1)?.isASCIIDigit == true,
              peek(2)?.isASCIIDigit == true, peek(3)?.isASCIIDigit != true
        {
            index += 1
            parts.append(readDigits())
        }
        guard parts.count > 1 else {
            index = start
            return nil
        }
        return parts.reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }

    /// "@ 3-1-1-0", or "3010" after the reps.
    private mutating func readTempo() -> Bool {
        let start = index
        var digits = 0
        var end = index
        while end < characters.count, characters[end].isASCIIDigit || characters[end] == "x"
            || characters[end] == "X"
        {
            digits += 1
            end += 1
            guard end < characters.count, characters[end] == "-" else { break }
            end += 1
        }
        let isDashed = tokens.last?.kind == .at && digits >= 3 && end - start == digits * 2 - 1
        guard isDashed, characters[end - 1] != "-",
              end == characters.count || !characters[end].isLetter
        else { return false }
        index = end
        return true
    }

    /// Whether the number starts "5-3-1", a set each, rather than a range.
    private func isChain() -> Bool {
        var end = index
        var links = 0
        while end + 1 < characters.count, characters[end] == "-", characters[end + 1].isASCIIDigit {
            links += 1
            end += 1
            while end < characters.count, characters[end].isASCIIDigit {
                end += 1
            }
        }
        let isAfterChain = tokens.last == Token(kind: .slash, text: "-")
        return links > 1 || links == 1 && isAfterChain
    }

    /// The end of a range: "-12", " to 12".
    private mutating func readRangeEnd(_ read: (inout Self) -> Double?) -> Double? {
        let start = index
        if isChain() {
            return nil
        }
        // "30s-45s" and "1 min - 2 min" repeat the unit.
        skipSpaces()
        if peek(0) == "-" {
            index += 1
        } else if peek(0) == "t", peek(1) == "o", peek(2) == " " {
            index += 2
        } else {
            index = start
            return nil
        }
        skipSpaces()
        guard peek(0)?.isASCIIDigit == true, let end = read(&self) else {
            index = start
            return nil
        }
        return end
    }

    private mutating func skipSpaces() {
        while peek(0) == " " {
            index += 1
        }
    }

    /// The unit after a number, attached or one word on.
    private mutating func readUnit(into quantity: inout Quantity) {
        let start = index
        let isAttached = peek(0) != " "
        skipSpaces()
        let sign = index
        switch peek(0) {
        case "%": index += 1
            quantity.unit = .percent
            return
        case "#": index += 1
            quantity.unit = .weight(.pounds)
            return
        case "\"" where isAttached: index += 1
            quantity.unit = .seconds
            return
        case "'" where isAttached:
            index += peek(1) == "'" ? 2 : 1
            quantity.unit = .seconds
            quantity.scale(by: peek(-2) == "'" ? 1 : 60)
            return
        default: break
        }
        while peek(0)?.isLetter == true {
            index += 1
        }
        let word = String(characters[sign ..< index]).lowercased()
        guard quantity.setUnit(word, isAttached: isAttached) else {
            index = start
            return
        }
        if peek(0) == ".", word.count < 5 {
            index += 1
        }
        if quantity.unit == .sets || quantity.unit == .reps {
            readOf()
        }
    }

    /// "3 sets of", "10 reps of": the "of" says nothing.
    private mutating func readOf() {
        let start = index
        skipSpaces()
        guard peek(0) == "o", peek(1) == "f", peek(2) == " " else {
            index = start
            return
        }
        index += 2
    }

    /// "1 min 30 sec".
    private mutating func readSecondsAfterMinutes(_ quantity: Quantity) -> Double? {
        guard quantity.value >= 60, quantity.through == nil else { return nil }
        let start = index
        skipSpaces()
        guard peek(0)?.isASCIIDigit == true else {
            index = start
            return nil
        }
        var more = Quantity(value: Double(readDigits()) ?? 0)
        readUnit(into: &more)
        guard more.unit == .seconds || more.unit == .plural, more.value < 60 else {
            index = start
            return nil
        }
        return more.value
    }

    /// "2 RIR", "85% of 1RM".
    private mutating func isEffort(_ quantity: Quantity) -> Bool {
        let start = index
        skipSpaces()
        let word = String(characters[index...].prefix(15)).lowercased()
        if quantity.unit == .none || quantity.unit == .reps {
            for phrase in ["reps in reserve", "in reserve", "rir"] where word.hasPrefix(phrase) {
                index += phrase.count
                return true
            }
        }
        for unit in ["calories", "cals", "cal"] where quantity.unit == .none && word.hasPrefix(unit) {
            index += unit.count
            return true
        }
        index = start
        return false
    }
}

extension Quantity {
    fileprivate mutating func scale(by factor: Double) {
        value *= factor
        through = through.map { $0 * factor }
    }

    /// Takes `word` as the unit, if it is one. A bare "m" is minutes up to 24 and meters from 25:
    /// nobody runs 5 m or planks for 400 minutes.
    fileprivate mutating func setUnit(_ word: String, isAttached: Bool) -> Bool {
        switch word {
        case "set", "sets", "round", "rounds", "times", "trips": unit = .sets
        case "rep", "reps", "repetitions", "repititions": unit = .reps
        case "s" where isAttached: unit = .plural
        case "s", "sec", "secs", "second", "seconds": unit = .seconds
        case "min", "mins", "minute", "minutes": setMinutes(60)
        case "h", "hr", "hrs", "hour", "hours": setMinutes(3600)
        case "m" where value < 25: setMinutes(60)
        case "m", "meter", "meters", "metre", "metres", "mtr": unit = .distance(.meters)
        case "k" where isAttached: unit = .distance(.kilometers)
        case "km", "kms", "kilometer", "kilometers", "kilometre", "kilometres":
            unit = .distance(.kilometers)
        case "mi", "mile", "miles": unit = .distance(.miles)
        case "yd", "yds", "yard", "yards": unit = .yards
        case "ft", "feet":
            scale(by: 1 / 3)
            unit = .yards
        case "lb", "lbs", "pound", "pounds": unit = .weight(.pounds)
        case "kg", "kgs", "kilo", "kilos", "kilogram", "kilograms": unit = .weight(.kilograms)
        default: return false
        }
        return true
    }

    private mutating func setMinutes(_ seconds: Double) {
        scale(by: seconds)
        unit = .seconds
    }
}

extension Character {
    var isASCIIDigit: Bool {
        isASCII && isNumber
    }
}
