import Foundation
import WorkoutStore

/// What follows every change the wrist makes: it is saved, sent, and the clock set by it.
extension WatchWorkout {
    /// The least time between two sends of a number the crown turns, as the phone's states keep
    /// (`PhoneLink.stateSpacing`): each is a store write on the phone.
    static let changeSpacing = 0.15

    /// Saves, sends, and sets the clock for the next change.
    func changed() {
        changing?.cancel()
        changing = nil
        write(linked.flatMap { try? JSONEncoder().encode($0) })
        sendHeld()
        reschedule()
    }

    /// A set's number changed, which moves no clock: saved and sent within `changeSpacing`, once
    /// for however many steps the crown turned meanwhile, or with whatever is done next.
    func changedSoon() {
        guard changing == nil else { return }
        changing = Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.changeSpacing))
            guard !Task.isCancelled else { return }
            self?.changed()
        }
    }
}
