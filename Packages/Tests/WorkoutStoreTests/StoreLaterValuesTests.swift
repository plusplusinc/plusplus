import Foundation
import SwiftData
import Testing
@testable import WorkoutRules
@testable import WorkoutStore

/// Values a later version stored that this one can't read, through the saves the app makes: an
/// edit to something else leaves each as it was stored, and a change to that very field wins.
@Suite("Values a later version stored")
struct StoreLaterValuesTests: StoreFixture {
    let container: ModelContainer
    static let benchID = "barbell-bench-press"

    init() throws {
        container = try .inMemory()
    }

    /// The one stored `Model`, read afresh, its fields first set by `edit` as a later version
    /// would.
    @discardableResult
    func stored<Model: PersistentModel>(
        _: Model.Type,
        edit: (Model) -> Void = { _ in },
    ) throws -> Model {
        let context = ModelContext(container)
        let models = try context.fetch(FetchDescriptor<Model>())
        let model = try #require(models.count == 1 ? models[0] : nil)
        edit(model)
        try context.save()
        return model
    }

    // MARK: Created exercises

    private func savedCurl(_ edit: (StoredExercise) -> Void) async throws -> CreatedExercise {
        let curl = CreatedExercise(name: "Cable curl", muscleGroups: [.arms])
        try await relaunch().save(curl)
        try stored(StoredExercise.self, edit: edit)
        return try #require(try await relaunch().exercises().created(id: curl.id))
    }

    @Test("A created exercise's rename leaves its muscle groups and kind as stored")
    func createdRename() async throws {
        var curl = try await savedCurl {
            $0.muscleGroups = "neck,arms"
            $0.kind = "yoga"
        }
        curl.name = "Hammer curl"
        try await relaunch().save(curl)
        let kept = try stored(StoredExercise.self)
        #expect(kept.name == "Hammer curl")
        #expect(kept.muscleGroups == "neck,arms")
        #expect(kept.kind == "yoga")
    }

    @Test("A created exercise's groups change around one unread, which goes once none is checked")
    func createdGroupsChange() async throws {
        var curl = try await savedCurl { $0.muscleGroups = "neck,arms" }
        curl.muscleGroups = [.back, .shoulders]
        try await relaunch().save(curl)
        #expect(try stored(StoredExercise.self).muscleGroups == "back,shoulders,neck")
        // Kept alone, it would hide the exercise from this version.
        curl.muscleGroups = []
        try await relaunch().save(curl)
        #expect(try stored(StoredExercise.self).muscleGroups.isEmpty)
        #expect(try await relaunch().exercises().created(id: curl.id) == curl)
    }

    // MARK: Customized built-ins

    /// The bench press customized by a later version as `edit` stores it, then here, as Customize
    /// does, from the settings this version reads.
    private func customizeBench(
        stored edit: (StoredCustomization) -> Void,
        here change: (inout ExerciseSettings) -> Void,
    ) async throws {
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        if try ModelContext(container).fetchCount(FetchDescriptor<StoredCustomization>()) == 0 {
            var settings = shipped.settings
            settings.isPerSide = true
            try await relaunch().save(Customization(of: shipped, to: settings))
        }
        try stored(StoredCustomization.self, edit: edit)
        let read = try #require(try await relaunch().exercises().exercise(id: Self.benchID))
        var settings = read.settings
        change(&settings)
        try await relaunch().save(Customization(of: shipped, to: settings))
    }

    private static func later(_ stored: StoredCustomization) {
        stored.changed = "muscle-groups,kind,measure,per-side,tempo"
        stored.muscleGroups = "chest,neck"
        stored.kind = "yoga"
        stored.measure = "calories"
    }

    @Test("A built-in's rename leaves its other settings, and which are changed, as stored")
    func builtInRename() async throws {
        try await customizeBench(stored: Self.later) { $0.name = "Bench" }
        let kept = try stored(StoredCustomization.self)
        #expect(kept.name == "Bench")
        #expect(Set(kept.changed.split(separator: ","))
            == ["name", "muscle-groups", "kind", "measure", "per-side", "tempo"])
        #expect(kept.muscleGroups == "chest,neck")
        #expect(kept.kind == "yoga")
        #expect(kept.measure == "calories")
    }

    @Test("A built-in's groups, kind, and measure changed here win, beside a group unread")
    func builtInChangesWin() async throws {
        try await customizeBench(stored: Self.later) {
            $0.muscleGroups = [.chest, .arms]
            $0.kind = .conditioning
            $0.measure = .time
        }
        let changed = try stored(StoredCustomization.self)
        #expect(changed.muscleGroups == "chest,arms,neck")
        #expect(changed.kind == "conditioning")
        #expect(changed.measure == "time")
        let read = try await relaunch().exercises().exercise(id: Self.benchID)?.settings
        #expect(read?.muscleGroups == [.chest, .arms])
        #expect(read?.kind == .conditioning)
        #expect(read?.measure == .time)
    }

    @Test("A built-in set back as it shipped keeps a measure unread; cleared, it keeps nothing")
    func builtInBackAsShipped() async throws {
        try await customizeBench(stored: {
            $0.changed = "measure,per-side"
            $0.measure = "calories"
        }, here: { $0.isPerSide = false })
        let kept = try stored(StoredCustomization.self)
        #expect(kept.changed == "measure")
        #expect(kept.measure == "calories")

        try await relaunch().saveNote("Seat on 4", ofBuiltIn: Self.benchID)
        try await relaunch().clearCustomizations(Self.benchID)
        let cleared = try stored(StoredCustomization.self)
        #expect(cleared.changed.isEmpty)
        #expect(cleared.measure == "reps")
        #expect(cleared.note == "Seat on 4")
    }

    @Test("Deleting a piece of equipment leaves an unread measure on what used it")
    func deleteEquipment() async throws {
        let sled = CreatedEquipment(name: "Sled")
        try await relaunch().save(sled)
        let push = CreatedExercise(name: "Push", muscleGroups: [.legs], equipment: [sled.id])
        try await relaunch().save(push)
        try stored(StoredExercise.self) { $0.measure = "calories" }
        let shipped = try #require(Exercise.builtIn(id: Self.benchID))
        var settings = shipped.settings
        settings.equipment.insert(sled.id)
        try await relaunch().save(Customization(of: shipped, to: settings))
        try stored(StoredCustomization.self) {
            $0.changed = "equipment,measure"
            $0.measure = "calories"
        }

        try await relaunch().deleteEquipment(sled.id)
        let created = try stored(StoredExercise.self)
        #expect(created.equipment.isEmpty)
        #expect(created.measure == "calories")
        let builtIn = try stored(StoredCustomization.self)
        #expect(builtIn.changed == "measure")
        #expect(builtIn.measure == "calories")
    }

    // MARK: The routine

    @Test("A change of training days leaves the ordering as stored; choosing Shuffle wins")
    func routineOrdering() async throws {
        try await relaunch().save(Subroutine(trainingDays: [2]))
        try stored(StoredWeekPlan.self) { $0.ordering = "by-weekday" }
        var plan = try await relaunch().routine().first
        plan.trainingDays = [2, 4]
        try await relaunch().save(plan)
        let kept = try stored(StoredWeekPlan.self)
        #expect(kept.trainingDays == "2,4")
        #expect(kept.ordering == "by-weekday")
        plan.ordering = .shuffle
        try await relaunch().save(plan)
        #expect(try stored(StoredWeekPlan.self).ordering == "shuffle")
    }

    @Test("A change to one subroutine leaves what another holds as stored")
    func routineOtherSubroutine() async throws {
        try await relaunch().save(Subroutine(trainingDays: [2]))
        try stored(StoredWeekPlan.self) {
            $0.ordering = "by-weekday"
            $0.timeChoice = "by-workout"
            $0.dayTimes = "2:540,9:60"
        }
        var routine = try await relaunch().routine()
        let added = Subroutine(trainingDays: [3])
        routine = Routine(routine.subroutines + [added])
        try await relaunch().save(routine)
        routine.edit(added.id) { $0.trainingDays = [3, 5] }
        try await relaunch().save(routine)
        let rows = try ModelContext(container).fetch(FetchDescriptor<StoredWeekPlan>())
        #expect(rows.first { $0.id == added.id }?.trainingDays == "3,5")
        let kept = try #require(rows.first { $0.id != added.id })
        #expect(kept.ordering == "by-weekday")
        #expect(kept.timeChoice == "by-workout")
        #expect(kept.dayTimes == "2:540,9:60")
    }

    /// "none" is from before there was always a time.
    @Test(
        "A choice of times this one can't read is Constant at the time kept, stored until changed",
        arguments: ["none", "by-workout"],
    )
    func routineTimeChoice(choice: String) async throws {
        try await relaunch().save(Subroutine(trainingDays: [2]))
        try stored(StoredWeekPlan.self) {
            $0.usualTime = 1080
            $0.timeChoice = choice
        }
        var plan = try await relaunch().routine().first
        #expect(plan.times == WorkoutTimes(.constant, usual: 1080))
        plan.trainingDays = [2, 4]
        try await relaunch().save(plan)
        let kept = try stored(StoredWeekPlan.self)
        #expect(kept.timeChoice == choice)
        #expect(kept.usualTime == 1080)
        plan.times.choice = .variable
        try await relaunch().save(plan)
        #expect(try stored(StoredWeekPlan.self).timeChoice == "variable")
    }

    @Test("A plan with no time stored reads as 6:00 AM every day, stored only once one is set")
    func routineTimeDefaults() async throws {
        try await relaunch().save(Subroutine(trainingDays: [2]))
        let new = try stored(StoredWeekPlan.self)
        #expect(new.timeChoice == "none")
        #expect(new.usualTime == nil)
        var plan = try await relaunch().routine().first
        #expect(plan.times == WorkoutTimes(.constant, usual: 360))
        plan.trainingDays = [2, 4]
        try await relaunch().save(plan)
        #expect(try stored(StoredWeekPlan.self).usualTime == nil)
        plan.times.setUsual(420)
        try await relaunch().save(plan)
        #expect(try stored(StoredWeekPlan.self).usualTime == 420)
        #expect(try await relaunch().routine().first.times == plan.times)
    }

    @Test("A time out of range isn't read, and stays as stored until that time is changed")
    func routineTimes() async throws {
        try await relaunch().save(Subroutine(trainingDays: [2]))
        try stored(StoredWeekPlan.self) {
            $0.usualTime = 5000
            $0.dayTimes = "2:540,3:-1,4,9:60"
            $0.timeChoice = "variable"
        }
        var plan = try await relaunch().routine().first
        #expect(plan.times == WorkoutTimes(.variable, byDay: [2: 540]))
        plan.trainingDays = [2, 4]
        try await relaunch().save(plan)
        let kept = try stored(StoredWeekPlan.self)
        #expect(kept.usualTime == 5000)
        #expect(kept.dayTimes == "2:540,3:-1,4,9:60")
        plan.times.setUsual(1080)
        plan.times.set(1140, on: 4)
        try await relaunch().save(plan)
        let set = try stored(StoredWeekPlan.self)
        #expect(set.usualTime == 1080)
        #expect(set.dayTimes == "2:540,4:1140")
    }
}
