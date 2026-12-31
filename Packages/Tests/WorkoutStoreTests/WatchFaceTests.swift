import Foundation
import Testing
@testable import WorkoutRules

/// The Watch's set page, read from each fixture the boards draw, in US English.
@Suite("Watch face")
struct WatchFaceTests {
    static let locale = Locale(identifier: "en_US")

    /// `text` with its no-break spaces as spaces and its word joiners gone, as it reads.
    static func plain(_ text: String) -> String {
        text.replacing("\u{00A0}", with: " ").replacing("\u{2060}", with: "")
    }

    static func face(_ fixture: WatchFixture) throws -> WatchFace {
        let (live, now) = fixture.live
        return try #require(live.watchFace(at: now, locale: locale))
    }

    @Test("An exercise coming up counts \"Start in\" with no key")
    func startIn() throws {
        let face = try Self.face(.startIn)
        #expect(face.name == "Barbell bench press")
        #expect(face.dot == .active)
        #expect(face.bars == [[.current], [.toDo], [.toDo]])
        #expect(face.caption == "1 of 3")
        #expect(face.middle == .count(label: "Start in", time: "0:05"))
        #expect(face.key == nil)
    }

    @Test("A set up shows its numbers and Log set")
    func set() throws {
        let face = try Self.face(.set)
        #expect(face.caption == "1 of 3")
        #expect(face.middle == .figures([
            PlanFigure(number: "5", unit: "reps"), PlanFigure(number: "45", unit: "lb"),
        ]))
        #expect(face.key == .log("Log set"))
    }

    @Test("A rest between two sets counts down after the set it follows, which reads done")
    func resting() throws {
        let face = try Self.face(.resting)
        #expect(face.bars == [[.done], [.toDo], [.toDo]])
        #expect(face.caption == "1 of 3 done")
        #expect(!face.isNext)
        #expect(face.dot == .active)
        #expect(face.middle == .count(label: "Rest", time: "0:28"))
        guard case let .rest(fill) = face.key else {
            Issue.record("Expected Skip and +15, got \(String(describing: face.key))")
            return
        }
        #expect(abs(fill - 32.0 / 60) < 0.02)
    }

    @Test("After the last set: the count of sets, the time, and Finish")
    func allLogged() throws {
        let face = try Self.face(.allLogged)
        #expect(face.name == "Pull-up")
        #expect(face.dot == .done)
        #expect(face.bars == [[.done], [.done], [.done]])
        #expect(face.caption == "3 of 3 done")
        guard case let .allLogged(count, detail) = face.middle else {
            Issue.record("Expected all logged, got \(face.middle)")
            return
        }
        #expect(count == "9 of 9")
        #expect(detail.hasPrefix("sets done in "))
        #expect(face.key == .finish)
    }

    @Test(
        "After the last set, its exercise removed, the page names the one done before, as the card",
    )
    func allLoggedLastRemoved() throws {
        var (live, now) = WatchFixture.allLogged.live
        let last = try #require(live.workoutSession.sets.last?.planned.row)
        live.workout.remove(last)
        let face = try #require(live.watchFace(at: now, locale: Self.locale))
        let card = try #require(live.activityState(at: now, locale: Self.locale))
        #expect(face.name == "Push-up")
        #expect(face.bars == [[.done], [.done], [.done]])
        #expect(face.bars == card.bars, "The card's bars are the same exercise's")
        #expect(face.caption == "3 of 3 done")
        #expect(face.key == .finish)
    }

    /// The page `then` seconds after the first `sets` sets of `workout` were logged.
    static func face(
        _ workout: Workout,
        sets: Int,
        then: Double,
    ) throws -> (face: WatchFace, live: LiveWorkout) {
        let (live, now) = WatchFixture.run(workout, sets: sets, then: then)
        return try (#require(live.watchFace(at: now, locale: locale)), live)
    }

    @Test(
        "After an exercise's last set, the rest is on the next one: next, its dot gray, its place",
    )
    func restBeforeNextExercise() throws {
        let (face, live) = try Self.face(WatchFixture.pushDayWorkout, sets: 3, then: 10)
        #expect(face.exercise == live.workout.exercises[1].id)
        #expect(face.name == "Push-up")
        #expect(face.isNext)
        #expect(face.dot == .quiet)
        #expect(face.bars == [[.toDo], [.toDo], [.toDo]])
        #expect(Self.plain(face.caption) == "1 of 3, 3 × 12")
        #expect(Self.colored(face).isEmpty)
        #expect(face.middle == .count(label: "Rest", time: "0:50"))
        #expect(face.cameBy == .down)
        guard case .rest = face.key else {
            Issue.record("Expected Skip and +15, got \(String(describing: face.key))")
            return
        }
    }

    @Test("Out of that rest, the same exercise's first set is up, with no move")
    func nextExerciseAfterRest() throws {
        let (resting, _) = try Self.face(WatchFixture.pushDayWorkout, sets: 3, then: 10)
        let (set, _) = try Self.face(WatchFixture.pushDayWorkout, sets: 3, then: 70)
        #expect(set.exercise == resting.exercise)
        #expect(!set.isNext)
        #expect(set.dot == .active)
        #expect(set.bars == [[.current], [.toDo], [.toDo]])
        #expect(set.caption == "1 of 3")
    }

    @Test("After a set's last side, the rest is on the next exercise, a pair of bars a set")
    func restAfterLastSide() throws {
        // The demo: two sets of bench, one of a single-arm press done a side at a time, then
        // dumbbell rows, also a side at a time.
        let (face, _) = try Self.face(WatchFixture.demo, sets: 4, then: 5)
        #expect(face.name == "Dumbbell row")
        #expect(face.bars == [[.toDo, .toDo], [.toDo, .toDo]])
        #expect(Self.plain(face.caption) == "1 of 2, 2 × 10/side × 25 lb")
        #expect(face.middle == .count(label: "Rest", time: "0:10"))
    }

    @Test("After a superset's round, the rest is on its first member as next, its round to do")
    func restAfterRound() throws {
        let (face, live) = try Self.face(WatchFixture.supersetWorkout, sets: 2, then: 10)
        #expect(face.exercise == live.workout.exercises[0].id)
        #expect(face.name == "Push-up")
        #expect(face.isNext)
        #expect(face.dot == .quiet)
        #expect(face.bars == [[.done], [.toDo], [.toDo]])
        #expect(Self.plain(face.caption) == "2 of 3, 3 × 12")
        #expect(Self.plain(face.spokenCaption) == "Round 2 of 3, 3 × 12")
        #expect(face.cameBy == .loop)
        #expect(face.middle == .count(label: "Rest", time: "0:20"))
    }

    @Test("Between a two-round superset's rounds, and paused there: next, the round to do")
    func restBetweenRounds() throws {
        let face = try Self.face(.supersetRest)
        #expect(face.name == "Push-up")
        #expect(face.isNext)
        #expect(face.dot == .quiet)
        #expect(face.bars == [[.done], [.toDo]])
        #expect(Self.plain(face.caption) == "2 of 2, 2 × 12")
        #expect(face.middle == .count(label: "Rest", time: "0:16"))
        let paused = try Self.face(.supersetRestPaused)
        #expect(paused.isNext)
        #expect(paused.dot == .quiet)
        #expect(paused.caption == face.caption)
        #expect(paused.key == .resume)
        #expect(paused.isQuiet)
    }

    @Test("After the workout's last set there is no rest: all logged, at once")
    func lastSetOfAll() throws {
        let (face, _) = try Self.face(WatchFixture.pushDayWorkout, sets: 9, then: 0)
        #expect(face.name == "Pull-up")
        #expect(face.key == .finish)
        guard case .allLogged = face.middle else {
            Issue.record("Expected all logged, got \(face.middle)")
            return
        }
    }

    @Test("A timed set counts its own time, with Log early")
    func timed() throws {
        let face = try Self.face(.timed)
        #expect(face.name == "Plank")
        #expect(face.middle == .timed(time: "0:42"))
        guard case let .logEarly(fill) = face.key else {
            Issue.record("Expected Log early, got \(String(describing: face.key))")
            return
        }
        #expect(abs(fill - 18.0 / 60) < 0.02)
    }

    @Test("A set done a side at a time: a pair of bars a set, and the side named")
    func perSide() throws {
        let face = try Self.face(.perSide)
        #expect(face.name == "Dumbbell row")
        #expect(face.bars == [[.done, .done], [.current, .toDo], [.toDo, .toDo]])
        #expect(Self.plain(face.caption) == "2 of 3 \u{2002}Left")
        #expect(face.middle == .figures([
            PlanFigure(number: "10", unit: "reps"), PlanFigure(number: "25", unit: "lb"),
        ]))
    }

    @Test("VoiceOver reads each of a set's figures as one phrase, in the phone's words")
    func spokenFigures() throws {
        let set = try Self.face(.set)
        #expect(set.spokenFigures == ["5 reps", "45 pounds"], "\(set.spokenFigures)")
        #expect(try Self.face(.resting).spokenFigures.isEmpty, "No figures in a rest's middle")
    }

    @Test("Beside its number, a unit for one side takes two short lines, what it counts first")
    func unitLines() {
        #expect(PlanFigure(number: "25", unit: "lb/side").unitLines == ["lb", "/side"])
        #expect(PlanFigure(number: "10", unit: "reps per side").unitLines == ["reps", "per side"])
        #expect(PlanFigure(number: "1:30", unit: "min per side").unitLines == ["min", "per side"])
        #expect(PlanFigure(number: "135", unit: "lb").unitLines == ["lb"])
        #expect(PlanFigure(number: "12", unit: "reps").unitLines == ["reps"])
    }

    @Test("A long name reads whole, the same through its set and the rest after")
    func longName() throws {
        let set = try Self.face(.longName)
        let resting = try Self.face(.longNameResting)
        #expect(set.name == "Single-arm dumbbell bench press")
        #expect(resting.name == set.name)
        #expect(Self.plain(set.caption) == "2 of 3 \u{2002}Left")
        #expect(resting.caption == "1 of 3 done")
        #expect(resting.middle == .count(label: "Rest", time: "0:28"))
    }

    @Test("A long name's rests keep short captions: paused, or a plan for one side")
    func longNameCaptions() throws {
        let paused = try Self.face(.longNamePausedRest)
        #expect(paused.caption == "1 of 3 done")
        #expect(paused.middle == .count(label: "Rest", time: "0:50"))
        let next = try Self.face(.longNameNext)
        #expect(next.name == "Single-arm dumbbell bench press")
        #expect(Self.plain(next.caption) == "1 of 3, 3 × 8/side × 30 lb")
        #expect(next.caption.contains("8\u{2060}/\u{2060}side"))
        // Where that doesn't fit one line, the place alone; VoiceOver still hears the plan.
        let fitted = next.fittedRuns(wholeFits: false)
        #expect(fitted.map(\.text).joined() == "1 of 3")
        #expect(next.fittedRuns(wholeFits: true) == next.shownRuns)
        #expect(Self.plain(next.spokenCaption) == "Set 1 of 3, 3 × 8/side × 30 lb")
    }

    @Test("In a superset: heard as rounds, not sets")
    func superset() throws {
        let face = try Self.face(.superset)
        #expect(face.name == "Push-up")
        #expect(face.bars == [[.done], [.current], [.toDo]])
        #expect(face.spokenCaption == "Round 2 of 3")
    }

    @Test("Paused: the dot goes quiet, the caption stays short, and the key is Continue")
    func paused() throws {
        let face = try Self.face(.paused)
        #expect(face.dot == .quiet)
        #expect(face.caption == "2 of 3")
        #expect(face.key == .resume)
        #expect(face.isQuiet)
    }

    @Test("The list's rows read their plans in one short line, as the sheet reads each value")
    func listDetails() {
        let (live, _) = WatchFixture.chestDay.live
        let details = live.watchList(locale: Self.locale).map { Self.plain($0.detail) }
        #expect(details == [
            "3 × 12 done",
            "2 of 3",
            "3 × 10/side × 25 lb",
            "3 × 1m",
            "3 × 8",
        ])
        let spoken = live.watchList(locale: Self.locale).map { Self.plain($0.spokenDetail) }
        #expect(spoken[1] == "Set 2 of 3")
    }

    @Test("No workout in progress has no set page")
    func notStarted() {
        var (live, now) = WatchFixture.set.live
        live.workoutSession = live.finishing(at: now)
        #expect(live.watchFace(at: now, locale: Self.locale) == nil)
    }
}
