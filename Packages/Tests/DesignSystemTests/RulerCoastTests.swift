import CoreGraphics
import Testing
@testable import DesignSystem

/// How far a ruler coasts for the speed it is let go at (`RulerCoast`): what a hand can count on,
/// not the numbers tuned to get there.
@Suite("Ruler coast")
struct RulerCoastTests {
    /// A tick of the time ruler, in points at the default text size.
    private static let tick: CGFloat = 10
    /// Where a scroll view's own deceleration, at its normal rate, stops a flick.
    private static func system(_ velocity: CGFloat) -> CGFloat {
        velocity * 0.499
    }

    @Test("A ruler let go gently stops within a tick of the finger", arguments: [
        CGFloat(0), 25, 50, 100,
    ])
    func gentleReleaseStays(velocity: CGFloat) {
        #expect(abs(RulerCoast.distance(from: velocity)) < Self.tick)
    }

    @Test("A hard flick goes further than the system's would", arguments: [
        CGFloat(2000), 3000, 5000,
    ])
    func hardFlickGoesFurther(velocity: CGFloat) {
        #expect(RulerCoast.distance(from: velocity) > Self.system(velocity))
    }

    /// Faster always goes further, and by more for each bit of speed, so no speed has a step to
    /// feel in it.
    @Test("Each bit of speed adds more distance than the last")
    func distanceGrowsWithSpeed() {
        let distances = stride(from: CGFloat(0), through: 8000, by: 50)
            .map(RulerCoast.distance(from:))
        let gains = zip(distances.dropFirst(), distances).map { $0 - $1 }
        #expect(gains.allSatisfy { $0 > 0 })
        #expect(zip(gains.dropFirst(), gains).allSatisfy { $0 > $1 })
    }

    @Test("Either way goes as far", arguments: [CGFloat(80), 900, 4000])
    func symmetric(velocity: CGFloat) {
        #expect(RulerCoast.distance(from: -velocity) == -RulerCoast.distance(from: velocity))
    }

    @Test("A quick swipe one way builds on the coast it caught, either way, up to a top speed")
    func quickSwipesBuild() {
        #expect(RulerCoast.launch(swipe: 2000, onto: 0, held: 0) == 2000)
        #expect(RulerCoast.launch(swipe: 2000, onto: 1500, held: 0.1) == 3500)
        #expect(RulerCoast.launch(swipe: -2000, onto: -1500, held: 0.1) == -3500)
        let top = RulerCoast.topSpeed
        #expect(RulerCoast.launch(swipe: 5000, onto: 11000, held: 0.1) == top)
        #expect(RulerCoast.launch(swipe: -5000, onto: -11000, held: 0.1) == -top)
    }

    @Test("A swipe back, a long hold, and a gentle release leave the coast behind")
    func otherSwipesStartAfresh() {
        #expect(RulerCoast.launch(swipe: -900, onto: 3000, held: 0.1) == -900)
        #expect(RulerCoast.launch(swipe: 900, onto: 3000, held: 0.5) == 900)
        let gentle = RulerCoast.launch(swipe: 50, onto: 3000, held: 0.1)
        #expect(RulerCoast.distance(from: gentle) < Self.tick)
    }

    @Test("A flick lands on a tick, and one past an end lands on the end")
    func landsOnATickInTheRange() {
        let scale = RulerScale(range: 0 ... 600, tick: 5, spacing: Self.tick)
        let landing = scale.landing(from: 300, velocity: 900)
        #expect(landing > 300)
        #expect(scale.offset(of: scale.value(at: landing)) == landing)
        #expect(scale.landing(from: 300, velocity: 9000) == scale.offset(of: 600))
        #expect(scale.landing(from: 300, velocity: -9000) == 0)
    }
}
