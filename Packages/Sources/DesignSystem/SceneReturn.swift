import SwiftUI

/// Whether the app has come back from the background, read from its scene phases as they
/// change. iOS brings a scene back through `.inactive` (background, inactive, active, logged on
/// the simulator, 2026-12-22), so the `.active` after a `.background` is the return, whatever
/// came between; Notification Center or the app switcher pulled over the app only goes to
/// `.inactive` and back, which is no return.
public struct SceneReturn {
    /// Whether the scene has been out of the background yet. An app launched in the background has
    /// its scene connected and its views built there, with no one looking (seen on an iPhone,
    /// iOS 27, 2026-12-31).
    public private(set) var hasLeftBackground = false
    /// Whether the next `.active` is a return.
    public private(set) var wasInBackground = false

    public init() { }

    /// The app was in the background, whatever this scene has seen of it.
    public mutating func noteBackground() {
        wasInBackground = true
    }

    /// Takes the phase the scene has moved to, and answers true at the first `.active` after a
    /// `.background`, once.
    public mutating func comesBack(at phase: ScenePhase) -> Bool {
        if phase != .background {
            hasLeftBackground = true
        }
        switch phase {
        case .background:
            wasInBackground = true
            return false
        case .active:
            defer { wasInBackground = false }
            return wasInBackground
        default:
            return false
        }
    }
}
