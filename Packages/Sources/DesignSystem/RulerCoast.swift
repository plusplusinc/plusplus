import Foundation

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

    /// The most speed quick swipes build up to, in points a second.
    static let topSpeed: CGFloat = 12000

    /// The speed a ruler leaves a finger at: the `swipe`'s own, and, caught while it coasted at
    /// `coast` and swiped on the same way, the speed it still had, so quick swipes build on one
    /// another. The slower the swipe, and the longer the finger `held` it, the less it keeps: a
    /// quick one has it for about a tenth of a second, and one caught and moved gently to an
    /// exact value goes nowhere after.
    static func launch(swipe: CGFloat, onto coast: CGFloat, held: TimeInterval) -> CGFloat {
        guard swipe * coast > 0 else { return swipe }
        let kept = (1 - smoothstep((held - 0.15) / 0.25)) * smoothstep(abs(swipe) / 1000)
        // A swipe faster than the top on its own keeps its speed.
        let top = max(topSpeed, abs(swipe))
        return (swipe + coast * kept).clamped(to: -top ... top)
    }

    /// 0 up to 0, 1 from 1, and no corner on the way.
    private static func smoothstep(_ x: Double) -> Double {
        let x = x.clamped(to: 0 ... 1)
        return x * x * (3 - 2 * x)
    }
}
