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

    /// The name the first subroutine is made with.
    static let mainName = "Main"
    /// The name every added one is made with, however many there are.
    static let newName = "New subroutine"

    /// The name of the subroutine `id`, on its card and wherever else it is named: the one stored
    /// for it, or for one from before each was given one as it was made, the one it would have
    /// been: "Main" for the first made, "New subroutine" for the rest. Empty with no such one.
    public func name(of id: Subroutine.ID) -> String {
        guard let subroutine = self[id] else { return "" }
        guard subroutine.name.isEmpty else { return subroutine.name }
        return id == first.id ? Self.mainName : Self.newName
    }

    /// Names the subroutine `id` as typed, whether or not another is named the same; blank, it
    /// keeps the name it has.
    public mutating func rename(_ id: Subroutine.ID, to typed: String) {
        let name = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        edit(id) { $0.name = name }
    }

    /// Stores the name each shows, where none is, so one keeps it whichever is then first.
    mutating func keepNames() {
        for id in subroutines.map(\.id) {
            let shown = name(of: id)
            edit(id) { $0.name = shown }
        }
    }
}

extension Subroutine {
    /// The time most of its training days have, the earliest of those that tie; with no day
    /// chosen, the usual one.
    var mainTime: Int {
        let days = Dictionary(grouping: usedTimes) { $0 }
        let most = days.max { ($0.value.count, $1.key) < ($1.value.count, $0.key) }
        return most?.key ?? times.usual
    }

    /// Each training day's time; with no day chosen, the usual one alone.
    var usedTimes: [Int] {
        trainingDays.isEmpty ? [times.usual] : trainingDays.map(times.time(on:))
    }
}
