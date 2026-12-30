import Foundation

/// The subroutines as Routine shows them, a card for each: their order, and their names.
extension Routine {
    /// By the time of day each is at (`Subroutine.mainTime`), the earliest first; at one time, in
    /// the order they were made.
    public var cards: [Subroutine] {
        subroutines.enumerated()
            .sorted { ($0.element.mainTime, $0.offset) < ($1.element.mainTime, $1.offset) }
            .map(\.element)
    }

    /// The name on the card of the subroutine `id`: the one typed for it, or while none is, the
    /// one its time gives, which changes with it. Empty with no such one.
    public func name(of id: Subroutine.ID) -> String {
        guard let subroutine = self[id] else { return "" }
        return subroutine.name.isEmpty ? timeName(of: id) : subroutine.name
    }

    /// Names the subroutine `id` as typed; cleared, or typed as the name its time gives, it has
    /// that one again, and changes with it.
    public mutating func rename(_ id: Subroutine.ID, to typed: String) {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let follows = name == timeName(of: id)
        edit(id) { $0.name = follows ? "" : name }
    }

    /// The name the time of the subroutine `id` gives it, whatever is typed for it: its part of
    /// the day's, numbered from the second made with that one, "Morning 2", past any typed for
    /// another. Empty with no such one.
    public func timeName(of id: Subroutine.ID) -> String {
        guard let subroutine = self[id] else { return "" }
        let part = subroutine.dayPart
        let typed = subroutines.filter { $0.id != subroutine.id }.map(\.name)
        let before = subroutines.prefix { $0.id != subroutine.id }
            .count { $0.name.isEmpty && $0.dayPart == part }
        var names = (1...).lazy
            .map { $0 == 1 ? part.name : "\(part.name) \($0)" }
            .filter { !isName($0, among: typed) }
            .makeIterator()
        for _ in 0 ..< before {
            _ = names.next()
        }
        return names.next() ?? part.name
    }
}
