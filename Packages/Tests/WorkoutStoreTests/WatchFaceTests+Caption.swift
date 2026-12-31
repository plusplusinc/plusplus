import Foundation
import Testing
@testable import WorkoutRules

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
        #expect(Self.plain(face.spokenCaption) == "Set 2 of 3, Left")
        // A wrap breaks at the gap, never inside the number.
        #expect(face.caption == "2\u{00A0}of\u{00A0}3\u{00A0}\u{2002}Left")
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

    /// The ways the caption can show, as they read, the whole one first.
    static func fits(_ face: WatchFace) -> [String] {
        face.captionFits.map { plain(WatchFace.words(of: $0)) }
    }

    @Test("Resting before an exercise, its weight stays as the caption shortens to one line")
    func weightBeforeExercise() throws {
        let face = try Self.face(.nextLight)
        #expect(Self.fits(face) == [
            "1 of 3, 3 × 10 × 2.5 lb/side", "1 of 3, 2.5 lb/side", "2.5 lb/side",
        ])
        #expect(face.captionFits.allSatisfy { $0.last?.isWeight == true })
        #expect(try Self.fits(Self.face(.next)) == ["1 of 3, 3 × 12", "1 of 3"], "No weight")
    }

    @Test("\"Start in\" before another exercise shows its weight, past the side; not the next side")
    func weightInStartIn() throws {
        let first = try Self.face(.startInSide)
        #expect(Self.fits(first) == [
            "1 of 3 \u{2002}Left, 30 lb", "1 of 3, 30 lb", "30 lb",
        ])
        #expect(Self.plain(first.spokenCaption) == "Set 1 of 3, Left, 30 lb")
        let (right, _) = try Self.face(WatchFixture.singleArmWorkout, sets: 1, then: 0)
        #expect(right.middle == .count(label: "Start in", time: "0:05"))
        #expect(Self.fits(right) == ["1 of 3 \u{2002}Right"])
    }

    @Test("Where an exercise's sets differ in weight, the coming set's alone")
    func weightOfComingSet() throws {
        var workout = WatchFixture.shoulderWorkout
        workout.exercises[1].plan.weightBySet = SetValues(isVariable: true, values: [55, 58.5, 60])
        #expect(try Self.fits(Self.face(workout, sets: 1, then: 10).face) == [
            "1 of 3, 55 lb/side", "55 lb/side",
        ])
        // A superset's second round comes back to it, by a rest and then by none.
        let group = UUID()
        for index in 0 ... 1 {
            workout.exercises[index].plan.sets = 3
            workout.exercises[index].plan.rest = .byHand(seconds: 0)
            workout.exercises[index].supersetID = group
            workout.exercises[index].roundRest = .byHand(seconds: 30)
        }
        let (between, _) = try Self.face(workout, sets: 3, then: 0)
        #expect(between.middle == .count(label: "Start in", time: "0:05"))
        #expect(Self.fits(between) == ["2 of 3, 58.5 lb/side", "58.5 lb/side"])
    }
}
