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

    init() { }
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
