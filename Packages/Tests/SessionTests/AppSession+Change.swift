import Foundation
import WorkoutStore
@testable import Session

extension AppSession {
    /// Changes `set`, a shown one, as its own sheet does: opened on it, then stepped.
    func change(_ set: PlannedSet, to numbers: SetNumbers, at now: Date) {
        change(opening(set, on: .target), side: set.side, to: numbers, at: now)
    }
}
