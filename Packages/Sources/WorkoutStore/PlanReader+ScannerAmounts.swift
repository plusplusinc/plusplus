import Foundation

// Amounts and weights with no count of sets before them.

extension LineScanner {
    /// Bare numbers in a row, "12, 10, 8" or "5/3/1", or the last with a unit for all.
    func listAhead() -> [Quantity] {
        guard let first = quantity(0), first.amount != nil, first.unit != .sets else { return [] }
        var list = [first]
        var offset = 1
        while let sign = self[offset]?.kind, sign == .comma || sign == .slash,
              let next = quantity(offset + 1), next.amount != nil,
              // "30 sec, 15 sec rest" is one time and a rest.
              ![.by, .rest].contains(self[offset + 2]?.kind ?? .word)
        {
            list.append(next)
            offset += 2
        }
        if let last = list.last, last.unit != .none {
            list = list.map { $0.unit == .none ? $0.with(last.unit) : $0 }
        }
        return list
    }

    /// An amount with no count before it: "10 reps", "5 @ 185", "12, 10, 8", "1 min", "3 miles".
    mutating func takeAmount() -> Bool {
        guard let first = quantity(0) else { return false }
        switch first.unit {
        case .percent:
            reading.words.append("\(first.text)%")
            take(1)
            return true
        case let .weight(unit):
            reading.unit = unit
            takeWeights()
            return true
        case .none, .reps, .seconds, .distance, .yards, .plural, .sets: break
        }
        if self[1]?.kind == .at, let second = quantity(2), takeLoad(first, second) {
            return true
        }
        let list = listAhead()
        let isList = list.count > 1 && (list.count > 2 || list[0].unit != .none)
        if !reading.hasScheme || reading.amounts.isEmpty, isList {
            reading.amounts = list.compactMap(\.amount)
            take(list.count * 2 - 1)
            return true
        }
        if first.unit == .none {
            takeBare(first)
            return true
        }
        if first.unit == .plural, reading.hasScheme || isBeforeScheme() {
            reading.weights = [first.value]
            reading.isEach = true
            take(1)
            return true
        }
        guard reading.amounts.isEmpty, let amount = first.amount else {
            reading.words.append(self[0]?.text ?? "")
            take(1)
            return true
        }
        reading.amounts = [amount]
        take(1)
        takeCountAfter()
        return true
    }

    /// Whether "3x10" is still to come, so "50s" before it is a pair's weight.
    func isBeforeScheme() -> Bool {
        tokens.indices.dropFirst(index + 2).dropLast().contains {
            tokens[$0].kind == .by && tokens[$0 - 1].quantity != nil
                && tokens[$0 + 1].quantity != nil
        }
    }

    /// "10 reps x 3 sets", "500 m x 4", "1 minute, 3 times".
    mutating func takeCountAfter() {
        guard reading.sets == nil else { return }
        let skipped = separators(after: 0)
        guard let count = quantity(skipped) else { return }
        let isBy = skipped == 1 && self[0]?.kind == .by && count.unit == .none
        guard count.unit == .sets || isBy, quantity(skipped + 1) == nil else { return }
        setCount(count)
        take(skipped + 1)
    }

    /// Reps at a weight, or at a share of a best: "5 @ 185, 5 @ 205", "5 @ 65%".
    mutating func takeLoad(_ reps: Quantity, _ load: Quantity) -> Bool {
        guard reps.unit == .none || reps.unit == .reps, !reading.hasScheme || reading.isSetBySet
        else { return false }
        switch load.unit {
        case .percent:
            reading.amounts.append(.reps(reps.whole, through: reps.wholeThrough))
            reading.isSetBySet = true
            reading.words.append("\(load.text)%" + (reps.isOpen ? ", as many as you can" : ""))
        case .none, .weight, .plural:
            // One pair alone is every set's weight, or a set count that comes later.
            let comma = self[3]?.kind == .comma || self[3]?.kind == .slash
            let isPair = comma && quantity(4) != nil && self[5]?.kind == .at
            guard isPair || reading.isSetBySet || load.unit != .none || reps.unit == .reps
            else { return false }
            if case let .weight(unit) = load.unit { reading.unit = unit }
            if load.unit == .plural { reading.isEach = true }
            reading.appendSet(.reps(reps.whole, through: reps.wholeThrough), load.value, count: 1)
        default: return false
        }
        take(3)
        return true
    }

    /// A weight, or one for each set, and whether it is each hand's.
    mutating func takeWeights() {
        let list = weightList()
        if reading.weights.isEmpty {
            reading.weights = list.map(\.value)
        } else {
            reading.words.append(self[0]?.text ?? "")
        }
        take(list.count * 2 - 1)
        let after = self[0]?.text.lowercased() ?? ""
        if self[0]?.kind == .perSide || self[0]?.kind == .each {
            reading.isEach = true
            take(1)
        } else if ["dumbbells", "dbs", "dumbbell"].contains(after) {
            reading.isEach = after != "dumbbell"
            take(1)
        }
    }

    func weightList() -> [Quantity] {
        guard let first = quantity(0) else { return [] }
        var list = [first]
        var offset = 1
        while let sign = self[offset]?.kind, sign == .comma || sign == .slash,
              let next = quantity(offset + 1), next.isLoadable,
              ![.by, .at].contains(self[offset + 2]?.kind ?? .word)
        {
            list.append(next)
            offset += 2
        }
        return list
    }

    /// A number with nothing to say what it is: a weight after "at" or after the reps, the reps
    /// before the name, else kept to be settled once the exercise is known.
    mutating func takeBare(_ number: Quantity) {
        let isAfterAt = index > 0 && tokens[index - 1].kind == .at
        let hasWords = runs.contains { !$0.isEmpty }
        if isAfterAt || reading.hasScheme && !reading.amounts.isEmpty && reading.weights.isEmpty
            && number.value >= 15
        {
            if isAfterAt, number.value <= 10, reading.hasScheme {
                reading.words.append("RPE \(number.text)")
                take(1)
            } else {
                if case let .weight(unit)? = weightList().last?.unit { reading.unit = unit }
                if !isAfterAt { reading.loose = number.value }
                takeWeights()
            }
            return
        }
        if index > 0, tokens[index - 1].kind == .by, reading.amounts.isEmpty {
            reading.amounts = [.reps(number.whole, through: number.wholeThrough)]
        } else if !hasWords, !reading.hasScheme, reading.leading == nil {
            reading.leading = number.whole
        } else if reading.loose == nil {
            reading.loose = number.value
        } else {
            reading.words.append(self[0]?.text ?? "")
        }
        take(1)
    }
}

extension Quantity {
    var text: String {
        let number = value == value.rounded() ? "\(whole)" : "\(value)"
        return number + (wholeThrough.map { "–\($0)" } ?? "")
    }

    /// Whether it could be a weight in a list of them.
    var isLoadable: Bool {
        if case .weight = unit { true } else { unit == .none }
    }

    func with(_ unit: Unit) -> Self {
        var other = self
        other.unit = unit
        return other
    }

    /// The amount it is of a set; nil for a weight, a percentage, or a count of sets.
    var amount: Amount? {
        switch unit {
        case .none, .reps: whole > 0 ? .reps(whole, through: wholeThrough) : nil
        case .seconds, .plural: .time(seconds: whole, through: wholeThrough)
        case let .distance(unit): .distance(Distance(value, unit))
        case .yards: .distance(Distance((value * 0.9144).rounded(), .meters))
        case .sets, .percent, .weight: nil
        }
    }

    /// A rest's seconds: a bare number is minutes up to 10, else seconds.
    var restSeconds: Int? {
        switch unit {
        case .seconds, .plural: whole
        case .none: value <= 10 ? Int(value * 60) : whole
        default: nil
        }
    }
}

extension String {
    /// Without the small words left at either end once the numbers are taken.
    func trimmingFillers() -> String {
        let fillers: Set = [
            "x", "for", "of", "to", "is", "and", "the", "then", "do", "about", "up", "sets", "set",
            "reps", "rep", "weight", "load", "time", "duration", "distance", "lbs", "bw", "total",
            "do:", "or", "-",
        ]
        var words = split(separator: " ")[...]
        while let first = words.first, fillers.contains(first.lowercased()) {
            words = words.dropFirst()
        }
        while let last = words.last, words.count > 1, last.lowercased() != "up",
              fillers.contains(last.lowercased())
        {
            words = words.dropLast()
        }
        return words.joined(separator: " ")
    }
}
