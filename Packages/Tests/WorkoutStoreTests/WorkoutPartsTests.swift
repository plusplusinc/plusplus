import Foundation
import Testing
@testable import WorkoutRules

/// An exercise swapped partway reads as two, and a superset it is in as two, worked out from the
/// sets logged (`WorkoutParts`).
@Suite("A workout swapped partway, as done")
struct WorkoutPartsTests {
    static let all = PartsFixture.swapped + PartsFixture.whole

    @Test("It reads in the order done", arguments: all)
    func reads(fixture: PartsFixture) throws {
        #expect(try fixture.live().parts.shown.reading == fixture.reads)
    }

    @Test(
        "With no set done as another exercise, it is the workout itself",
        arguments: PartsFixture.whole,
    )
    func whole(fixture: PartsFixture) throws {
        let live = try fixture.live()
        #expect(live.parts.shown == live)
        #expect(!live.parts.isSplit)
    }

    @Test("Every set is one of the workout's own, in the same order", arguments: all)
    func order(fixture: PartsFixture) throws {
        for live in try fixture.steps() {
            let parts = live.parts
            let order = live.workout.setOrder
            #expect(parts.shown.workout.setOrder.map(parts.planned) == order)
            #expect(order.map { parts.planned(parts.shown($0)) } == order)
            let logged = live.workoutSession.sets.map(\.planned)
            let shown = parts.shown.workoutSession.sets.map(\.planned)
            #expect(shown.map(parts.planned) == logged)
            #expect(parts.shown.currentSet.map(parts.planned) == live.currentSet)
            #expect(parts.shown.setsLeft(notIn: Set(shown)).map(parts.planned)
                == live.setsLeft(notIn: Set(logged)))
        }
    }

    @Test("The sets done and left, the rest, and the clock are the workout's", arguments: all)
    func timeAndTally(fixture: PartsFixture) throws {
        for live in try fixture.steps() {
            let parts = live.parts
            let shown = parts.shown
            #expect(shown.setsTally == live.setsTally)
            let (rest, own) = (shown.rest(), live.rest())
            #expect(rest?.length == own?.length)
            #expect(rest?.startClock == own?.startClock)
            #expect(rest?.skippedAt == own?.skippedAt)
            #expect(rest.map { parts.planned($0.after) } == own?.after)
            #expect(rest.map { parts.planned($0.next) } == own?.next)
            #expect(shown.workoutSession.startedAt == live.workoutSession.startedAt)
            #expect(shown.setCount?.startClock == live.setCount?.startClock)
            // The rest each set would lead to, as promised before its log.
            for set in live.workout.setOrder {
                let part = parts.shown(set)
                #expect(shown.restLength(after: part, leadingTo: shown.step(logging: part))
                    == live.restLength(after: set, leadingTo: live.step(logging: set)))
            }
            if let set = live.currentSet {
                #expect(shown.startIn(before: parts.shown(set)) == live.startIn(before: set))
            }
        }
    }

    @Test("Shown by its parts, it is shown as it is, and its rows split no more", arguments: all)
    func again(fixture: PartsFixture) throws {
        let shown = try fixture.live().parts.shown
        #expect(shown.parts.shown == shown)
        let plain = LiveWorkout(workout: shown.workout, workoutSession: shown.workoutSession)
        #expect(!plain.parts.isSplit)
    }

    @Test("A finished part keeps its id, and the one to edit has its row's", arguments: all)
    func ids(fixture: PartsFixture) throws {
        var known: [PlannedSet: WorkoutExercise.ID] = [:]
        for live in try fixture.steps() {
            let parts = live.parts
            let ids = parts.shown.workout.exercises.map(\.id)
            #expect(Set(ids).count == ids.count)
            for id in ids {
                #expect(parts.isOpen(id) == live.workout.exercises.contains { $0.id == id })
            }
            for id in parts.shown.finishedRows where !parts.isOpen(id) {
                let first = parts.planned(PlannedSet(row: id, round: 1, side: nil))
                #expect(known[first, default: id] == id)
                known[first] = id
            }
        }
    }
}

// MARK: - What the parts say

extension WorkoutPartsTests {
    @Test("A superset split in two: the first finished and looping, the set up the first of two")
    func superset() throws {
        let steps = try PartsFixture.firstOfSuperset.steps()
        let live = steps[3]
        let shown = live.parts.shown
        let rows = shown.workout.exercises.map(\.id)
        #expect(shown.finishedRows == Set(rows[..<2]))
        #expect(shown.currentSet == PlannedSet(row: rows[2], round: 1, side: nil))
        #expect(rows[2] == live.workout.exercises[0].id)
        // Its loop, which a superset planned for one round doesn't draw.
        #expect(shown.doneOnce.isEmpty)
        #expect(shown.workout.doneOnce == Set(rows[..<2]))
        // And VoiceOver says it as one.
        #expect(rows.map { shown.workout.supersetText(of: $0, doneOnce: shown.doneOnce) } == [
            "In a superset with Pull-up", "In a superset with Push-up",
            "In a superset with Pull-up", "In a superset with Incline push-up", nil,
        ])
        // The set before it leads on to another exercise, which a rest is then before.
        let pull = PlannedSet(row: rows[1], round: 1, side: nil)
        let resting = try steps[2].swapped(0, for: "Incline push-up", at: 210)
        let rest = try #require(resting.parts.shown.rest())
        #expect(rest.after == pull)
        #expect(rest.leadsToAnotherExercise)
    }

    @Test("Bars show on the exercise being done and the ones begun, not on one only swapped in")
    func bars() throws {
        let shown = { (fixture: PartsFixture) in try fixture.live().parts.shown }
        let bars = { (live: LiveWorkout) in
            live.workout.exercises.map { live.bars(of: $0.id).map { "\($0.done)/\($0.total)" } }
        }
        #expect(try bars(shown(.firstOfSuperset)) == [nil, nil, "0/2", "0/2", nil])
        #expect(try bars(shown(.secondOfSuperset)) == [nil, nil, "1/2", "0/2", nil])
        #expect(try bars(shown(.away)) == [nil, nil, nil, "0/2", "0/3"])
    }

    @Test("A superset planned for one round is still done once")
    func oneRoundPlanned() throws {
        var workout = try Workout(exercises: [
            JumpFixture.row("Push-up", sets: 1), JumpFixture.row("Pull-up", sets: 1),
        ])
        workout.join(workout.exercises[0].id, .below)
        #expect(JumpFixture.live(workout).doneOnce == Set(workout.exercises.map(\.id)))
    }

    @Test("A finished part reads as it was done, by its name and numbers then")
    func asLogged() throws {
        var bench = try JumpFixture.row("Barbell bench press", sets: 3)
        bench.plan.repsBySet = SetValues(isVariable: true, values: [8, 6, 4])
        bench.plan.weight = Weight(135, .pounds)
        let live = try JumpFixture.live(Workout(exercises: [bench])).logged(2)
            .swapped(0, for: "Push-up", at: 300)
        let rows = live.parts.shown.workout.exercises
        #expect(rows[0].exercise.name == "Barbell bench press")
        #expect(rows[0].plannedNumbers(round: 1)
            == SetNumbers(target: .reps(8), weight: Weight(135, .pounds)))
        #expect(rows[0].plannedNumbers(round: 2).target == .reps(6))
        // Push-ups took the reps by set, so its one set left is the third's.
        #expect(rows[1].plannedNumbers(round: 1) == SetNumbers(target: .reps(4), weight: nil))
        #expect(rows[0].rest == live.workout.exercises[0].rest)
    }

    @Test("Three parts of two exercises are two in Log, the first one's sets together")
    func log() throws {
        let live = try PartsFixture.swappedBack.live().logged(at: 900)
        let items = live.workoutSession.loggedExercises(in: .builtIn)
        #expect(items.map(\.name) == ["Push-up", "Incline push-up"])
        #expect(items.map { $0.rounds.map(\.round) } == [[1, 3], [2]])
    }

    @Test("A swap is offered by an exercise with a set left, never by one done before a swap")
    func offersSwap() throws {
        let shown = try PartsFixture.secondOfSuperset.live().parts.shown
        #expect(shown.workout.exercises.map { shown.offersSwap(of: $0.id) }
            == [false, false, true, true, true])
        // Its last set is done, and its first, un-logged, is left: the sheet of either is that
        // exercise's, and swaps it.
        let first = try PartsFixture.earlierUnloggedLastDone.live().parts.shown
        #expect(first.workout.exercises.map { first.offersSwap(of: $0.id) }
            == [true, false, true, true])
    }

    @Test("A jump is offered by the part it goes to")
    func offersJump() throws {
        let away = try PartsFixture.away.live().parts.shown
        #expect(away.workout.exercises.map { away.offersJump(to: $0.id) }
            == [false, false, true, true, false])
        // Up on the set un-logged, so what is left of the same exercise isn't gone to.
        let earlier = try PartsFixture.earlierUnlogged.live().parts.shown
        #expect(earlier.currentSet?.row == earlier.workout.exercises[0].id)
        #expect(earlier.workout.exercises.map { earlier.offersJump(to: $0.id) }
            == [false, false, false, true])
    }

    @Test("A part with a set left has its exercise's sheet, and a finished one its sets alone")
    func sheets() throws {
        let sheets = { (fixture: PartsFixture) in
            let parts = try fixture.live().parts
            let rows = parts.shown.workout.exercises.map(\.id)
            return rows.map { id in parts.planned(by: id).flatMap { rows.firstIndex(of: $0) } }
        }
        #expect(try sheets(.secondOfSuperset) == [nil, nil, 2, 3, 4])
        // The first is the third's exercise, up again once its earlier set was un-logged.
        #expect(try sheets(.earlierUnlogged) == [2, nil, 2, 3])
        // Gone to Plank, a jump back is offered by it, and lands on its set.
        let away = try PartsFixture.earlierUnlogged.live().jumped(1, at: 900)
        let shown = away.parts.shown
        #expect(shown.workout.exercises.map { shown.offersJump(to: $0.id) }
            == [true, false, false, false])
        let back = away.did(
            away.parts.planned(.jump(to: shown.workout.exercises[0].id)),
            at: 910,
        )
        #expect(back.parts.shown.currentSet?.row == shown.workout.exercises[0].id)
    }

    #if os(macOS)
    @Test("A workout shown by its parts refuses a change, whose set would be another's")
    func refusesWrites() async {
        await #expect(processExitsWith: .failure) {
            let shown = try PartsFixture.alone.live().parts.shown
            _ = shown.applying(.pause, at: JumpFixture.at(900))
        }
        await #expect(processExitsWith: .failure) {
            let shown = try PartsFixture.alone.live().parts.shown
            let (set, row) = try (#require(shown.currentSet), #require(shown.currentExercise))
            _ = shown.logging(set, of: row, at: JumpFixture.at(900))
        }
    }
    #endif
}

// MARK: - Edits

extension WorkoutPartsTests {
    @Test("An edit of a part unchanged leaves its row as it was", arguments: all)
    func storesUnchanged(fixture: PartsFixture) throws {
        let live = try fixture.live()
        let parts = live.parts
        for row in parts.shown.workout.exercises {
            let item = parts.editable(row.id)
            let own = parts.planned(by: row.id)
            #expect((item != nil) == (own != nil))
            #expect(item.flatMap(parts.storing) == live.workout.exercises.first { $0.id == own })
        }
    }

    @Test("Each part is in its row's section, and so is what its sheet edits", arguments: all)
    func sections(fixture: PartsFixture) throws {
        var live = try fixture.live()
        try live.workout.startSection(at: #require(live.workout.exercises.last).id)
        #expect(live.workout.exercises.allSatisfy { $0.sectionID != nil })
        let parts = live.parts
        for part in parts.shown.workout.exercises {
            let id = parts.planned(PlannedSet(row: part.id, round: 1, side: nil)).row
            let row = try #require(live.workout.exercises.first { $0.id == id })
            #expect(part.sectionID == row.sectionID)
            let item = parts.editable(part.id)
            #expect(item == nil || item?.sectionID == row.sectionID)
        }
    }

    @Test("A set added to the part is one more on the row, its rest and its reps the row's")
    func storesSets() throws {
        let live = try PartsFixture.alone.live()
        let row = live.workout.exercises[0]
        var item = try #require(live.parts.editable(row.id))
        #expect(item.plan.sets == 2)
        item.plan.sets = 4
        item.plan.target = .reps(20)
        item.plan.rest = .byHand(seconds: 30)
        let stored = try #require(live.parts.storing(item))
        #expect(stored.plan.sets == 5)
        #expect(stored.plan.target == .reps(20))
        #expect(stored.plan.rest == .byHand(seconds: 30))
        #expect(stored.exercise == row.exercise)
    }

    @Test("Sets step up to what the plan's most leaves the part, and a write keeps to that")
    func mostSets() throws {
        let live = try PartsFixture.alone.live()
        var item = try #require(live.parts.editable(live.workout.exercises[0].id))
        // One done as the exercise before.
        item.plan.sets = PlanLimits.sets.upperBound - 2
        #expect(item.canStep(.sets, by: .up))
        item.step(.sets, by: .up)
        #expect(!item.canStep(.sets, by: .up))
        #expect(live.parts.storing(item)?.plan.sets == PlanLimits.sets.upperBound)
        item.plan.sets += 1
        #expect(live.parts.storing(item)?.plan.sets == PlanLimits.sets.upperBound)
    }

    @Test("Reps and weights by set go to the part's own rounds, those done before kept")
    func storesBySet() throws {
        var bench = try JumpFixture.row("Barbell bench press", sets: 3)
        bench.plan.repsBySet = SetValues(isVariable: true, values: [8, 6, 4])
        let live = try JumpFixture.live(Workout(exercises: [bench])).logged(1)
            .swapped(0, for: "Barbell overhead press", at: 300)
        let row = live.workout.exercises[0]
        var item = try #require(live.parts.editable(row.id))
        item.step(.target, round: 2, by: .up)
        item.setVariable(true, .weight)
        item.step(.weight, round: 1, by: .up)
        let plan = try #require(live.parts.storing(item)).plan
        #expect(plan.repsBySet.values == [8, 6, 5])
        let weight = try #require(row.plan.weight?.amount)
        #expect(plan.weightBySet.values == [weight, weight + 5, weight])
    }

    @Test("A tap on a part is the workout's own, and one heard for the workout is the part's")
    func actions() throws {
        let live = try PartsFixture.secondOfSuperset.live()
        let parts = live.parts
        let (push, pull) = (live.workout.exercises[0].id, live.workout.exercises[1].id)
        let shown = PlannedSet(row: pull, round: 1, side: nil)
        let own = PlannedSet(row: pull, round: 2, side: nil)
        #expect(parts.shown.currentSet == shown)
        let count = { SetCount(set: $0, startClock: 5, added: 15) }
        let done = SetNumbers(target: .reps(3), weight: nil)
        let pairs: [(part: LiveWorkoutAction, own: LiveWorkoutAction)] = [
            (.log(shown, done: done), .log(own, done: done)),
            (.change(shown, to: done, only: .target), .change(own, to: done, only: .target)),
            (.unlog(shown), .unlog(own)),
            (.beginCount(count(shown)), .beginCount(count(own))),
            (.jump(to: push), .jump(to: push)),
            (.skipRest, .skipRest),
        ]
        for pair in pairs {
            #expect(parts.planned(pair.part) == pair.own)
            #expect(parts.shown(pair.own) == pair.part)
        }
        let finished = PlannedSet(row: parts.shown.workout.exercises[0].id, round: 1, side: nil)
        #expect(parts.planned(.unlog(finished))
            == .unlog(PlannedSet(row: push, round: 1, side: nil)))
    }
}

// MARK: - Drawn before the swap shows

extension WorkoutPartsTests {
    @Test("Held as the exercise it was, the part to do keeps its rounds, its words, and its rest")
    func held() throws {
        let steps = try PartsFixture.firstOfSuperset.steps()
        let old = steps[2].workout.exercises[0]
        let parts = steps[3].parts
        let drawn = parts.drawing(old).shown
        #expect(drawn.reading
            == "Push-up 1/1 + Pull-up 1/1, Push-up 0/2 + Pull-up 0/2, Plank 0/3")
        #expect(drawn.workout.exercises.map(\.id) == parts.shown.workout.exercises.map(\.id))
        #expect(drawn.currentSet == parts.shown.currentSet)
        #expect(drawn.workout.exercises[2].rest == old.rest)
        #expect(parts.drawing(nil) == parts)
        // Nothing done: the row as it was.
        let swapped = try steps[0].swapped(0, for: "Incline push-up", at: 10)
        #expect(swapped.parts.drawing(old).shown.workout == steps[0].workout)
    }

    @Test("A swap that splits moves sets to other rows; a log doesn't; a swap back joins them")
    func places() throws {
        let steps = try PartsFixture.firstOfSuperset.steps()
        let (before, split) = (steps[2].parts, steps[3].parts)
        let row = steps[2].workout.exercises[0].id
        #expect(!split.placesSets(as: before))
        #expect(!split.joins(row, since: before))
        #expect(steps[1].parts.placesSets(as: before))
        #expect(steps[3].logged(at: 900).parts.placesSets(as: split))
        let back = try steps[3].swapped(0, for: "Push-up", at: 900).parts
        #expect(!back.placesSets(as: split))
        #expect(back.joins(row, since: split))
        // Nothing done: the same rows, another exercise in one.
        let whole = try steps[0].swapped(0, for: "Incline push-up", at: 10).parts
        #expect(whole.placesSets(as: steps[0].parts))
    }

    @Test("The session End took is shown by its parts where the workout is")
    func showing() throws {
        let live = try PartsFixture.firstOfSuperset.live()
        let ended = live.logged(at: 900)
        #expect(live.parts.shown.showing(ended.workoutSession) == ended.parts.shown)
        #expect(live.showing(ended.workoutSession) == ended)
    }

    @Test("A set logged and not yet drawn is hidden from its part, which stays as cut")
    func hides() throws {
        let before = try PartsFixture.firstOfSuperset.live()
        let set = try #require(before.parts.shown.currentSet)
        let hidden = before.logged(at: 900).parts.shown.hiding([set])
        #expect(hidden.reading == before.parts.shown.reading)
        #expect(hidden.currentSet == set)
        #expect(hidden.rest() == before.parts.shown.rest())
    }
}
