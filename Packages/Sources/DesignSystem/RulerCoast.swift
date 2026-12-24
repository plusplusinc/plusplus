import CoreGraphics

/// How far a ruler coasts once a finger lets it go: a drag that grows with its speed, as a wheel
/// in oil, and a dry friction that doesn't, as a brake pad. Friction rules when it is slow, so a
/// ruler let go gently stops about where the finger left it; drag rules when it is fast, so a
/// hard flick crosses minutes. One law for every speed, with no threshold to feel.
///
/// A speed `v` slows as `dv/dt = −v / glide − friction`, which stops it for good, after
/// `glide · ln(1 + v / (friction · glide))`, having gone `distance(from:)`.
enum RulerCoast {
    /// How long drag alone would take to slow the ruler to about a third, in seconds.
    static let glide: CGFloat = 1
    /// What friction takes off its speed, in points a second, each second.
    static let friction: CGFloat = 600

    /// How far a ruler let go at `velocity`, in points a second, goes on, the same way.
    static func distance(from velocity: CGFloat) -> CGFloat {
        let speed = abs(velocity)
        let settled = friction * glide
        let distance = glide * (speed - settled * log1p(speed / settled))
        return velocity < 0 ? -distance : distance
    }
}
