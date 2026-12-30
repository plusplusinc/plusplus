import SwiftUI

/// Where a ruler is and how fast it goes, read as a flick starts. A class, so writing it each
/// frame redraws nothing.
final class RulerTravel {
    private(set) var x: CGFloat?
    /// Where it was over the last few frames, the newest last.
    private var trail: [(x: CGFloat, at: ContinuousClock.Instant)] = []
    /// The speed it had as a finger caught it mid-flick, in points a second, and when.
    private var caught: (velocity: CGFloat, at: ContinuousClock.Instant)?

    func moved(to x: CGFloat) {
        self.x = x
        trail = trail.suffix(3) + [(x, .now)]
    }

    /// Told as its motion changes from `old`.
    func changed(from old: RulerMotion, to new: RulerMotion) {
        switch (old, new) {
        case (.coasting, .dragging): caught = (velocity, .now)
        case (_, .dragging), (_, .resting): caught = nil
        case (_, .coasting): break
        }
    }

    /// The speed a flick let go at `swipe` starts at, with what it caught.
    func launch(swipe: CGFloat) -> CGFloat {
        guard let caught else { return swipe }
        let held = (ContinuousClock.now - caught.at) / .seconds(1)
        return RulerCoast.launch(swipe: swipe, onto: caught.velocity, held: held)
    }

    /// Its speed over the last few frames; 0 once it has stood still.
    private var velocity: CGFloat {
        guard let first = trail.first, let last = trail.last, last.at > first.at,
              ContinuousClock.now - last.at < .milliseconds(100)
        else { return 0 }
        return (last.x - first.x) / ((last.at - first.at) / .seconds(1))
    }
}

/// Rests a flick on the tick where `RulerCoast` stops it, and a drag let go without speed on the
/// nearest one. The system draws the way there, slowing on its own curve.
struct TickSnap: ScrollTargetBehavior {
    let scale: RulerScale
    let travel: RulerTravel

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        // In points a millisecond, as UIKit gives it: a 1,700-point-a-second swipe read 1.7
        // (iOS 27). Measured from where the ruler is, not back from the proposed target, which
        // is already held to the content's ends.
        let velocity = context.velocity.dx * 1000
        if velocity != 0 {
            let x = travel.x ?? context.originalTarget.rect.origin.x
            target.rect.origin.x = scale.landing(
                from: x,
                velocity: travel.launch(swipe: velocity),
            )
            return
        }
        let maxX = max(0, context.contentSize.width - context.containerSize.width)
        target.rect.origin.x = scale.snapped(target.rect.origin.x).clamped(to: 0 ... maxX)
    }
}
