extension Set where Element: NamedCase {
    /// Raw values joined by commas in display order: a string, not an array, which SwiftData
    /// would store, and CloudKit sync, as opaque bytes.
    var stored: String {
        Element.allCases.filter(contains).map(\.rawValue).joined(separator: ",")
    }

    /// The ones `stored` names, leaving out a value this build doesn't know.
    init(stored: String) {
        self.init(stored.split(separator: ",").compactMap { Element(rawValue: String($0)) })
    }

    /// The set as stored over `old`: as it is where it reads the same, else with the values in it
    /// this build doesn't know after its own.
    func stored(over old: String) -> String {
        guard self != Self(stored: old) else { return old }
        return ([stored].filter { !$0.isEmpty } + Self.unread(in: old)).joined(separator: ",")
    }

    /// The values `stored` names that this build doesn't know.
    static func unread(in stored: String) -> [String] {
        stored.split(separator: ",").map(String.init).filter { Element(rawValue: $0) == nil }
    }
}

extension Set<Equipment> {
    /// Raw values joined by commas: the built-ins in shipped order, then created ones by raw
    /// value, so an exercise using only built-ins stores what it always has. A string, not an
    /// array, which SwiftData would store, and CloudKit sync, as opaque bytes.
    var stored: String {
        let builtIn = Equipment.builtIn.filter(contains)
        let others = subtracting(builtIn).map(\.rawValue).sorted()
        return (builtIn.map(\.rawValue) + others).joined(separator: ",")
    }

    /// Every piece `stored` names, known to this build or not: a list leaves out the ones it
    /// doesn't have (`ExerciseList`), and a save writes them back as they were.
    init(stored: String) {
        self.init(stored.split(separator: ",").map { Equipment(rawValue: String($0)) })
    }
}
