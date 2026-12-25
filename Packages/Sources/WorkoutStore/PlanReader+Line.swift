import Foundation

/// How much one set is, as written.
enum Amount: Equatable {
    case reps(Int, through: Int? = nil)
    case time(seconds: Int, through: Int? = nil)
    case distance(Distance)
    /// As many as you can.
    case most
}

/// What one line says, before anything is known about its exercise.
struct LineReading: Equatable {
    var name = ""
    var sets: Int?
    var setsThrough: Int?
    /// One for every set, or one each.
    var amounts: [Amount] = []
    /// One for every set, or one each.
    var weights: [Double] = []
    var unit: WeightUnit?
    /// Said to be in each hand, or on each side.
    var isEach = false
    /// A bare number that may be a weight, or reps.
    var loose: Double?
    /// A bare number before the name: "10 push-ups".
    var leading: Int?
    var isPerSide = false
    /// "Reps" was written, so they aren't seconds.
    var saysReps = false
    var rest: Int?
    /// "12 x 3", where the first is too many to be sets.
    var isTurned = false
    /// Everything with no place above, in the order it came.
    var words: [String] = []
    /// Set by set, as a log is: each such line under a name is one more set.
    var isSetBySet = false

    var hasNumbers: Bool {
        sets != nil || !amounts.isEmpty || !weights.isEmpty || loose != nil || leading != nil
    }

    var hasScheme: Bool {
        sets != nil || !amounts.isEmpty
    }

    init(_ line: String) {
        var scanner = LineScanner(line)
        scanner.scan()
        self = scanner.reading
    }

    init() {}
}

/// Walks a line's tokens, taking what it knows and leaving the words.
private struct LineScanner {
    var reading = LineReading()
    private var tokens: [Token]
    private var index = 0
    /// Runs of words, each with whether a number or a sign ended the one before it.
    private var runs: [String] = [""]

    init(_ line: String) {
        tokens = Tokenizer.tokens(of: line)
        reading.saysReps = tokens.contains { $0.quantity?.unit == .reps }
    }

    private subscript(offset: Int) -> Token? {
        let at = index + offset
        return tokens.indices.contains(at) ? tokens[at] : nil
    }

    private func quantity(_ offset: Int) -> Quantity? {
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

    private mutating func take(_ count: Int) {
        index += count
        endRun()
    }

    private mutating func endRun() {
        if runs.last?.isEmpty == false {
            runs.append("")
        }
    }

    // MARK: Rest

    /// "rest 90 sec", "90 s rest", "no rest", "rest: 2-3 min between sets".
    private mutating func takeRest() -> Bool {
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
    private func isRestAfterSlash() -> Bool {
        guard let quantity = quantity(0), quantity.unit == .seconds || quantity.unit == .plural,
              quantity.value >= 30, index > 0, tokens[index - 1].kind == .slash,
              self[1] == nil || self[1]?.kind == .slash
        else { return false }
        return reading.rest == nil && reading.sets != nil && !reading.amounts.isEmpty
            && reading.weights.isEmpty
    }

    private mutating func setRest(_ seconds: Int, _ quantity: Quantity) {
        reading.rest = seconds
        if quantity.through != nil {
            // The low end, like a range of reps; its words say what it was.
            reading.words.append("rest \(self[quantityOffset]?.text ?? "")")
        }
    }

    private var quantityOffset: Int {
        (0 ... 2).first { quantity($0) != nil } ?? 0
    }

    /// "between sets", "after each round".
    private mutating func skipBetween() {
        let openers: Set<String> = ["between", "after", "in", "in-between"]
        guard let word = self[0]?.text.lowercased(), openers.contains(word) else { return }
        while let token = self[0], token.quantity == nil,
              ![.stop, .comma, .close, .open].contains(token.kind)
        {
            index += 1
        }
    }

    // MARK: Sets and amounts

    /// Everything that starts with how many sets, or a weight and its reps.
    private mutating func takeSets() -> Bool {
        guard let first = quantity(0) else { return false }
        if first.unit == .sets {
            return takeCounted(first, skipping: separators(after: 1))
        }
        guard self[1]?.kind == .by else { return false }
        if case let .weight(unit) = first.unit, let reps = quantity(2) {
            reading.unit = reading.unit ?? unit
            return takeWeighed(first, reps)
        }
        if first.unit == .plural, let reps = quantity(2), reps.unit == .none {
            reading.isEach = true
            return takeWeighed(first, reps)
        }
        if takeMoreSets(first) { return true }
        guard first.unit == .none || first.unit == .reps else { return false }
        guard let second = quantity(2) else {
            if self[2]?.kind == .most {
                return takeCounted(first, skipping: 1)
            }
            return false
        }
        return takeProduct(first, second)
    }

    /// "4x5, 2x10": two more sets, of ten.
    private mutating func takeMoreSets(_ count: Quantity) -> Bool {
        guard let sets = reading.sets, index > 0, let before = [tokens[index - 1].kind].first,
              before == .comma || before == .plus, let amount = quantity(2)?.amount,
              count.unit == .none, count.value <= 10, reading.weights.isEmpty,
              reading.amounts.count == 1 || reading.amounts.count == sets
        else { return false }
        if reading.amounts.count == 1 {
            reading.amounts = Array(repeating: reading.amounts[0], count: min(sets, 20))
        }
        reading.amounts += Array(repeating: amount, count: count.whole)
        reading.sets = sets + count.whole
        reading.isTurned = false
        take(3)
        return true
    }

    /// "3 x 10", "10 x 3 sets", "135 x 5 x 3", "2 x 50 lb".
    private mutating func takeProduct(_ first: Quantity, _ second: Quantity) -> Bool {
        if second.unit == .sets {
            reading.sets = second.whole
            reading.amounts = [.reps(first.whole, through: first.wholeThrough)]
            take(3)
            return true
        }
        if case let .weight(unit) = second.unit {
            reading.unit = unit
            if first.whole == 2, reading.hasScheme {
                reading.isEach = true
                reading.weights = [second.value]
                take(3)
                return true
            }
            return takeWeighed(second, first)
        }
        let third = self[3]?.kind == .by ? quantity(4) : nil
        let isWeightFirst = first.value >= 30
            || first.value >= 20 && third.map { $0.unit == .none && $0.value < 20 } ?? false
        if isWeightFirst, second.unit == .none || second.unit == .reps, first.unit == .none {
            return takeWeighed(first, second)
        }
        return takeCounted(first, skipping: 1)
    }

    /// A weight and its reps, one set of it or as many as a third number says, adding to those
    /// before it: "135x5, 155x5", "95 x 5 x 3".
    private mutating func takeWeighed(_ weight: Quantity, _ reps: Quantity) -> Bool {
        guard reps.unit == .none || reps.unit == .reps, reps.whole > 0 else { return false }
        take(3)
        var count = 1
        if self[0]?.kind == .by, let sets = quantity(1), sets.unit == .none || sets.unit == .sets {
            count = max(sets.whole, 1)
            take(2)
        }
        reading.appendSet(.reps(reps.whole, through: reps.wholeThrough), weight.value, count: count)
        return true
    }

    private func separators(after offset: Int) -> Int {
        var end = offset
        let skipped: [Token.Kind] = [.by, .comma, .stop, .open]
        while let kind = self[end]?.kind, skipped.contains(kind) {
            end += 1
        }
        return end - offset
    }

    /// A count of sets, then what each is, if that follows.
    private mutating func takeCounted(_ count: Quantity, skipping: Int) -> Bool {
        let isExplicit = count.unit == .sets
        guard isExplicit || !reading.hasScheme else { return false }
        let next = 1 + skipping
        if self[next]?.kind == .most {
            setCount(count)
            reading.amounts = [.most]
            take(next + 1)
            return true
        }
        guard let first = quantity(next), let amount = first.amount else {
            guard isExplicit else { return false }
            setCount(count)
            take(1)
            return true
        }
        if isExplicit, self[next + 1]?.kind == .by, quantity(next + 2) != nil {
            // "3 sets: 10 x 50 lb" reads on its own.
            setCount(count)
            take(1)
            return true
        }
        setCount(count)
        take(next)
        let list = listAhead()
        if list.count > 1, list.count == count.whole || list.count > 2 {
            reading.amounts = list.compactMap(\.amount)
            take(list.count * 2 - 1)
            return true
        }
        reading.amounts = [amount]
        if first.isOpen {
            reading.words.append("as many as you can on the last set")
        }
        if first.unit == .none, count.unit == .none, first.through == nil, count.through == nil {
            reading.isTurned = true
        }
        take(1)
        takeThird()
        return true
    }

    private mutating func setCount(_ count: Quantity) {
        reading.sets = count.whole
        reading.setsThrough = count.wholeThrough
    }

    /// "3x10x135": the weight last.
    private mutating func takeThird() {
        guard self[0]?.kind == .by, let third = quantity(1) else { return }
        switch third.unit {
        case .none: reading.weights = [third.value]
        case let .weight(unit):
            reading.weights = [third.value]
            reading.unit = unit
        default: return
        }
        reading.isTurned = false
        take(2)
    }

    /// Bare numbers in a row, "12, 10, 8" or "5/3/1", or the last with a unit for all.
    private func listAhead() -> [Quantity] {
        guard let first = quantity(0), first.amount != nil, first.unit != .sets else { return [] }
        var list = [first]
        var offset = 1
        while let sign = self[offset]?.kind, sign == .comma || sign == .slash,
              let next = quantity(offset + 1), next.amount != nil,
              ![.by, .at].contains(self[offset + 2]?.kind ?? .word)
              || self[offset + 2]?.kind == .at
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
    private mutating func takeAmount() -> Bool {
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
    private func isBeforeScheme() -> Bool {
        tokens.indices.dropFirst(index + 2).dropLast().contains {
            tokens[$0].kind == .by && tokens[$0 - 1].quantity != nil
                && tokens[$0 + 1].quantity != nil
        }
    }

    /// "10 reps x 3 sets", "500 m x 4", "1 minute, 3 times".
    private mutating func takeCountAfter() {
        guard reading.sets == nil else { return }
        let skipped = separators(after: 0)
        guard let count = quantity(skipped) else { return }
        let isBy = skipped == 1 && self[0]?.kind == .by && count.unit == .none
        guard count.unit == .sets || isBy, quantity(skipped + 1) == nil else { return }
        setCount(count)
        take(skipped + 1)
    }

    /// Reps at a weight, or at a share of a best: "5 @ 185, 5 @ 205", "5 @ 65%".
    private mutating func takeLoad(_ reps: Quantity, _ load: Quantity) -> Bool {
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
    private mutating func takeWeights() {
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

    private func weightList() -> [Quantity] {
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
    private mutating func takeBare(_ number: Quantity) {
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

    // MARK: Everything else

    private mutating func takeOther() {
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

    private mutating func settle() {
        var found = runs.map { $0.trimmingFillers() }.filter { $0.contains(where: \.isLetter) }
        if !found.isEmpty {
            reading.name = found.removeFirst()
        }
        // The words beside the name say more of what it is than an "RPE 8" does.
        reading.words = found + reading.words
    }
}

extension LineReading {
    /// One set on a line of its own, "Set 2: 12 reps", its bare numbers settled.
    mutating func settleSet() {
        if let leading, amounts.isEmpty { amounts = [.reps(leading)] }
        leading = nil
        sets = nil
    }

    /// Adds sets of their own numbers to those there.
    mutating func appendSet(_ amount: Amount, _ weight: Double, count: Int) {
        amounts += Array(repeating: amount, count: min(count, 20))
        weights += Array(repeating: weight, count: min(count, 20))
        isSetBySet = true
    }
}

extension Quantity {
    var text: String {
        let number = value == value.rounded() ? "\(whole)" : "\(value)"
        return number + (wholeThrough.map { "–\($0)" } ?? "")
    }

    /// Whether it could be a weight in a list of them.
    fileprivate var isLoadable: Bool {
        if case .weight = unit { true } else { unit == .none }
    }

    fileprivate func with(_ unit: Unit) -> Self {
        var other = self
        other.unit = unit
        return other
    }

    /// The amount it is of a set; nil for a weight, a percentage, or a count of sets.
    fileprivate var amount: Amount? {
        switch unit {
        case .none, .reps: whole > 0 ? .reps(whole, through: wholeThrough) : nil
        case .seconds, .plural: .time(seconds: whole, through: wholeThrough)
        case let .distance(unit): .distance(Distance(value, unit))
        case .yards: .distance(Distance((value * 0.9144).rounded(), .meters))
        case .sets, .percent, .weight: nil
        }
    }

    /// A rest's seconds: a bare number is minutes up to 10, else seconds.
    fileprivate var restSeconds: Int? {
        switch unit {
        case .seconds, .plural: whole
        case .none: value <= 10 ? Int(value * 60) : whole
        default: nil
        }
    }
}

extension String {
    /// Without the small words left at either end once the numbers are taken.
    fileprivate func trimmingFillers() -> String {
        let fillers: Set<String> = [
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
