import Foundation
import Testing
@testable import WorkoutRules

/// What is in a progression, and what each change to one does.
@Suite("Progressions")
struct ProgressionTests {
    private static let depth = CreatedExercise(name: "Depth pushup", muscleGroups: [])
    private static let sled = CreatedExercise(name: "Sled drag", muscleGroups: [.legs])
    private static let pushUps = ["incline-push-up", "push-up", "decline-push-up", "ring-push-up"]
    private let list = ExerciseList(created: [Self.depth, Self.sled])

    private func order(_ id: Progression.ID = "push-ups", in list: ExerciseList) -> [Exercise.ID] {
        list.progression(id: id)?.exercises.map(\.id) ?? []
    }

    /// The list with a progression someone made of `exercises`, and it.
    private func own(
        _ exercises: [Exercise.ID],
        in list: ExerciseList = .builtIn,
    ) throws -> (ExerciseList, Progression.ID) {
        let started = list.making(.start(exercises[0], with: exercises[1]))
        let id = try #require(started.progressions.first { !$0.isBuiltIn }).id
        return (exercises.dropFirst(2).reduce(started) { $0.making(.add($1, to: id)) }, id)
    }

    @Test("Each one the app comes with names built-ins offered, none of them in two")
    func shipped() {
        let ids = Progression.shipped.flatMap(\.order)
        let offered = Set(ExerciseList.builtIn.all.map(\.id))
        #expect(ids.filter { !offered.contains($0) } == [])
        #expect(Set(ids).count == ids.count)
        #expect(ExerciseList.builtIn.progressions.map(\.name)
            == ["Lunges", "Pull-ups", "Push-ups", "Squats"])
    }

    @Test("An exercise's are A to Z, none for one in none, and a customized one keeps its own")
    func ofExercise() throws {
        #expect(list.progressions(with: "push-up").map(\.id) == ["push-ups"])
        #expect(list.progressions(with: "dumbbell-bench-press").isEmpty)
        let two = list.making(.add("push-up", to: "lunges"))
        #expect(two.progressions(with: "push-up").map(\.name) == ["Lunges", "Push-ups"])

        var settings = try #require(Exercise.builtIn(id: "push-up")).settings
        settings.name = "Dip"
        settings.muscleGroups = []
        #expect(order(in: ExerciseList.builtIn.customizing("push-up", to: settings))
            == Self.pushUps)
    }

    @Test("Its line names them A to Z, the app's lowercased past the first, someone's as written")
    func line() throws {
        #expect(list.progressionLine(of: "dumbbell-bench-press") == nil)
        let (made, id) = try own(["push-up", "ring-dip"], in: list.making(
            .add("push-up", to: "squats"),
        ))
        let named = made.making(.rename(id, to: "Garage Push"))
        #expect(named.progressionLine(of: "push-up") == "Garage Push, push-ups, squats")
        #expect(named.progressionLine(of: "ring-dip") == "Garage Push")
        #expect(made.making(.rename(id, to: "Rings at Home")).progressionLine(of: "push-up")
            == "Push-ups, Rings at Home, squats")
    }

    @Test("A created one is right after the built-in its name holds, until taken out for good")
    func created() {
        let clap = CreatedExercise(name: "Clap push-up", muscleGroups: [])
        // One whose built-in is in none is in none.
        let bench = CreatedExercise(name: "Slow dumbbell bench press", muscleGroups: [])
        let all = list.adding(clap).adding(bench)
        #expect(order(in: all) == [
            "incline-push-up", "push-up", clap.id, Self.depth.id, "decline-push-up", "ring-push-up",
        ])
        #expect(all.progressions(with: bench.id).isEmpty)
        #expect(all.progression(id: "push-ups")?.isChanged == false)

        let out = all.making(.remove(clap.id, from: "push-ups"))
        let moved = out.making(.reorder("push-ups", to: order(in: out).reversed()))
        #expect(!order(in: moved).contains(clap.id))
        #expect(order(in: moved.making(.clear("push-ups"))) == order(in: all))
    }

    @Test("""
    A created one put where its name puts it already stays once renamed, and reads as no change \
    until then; one there by name alone follows its name
    """)
    func keepsCreated() throws {
        let clap = CreatedExercise(name: "Clap push-up", muscleGroups: [])
        func renamed(in list: ExerciseList) throws -> ExerciseList {
            var settings = try #require(list.exercise(id: clap.id)).settings
            settings.name = "Plyo press"
            return list.customizing(clap.id, to: settings)
        }
        let named = ExerciseList.builtIn.adding(clap)
        #expect(try order(in: renamed(in: named)) == Self.pushUps)

        let added = named.making(.add(clap.id, to: "push-ups"))
        #expect(added.progression(id: "push-ups") == named.progression(id: "push-ups"))
        #expect(added.progression(id: "push-ups")?.isChanged == false)
        let kept = try renamed(in: added)
        #expect(order(in: kept) == order(in: named))
        #expect(kept.progression(id: "push-ups")?.isChanged == true)
        #expect(order(in: kept.making(.clear("push-ups"))) == Self.pushUps)

        // An edit that changes nothing there puts nothing there, nor does one elsewhere.
        for edit in [
            ProgressionEdit.reorder("push-ups", to: order(in: named)),
            .add("push-up", to: "push-ups"),
            .add(clap.id, to: "squats"),
        ] {
            #expect(try order(in: renamed(in: named.making(edit))) == Self.pushUps)
        }
        // Deleted, it leaves nothing recorded of it.
        #expect(added.removing(clap.id) == .builtIn)
    }

    @Test("A drop keeps the order dropped, and one put back as it ships changes nothing")
    func reorders() {
        let list = ExerciseList.builtIn.making(.add("ring-dip", to: "squats"))
        let shipped = order(in: list)
        #expect(shipped.count == 4)
        for from in shipped.indices {
            for to in shipped.indices where to != from {
                var dropped = shipped
                dropped.insert(dropped.remove(at: from), at: to)
                let moved = list.making(.reorder("push-ups", to: dropped))
                #expect(order(in: moved) == dropped)
                #expect(moved.progression(id: "push-ups")?.isChanged == true)
                #expect(moved.making(.reorder("push-ups", to: shipped)) == list)
            }
        }
    }

    @Test("One taken out is out of that progression alone; someone's own goes with its last")
    func removes() throws {
        let (made, id) = try own(["push-up", "ring-dip"])
        let out = made.making(.remove("push-up", from: "push-ups"))
        #expect(order(in: out) == ["incline-push-up", "decline-push-up", "ring-push-up"])
        #expect(order(id, in: out) == ["push-up", "ring-dip"])

        let one = made.making(.remove("push-up", from: id))
        #expect(order(id, in: one) == ["ring-dip"])
        #expect(one.making(.remove("ring-dip", from: id)) == .builtIn)
        // One of the app's stays with none left.
        let emptied = Self.pushUps.reduce(ExerciseList.builtIn) {
            $0.making(.remove($1, from: "push-ups"))
        }
        #expect(emptied.progression(id: "push-ups")?.span == "No exercises")
    }

    @Test("One added goes before the first of a higher Level, else last, once")
    func adds() throws {
        func added(_ id: Exercise.ID) -> [Exercise.ID] {
            order(in: ExerciseList.builtIn.making(.add(id, to: "push-ups")))
        }
        // Levels 1, 2, 3, and 4; a barbell bench press is 3, a ring dip 5.
        #expect(added("barbell-bench-press") == [
            "incline-push-up", "push-up", "decline-push-up", "barbell-bench-press", "ring-push-up",
        ])
        #expect(added("ring-dip").last == "ring-dip")
        #expect(added("push-up") == Self.pushUps)
        // One with no Level goes last.
        #expect(order(in: list.making(.add(Self.sled.id, to: "push-ups"))).last == Self.sled.id)
        // One with no Level put first, which then goes by the harder one after it, stays first.
        let (placed, id) = try own([Self.sled.id, "ring-dip", "push-up"], in: list)
        #expect(order(id, in: placed) == [Self.sled.id, "push-up", "ring-dip"])
        // One taken out comes back.
        #expect(ExerciseList.builtIn.making(.remove("push-up", from: "push-ups"))
            .making(.add("push-up", to: "push-ups")) == .builtIn)
    }

    @Test("Two start one, the lower Level first, else the one it was started from; never one")
    func starts() throws {
        func started(_ one: Exercise.ID, _ other: Exercise.ID) throws -> [Exercise.ID] {
            let (made, id) = try own([one, other], in: list)
            return order(id, in: made)
        }
        #expect(try started("ring-dip", "push-up") == ["push-up", "ring-dip"])
        #expect(try started("push-up", "ring-dip") == ["push-up", "ring-dip"])
        #expect(try started(Self.depth.id, "push-up") == [Self.depth.id, "push-up"])
        #expect(try started(Self.sled.id, "push-up") == [Self.sled.id, "push-up"])
        #expect(list.making(.start("push-up", with: "push-up")) == list)
        #expect(list.making(.start("push-up", with: "gone")) == list)
        // One in another is then in both.
        #expect(try own(["ring-dip", "push-up"]).0.progressions(with: "push-up").count == 2)
    }

    @Test("Someone's own can be deleted, its exercises staying, and the app's only put back")
    func deletes() throws {
        let (made, id) = try own(["push-up", "ring-dip"])
        #expect(made.making(.clear(id)) == made)
        #expect(made.making(.delete(id)) == .builtIn)

        let changed = list.making(.add("ring-dip", to: "push-ups"))
        #expect(changed.making(.delete("push-ups")) == changed)
        #expect(changed.making(.rename("push-ups", to: "Presses")) == changed)
        #expect(changed.making(.clear("push-ups")) == list)
    }

    @Test("A deleted exercise leaves every progression, and its own that held nothing else")
    func deletesExercise() throws {
        let (made, id) = try own([Self.sled.id, "ring-dip"], in: list)
        let one = made.making(.remove("ring-dip", from: id))
            .making(.add(Self.sled.id, to: "squats"))
            .making(.remove(Self.depth.id, from: "push-ups"))
        #expect(one.removing(Self.sled.id).removing(Self.depth.id) == .builtIn)
        #expect(order(id, in: made.removing(Self.sled.id)) == ["ring-dip"])
    }

    @Test("A later version's new exercise arrives in one someone changed; its other changes don't")
    func laterVersion() {
        let changed = ExerciseList.builtIn
            .making(.reorder("push-ups", to: [
                "ring-push-up", "push-up", "incline-push-up", "decline-push-up",
            ]))
            .making(.remove("decline-push-up", from: "push-ups"))
        // The next version drops Incline push-up, turns the rest around, and adds two.
        let later = changed.readProgressions(shipped: [
            Progression.Shipped(
                id: "push-ups",
                name: "Push-ups",
                order: [
                    "burpee", "decline-push-up", "push-up", "ring-dip", "ring-push-up",
                ],
            ),
            Progression.Shipped(id: "dips", name: "Dips", order: ["ring-dip"]),
        ])
        #expect(later.map(\.name) == ["Dips", "Push-ups"])
        #expect(later.last?.exercises.map(\.id)
            == ["burpee", "ring-push-up", "push-up", "ring-dip", "incline-push-up"])
    }
}
