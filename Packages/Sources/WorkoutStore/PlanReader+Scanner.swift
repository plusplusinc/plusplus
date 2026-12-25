import Foundation

/// Walks a line's tokens, taking what it knows and leaving the words.
struct LineScanner {
    var reading = LineReading()
    var tokens: [Token]
    var index = 0
    /// Runs of words, each with whether a number or a sign ended the one before it.
    var runs: [String] = [""]

    init(_ line: String) {
        tokens = Tokenizer.tokens(of: line)
        reading.saysReps = tokens.contains { $0.quantity?.unit == .reps }
    }

    subscript(offset: Int) -> Token? {
        let at = index + offset
        return tokens.indices.contains(at) ? tokens[at] : nil
    }

    func quantity(_ offset: Int) -> Quantity? {
        self[offset]?.quantity
    }

    mutating func scan() {
        while index < tokens.count {
            if !takeRest(), !takeSets(), !takeAmount() {
                takeOther()
            }
        }
        settle()
    }

    mutating func take(_ count: Int) {
        index += count
        endRun()
    }

    mutating func endRun() {
        if runs.last?.isEmpty == false {
            runs.append("")
        }
    }

    // MARK: Rest

    /// "rest 90 sec", "90 s rest", "no rest", "rest: 2-3 min between sets".
    mutating func takeRest() -> Bool {
        if self[0]?.kind == .rest {
            let skipped = self[1]?.kind == .stop || ["for", "period", "time", "about"]
                .contains(self[1]?.text.lowercased() ?? "") ? 2 : 1
            if let quantity = quantity(skipped), let seconds = quantity.restSeconds {
                setRest(seconds, quantity)
                take(skipped + 1)
                skipBetween()
                return true
            }
            return false
        }
        if self[0]?.text.lowercased() == "no", self[1]?.kind == .rest {
            reading.rest = 0
            take(2)
            return true
        }
        if isRestAfterSlash(), let quantity = quantity(0) {
            setRest(quantity.whole, quantity)
            take(1)
            return true
        }
        if let quantity = quantity(0), quantity.unit == .seconds || quantity.unit == .plural,
           self[1]?.kind == .rest || self[1]?.text.lowercased() == "of" && self[2]?.kind == .rest,
           let seconds = quantity.restSeconds
        {
            setRest(seconds, quantity)
            take(self[1]?.kind == .rest ? 2 : 3)
            skipBetween()
            return true
        }
        return false
    }

    /// "3x8 @8 / 60s": a time after the reps and a slash.
    func isRestAfterSlash() -> Bool {
        guard let quantity = quantity(0), quantity.unit == .seconds || quantity.unit == .plural,
              quantity.value >= 30, index > 0, tokens[index - 1].kind == .slash,
              self[1] == nil || self[1]?.kind == .slash
        else { return false }
        return reading.rest == nil && reading.sets != nil && !reading.amounts.isEmpty
            && reading.weights.isEmpty
    }

    mutating func setRest(_ seconds: Int, _ quantity: Quantity) {
        reading.rest = seconds
        if quantity.through != nil {
            // The low end, like a range of reps; its words say what it was.
            reading.words.append("rest \(self[quantityOffset]?.text ?? "")")
        }
    }

    var quantityOffset: Int {
        (0 ... 2).first { quantity($0) != nil } ?? 0
    }

    /// "between sets", "after each round".
    mutating func skipBetween() {
        let openers: Set = ["between", "after", "in", "in-between"]
        guard let word = self[0]?.text.lowercased(), openers.contains(word) else { return }
        while let token = self[0], token.quantity == nil,
              ![.stop, .comma, .close, .open].contains(token.kind)
        {
            index += 1
        }
    }

    // MARK: Everything else

    mutating func takeOther() {
        guard let token = self[0] else { return }
        switch token.kind {
        case .perSide:
            reading.isPerSide = true
            take(1)
        case .each where reading.hasNumbers:
            reading.isPerSide = true
            take(1)
        case .most:
            if reading.amounts.isEmpty { reading.amounts = [.most] }
            reading.words.append(token.text)
            take(1)
        case .effort:
            endRun()
            reading.words.append(token.text)
            take(1)
        case .word, .rest, .each:
            let separator = runs.last?.isEmpty == false ? " " : ""
            runs[runs.count - 1] += separator + token.text
            index += 1
        case .quantity, .by, .at, .comma, .slash, .plus, .open, .close, .stop:
            // A sign ends a run of words only where a number or another run could follow.
            take(1)
        }
    }

    mutating func settle() {
        var found = runs.map { $0.trimmingFillers() }.filter { $0.contains(where: \.isLetter) }
        if !found.isEmpty {
            reading.name = found.removeFirst()
        }
        // The words beside the name say more of what it is than an "RPE 8" does.
        reading.words = found + reading.words
    }
}
