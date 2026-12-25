import Foundation
import Testing
@testable import WorkoutStore

/// Which parts of the set page's caption take a bar's color: the set's number and the side,
/// green while up, the number purple once done; gray paused, and in a plan before an exercise.
/// The caption shows no "Set" or "Round"; VoiceOver hears it.
extension WatchFaceTests {
    /// The caption's colored stretches, each with its bar.
    static func colored(_ face: WatchFace) -> [String] {
        face.captionRuns.compactMap { run in
            run.bar.map { "\(run.text):\($0)" }
        }
    }

    @Test("A ride of several sets reads its place, where the page shows its target in its stead")
    func ridePlaceSpoken() throws {
        let (live, now) = WatchFixture.rideInSets.live
        let face = try #require(live.watchFace(at: now))
        #expect(face.spokenCaption == "Set 1 of 3")
        #expect(face.bars == [[.current], [.toDo], [.toDo]])
    }

    @Test("A set up: its number green, the rest gray, heard with \"Set\"")
    func captionSet() throws {
        let face = try Self.face(.set)
        #expect(face.caption == "1 of 3")
        #expect(face.spokenCaption == "Set 1 of 3")
        #expect(Self.colored(face) == ["1:current"])
    }

    @Test("A side up: its number and the side's word green")
    func captionSide() throws {
        let face = try Self.face(.perSide)
        #expect(Self.plain(face.caption) == "2 of 3 · Left")
        #expect(Self.plain(face.spokenCaption) == "Set 2 of 3 · Left")
        // A wrap breaks after the dot, never between the number and it.
        #expect(face.caption.hasPrefix("2\u{00A0}of\u{00A0}3\u{00A0}· Left"))
        #expect(Self.colored(face) == ["2:current", "Left:current"])
    }

    @Test("A superset's round: its number green, heard with \"Round\"")
    func captionRound() throws {
        let face = try Self.face(.superset)
        #expect(face.caption == "2 of 3")
        #expect(face.spokenCaption == "Round 2 of 3")
        #expect(Self.colored(face) == ["2:current"])
    }

    @Test("A timed set running: its number green, and no \"of\" time under its count")
    func captionTimed() throws {
        let face = try Self.face(.timed)
        #expect(Self.colored(face) == ["1:current"])
        #expect(face.middle == .timed(time: "0:42"))
    }

    @Test("The rest after a set: the done set's number purple")
    func captionDone() throws {
        let face = try Self.face(.resting)
        #expect(face.caption == "1 of 3 done")
        #expect(face.spokenCaption == "Set 1 of 3 done")
        #expect(Self.colored(face) == ["1:done"])
    }

    @Test("Paused, in a set or its rest: the caption all gray, reading the same")
    func captionPaused() throws {
        let set = try Self.face(.paused)
        #expect(set.caption == "2 of 3")
        #expect(set.spokenCaption == "Set 2 of 3")
        #expect(Self.colored(set).isEmpty)
        let rest = try Self.face(.longNamePausedRest)
        #expect(rest.caption == "1 of 3 done")
        #expect(Self.colored(rest).isEmpty)
    }

    @Test("The place and plan before an exercise: no colored part, heard with \"Set\"")
    func captionPlan() throws {
        let face = try Self.face(.longNameNext)
        #expect(Self.colored(face).isEmpty)
        #expect(face.spokenCaption == "Set " + face.caption)
    }
}
