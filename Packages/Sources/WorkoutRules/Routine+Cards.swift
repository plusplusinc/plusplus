import Foundation

/// The subroutines' names, as Routine's cards and wherever else show them.
extension Routine {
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

    /// The subroutines `workout` is in, in the order of their cards.
    public func subroutines(having workout: Workout.ID) -> [Subroutine] {
        subroutines.filter { $0.order.contains(workout) }
    }

    /// The subroutines a workout's own menu offers to add it to: every one, or none once it is in
    /// any. It can be in several, but only Routine's Add workout puts it in a second, since the
    /// menu needn't encourage it (Dave, 2026-12-31).
    public func subroutinesOffered(to workout: Workout.ID) -> [Subroutine] {
        subroutines(having: workout).isEmpty ? subroutines : []
    }

    /// Names the subroutine `id` as typed, whether or not another is named the same; blank, it
    /// keeps the name it has.
    public mutating func rename(_ id: Subroutine.ID, to typed: String) {
        guard Self.canName(typed) else { return }
        edit(id) { $0.name = typed.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    /// Whether `typed` can name a subroutine: anything but a blank can.
    public static func canName(_ typed: String) -> Bool {
        !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
    /// Each training day's time; with no day chosen, the usual one alone.
    var usedTimes: [Int] {
        trainingDays.isEmpty ? [times.usual] : trainingDays.map(times.time(on:))
    }
}
