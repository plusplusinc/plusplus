import CoreGraphics
import SwiftUI
import Testing
@testable import DesignSystem

/// A key going down in a swap, as samples read it, and the turn to the next key, for whether the
/// turn came as the drop as drawn ended (`PrimaryKeyBarTests/floatingDipsWithSwap()`).
///
/// The key going is last drawn short of the bottom by up to the drop's last frame, and that
/// frame's step follows the frame rate and any slow or unread frame: about 10 pt at 60 Hz on the
/// simulator's 74 pt drop, 15 pt on Xcode Cloud where a frame went unread (2026-11-30), more at
/// a lower rate. So the shortfall is held to how far the key could have gone in the time to the
/// turn, at the pace of its last step drawn, half again for an ease-in speeding up: never a fixed
/// distance. A turn that cost the drop its last two frames, as a timed turn did, is short of
/// twice the step it had the time for, at any frame rate. One that cost it a single frame is
/// caught where that frame was a whole step from the bottom, as on frames from the drop's start;
/// one that lost less, or whose turn frame went unread, is within the margin.
struct DropEnd {
    /// One place the key going was drawn at, and the time of the frame it was drawn for.
    struct Drawn: CustomStringConvertible {
        let y: CGFloat
        let frame: Double

        var description: String {
            "\(y) at \(frame)"
        }
    }

    /// The key going's places as drawn, in order: one entry per read, repeats included.
    let drawn: [Drawn]
    /// Where the next key is first drawn: the drop's bottom.
    let bottom: CGFloat
    /// The time of the frame the next key is first drawn for.
    let turn: Double

    /// How far short of the bottom the key going was last drawn.
    var shortfall: CGFloat? {
        drawn.last.map { bottom - $0.y }
    }

    /// How far the key going could have gone from its last place drawn by the turn: its last
    /// step's pace over the time to the turn, and half again, since an ease-in's speed grows
    /// from one frame to the next. Nil while the drop has no step of its own read at two
    /// frames: the place it starts from is left out, as it stands there for frames before the
    /// drop begins.
    var reach: CGFloat? {
        // The first read of each place drawn, so a frame read twice counts once.
        let places = drawn.reduce(into: [Drawn]()) { places, now in
            if places.last?.y != now.y {
                places.append(now)
            }
        }
        .dropFirst()
        guard let last = places.last,
              let before = places.last(where: { $0.frame < last.frame })
        else { return nil }
        let pace = (last.y - before.y) / (last.frame - before.frame)
        return 1.5 * pace * (turn - last.frame)
    }

    /// The turn came as the drop ended: the key going was last drawn within the distance it
    /// could have gone in the time left to the turn.
    var turnedAtEnd: Bool {
        guard let shortfall, let reach else { return false }
        return shortfall <= reach
    }
}

/// The check over drops drawn frame by frame on an ease-in, as `Animation.keyDrop` is: the frame
/// rate, where the frames fall, a slow frame, and a frame unread decide the last step, and the
/// check holds through each.
@Suite("Where a swap's drop ends")
struct DropEndTests {
    /// The drop the key bar's swap draws on the simulator, measured: 74 pt.
    private static let depth: CGFloat = 74
    private static let length = PrimaryKeyButtonStyle.swapHalf
    private nonisolated static let rates = [120.0, 60, 30]
    private static let phases = [0, 0.25, 0.5, 0.75]

    /// The drop drawn on frames `rate` a second, the first `phase` of a frame after its start,
    /// and the turn on the first frame past its end, `late` by that much as a slow frame is, or
    /// on the frame `lost` frames before that. The frames counted back from the last one drawn
    /// going in `unread` are not read.
    private static func drop(
        rate: Double,
        phase: Double = 0,
        lost: Int = 0,
        late: Double = 0,
        unread: Set<Int> = [],
    ) -> DropEnd {
        let frame = 1 / rate
        let during = Array(stride(from: phase * frame, to: length, by: frame))
        let going = Array(during.dropLast(lost))
        let turn = lost > 0 ? during[during.count - lost] : during[during.count - 1] + frame + late
        let drawn = going.enumerated()
            .filter { !unread.contains(going.count - 1 - $0.offset) }
            .map { DropEnd.Drawn(y: place(at: $0.element), frame: $0.element) }
        return DropEnd(drawn: drawn, bottom: depth, turn: turn)
    }

    private static func place(at time: Double) -> CGFloat {
        depth * UnitCurve.easeIn.value(at: time / length)
    }

    @Test(
        "A turn as the drop ends passes, however its frames fall, slow, or go unread",
        arguments: rates,
    )
    func turnAtEndPasses(rate: Double) {
        let ways: [(late: Double, unread: Set<Int>)] = [
            (0, []), (0.5 / rate, []), (1 / rate, []), (0, [0]), (0, [1]), (0, [0, 1]),
        ]
        for phase in Self.phases {
            for way in ways {
                let drop = Self.drop(rate: rate, phase: phase, late: way.late, unread: way.unread)
                #expect(drop.turnedAtEnd, "turned early: \(drop.drawn.suffix(2)), \(way)")
            }
        }
    }

    /// The step a fixed 15 pt failed on.
    @Test("A drop whose last step is over 15 pt, turned as it ends, passes")
    func coarseLastStepPasses() throws {
        let drop = Self.drop(rate: 30)
        let shortfall = try #require(drop.shortfall)
        #expect(shortfall > 15, "the last step wasn't over 15 pt: \(shortfall)")
        #expect(drop.turnedAtEnd, "turned early: reach \(drop.reach ?? 0)")
    }

    /// Xcode Cloud read the key going last 15.03 pt short of the bottom (run 681): at 60 Hz,
    /// that is the frame 0.87 of the way through the drop, with the one after it unread.
    @Test("The drop Xcode Cloud read, a frame unread at its end, passes")
    func xcodeCloudDropPasses() throws {
        let drop = Self.drop(rate: 60, phase: 0.464, unread: [0])
        let shortfall = try #require(drop.shortfall)
        #expect(abs(shortfall - 15.03) < 0.05, "not the drop Xcode Cloud read: \(shortfall)")
        #expect(drop.turnedAtEnd, "turned early: reach \(drop.reach ?? 0)")
    }

    /// As a timed turn did, 28 pt short.
    @Test(
        "A turn that cost the drop its last two frames fails, however its frames fall",
        arguments: rates,
    )
    func turnTwoFramesEarlyFails(rate: Double) {
        for phase in Self.phases {
            for unread in [[], [0], [1]] as [Set<Int>] {
                let drop = Self.drop(rate: rate, phase: phase, lost: 2, unread: unread)
                #expect(!drop.turnedAtEnd, "passed: \(drop.drawn.suffix(2)), unread \(unread)")
            }
        }
    }

    /// Frames from the drop's start, as the simulator draws it: one frame lost leaves it short
    /// by two steps.
    @Test(
        "A turn that cost the drop its last frame, on frames from its start, fails",
        arguments: rates,
    )
    func turnOneFrameEarlyFails(rate: Double) {
        #expect(!Self.drop(rate: rate, lost: 1).turnedAtEnd)
    }

    /// A step read at one frame's time twice, as when the frame clock's tick and the drawing
    /// fall the other way round: the pace is taken from the last place read at an earlier frame.
    @Test("A place read at the frame time of the one before it is paced from an earlier frame")
    func sharedFrameTimeIsPaced() throws {
        let drop = Self.drop(rate: 60)
        var drawn = drop.drawn
        let last = try #require(drawn.last)
        drawn.removeLast()
        let before = try #require(drawn.last)
        drawn.append(DropEnd.Drawn(y: last.y, frame: before.frame))
        let shared = DropEnd(drawn: drawn, bottom: drop.bottom, turn: drop.turn)
        #expect(shared.turnedAtEnd, "no pace from a frame shared: reach \(shared.reach ?? -1)")
    }
}
