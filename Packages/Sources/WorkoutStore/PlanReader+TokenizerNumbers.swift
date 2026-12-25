import Foundation

// A number, its range, and its unit.

extension Tokenizer {
    mutating func readNumber() {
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
    mutating func readValue() -> Double {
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

    mutating func readDigits() -> String {
        let start = index
        while peek(0)?.isASCIIDigit == true {
            index += 1
        }
        return String(characters[start ..< index])
    }

    /// "1:30", or "1:05:00".
    mutating func readClock() -> Double? {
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
    mutating func readTempo() -> Bool {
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
    func isChain() -> Bool {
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
    mutating func readRangeEnd(_ read: (inout Self) -> Double?) -> Double? {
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

    mutating func skipSpaces() {
        while peek(0) == " " {
            index += 1
        }
    }

    /// The unit after a number, attached or one word on.
    mutating func readUnit(into quantity: inout Quantity) {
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
    mutating func readOf() {
        let start = index
        skipSpaces()
        guard peek(0) == "o", peek(1) == "f", peek(2) == " " else {
            index = start
            return
        }
        index += 2
    }

    /// "1 min 30 sec".
    mutating func readSecondsAfterMinutes(_ quantity: Quantity) -> Double? {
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
    mutating func isEffort(_ quantity: Quantity) -> Bool {
        let start = index
        skipSpaces()
        let word = String(characters[index...].prefix(15)).lowercased()
        if quantity.unit == .none || quantity.unit == .reps {
            for phrase in ["reps in reserve", "in reserve", "rir"] where word.hasPrefix(phrase) {
                index += phrase.count
                return true
            }
        }
        for unit in ["calories", "cals", "cal"]
            where quantity.unit == .none && word.hasPrefix(unit)
        {
            index += unit.count
            return true
        }
        index = start
        return false
    }
}
