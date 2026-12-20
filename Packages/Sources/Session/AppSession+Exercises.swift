import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Adds a created exercise to the list at once, and returns it once it is stored, so a
    /// workout save that names it always lands after it: await this before adding its row.
    /// A failed save is logged, and the exercise stays usable this session.
    public func create(_ created: CreatedExercise) async -> Exercise {
        exercises = exercises.adding(created)
        do {
            try await store?.save(created)
        } catch {
            Logger.session.error("The created exercise didn't save: \(error)")
        }
        return Exercise(created: created, equipment: exercises.equipment)
    }

    /// Adds a piece of equipment named `name`, as Create names it
    /// (`EquipmentList.createdName(from:)`), to the list at once, and returns it once it is
    /// stored, so an exercise save that checks it lands after it; nil, adding nothing, for a
    /// name that is empty or another piece's. A failed save is logged, and the piece stays
    /// usable this session.
    public func createEquipment(
        named name: String,
        property: EquipmentProperty? = nil,
    ) async -> Equipment? {
        let name = EquipmentList.createdName(from: name)
        guard exercises.equipment.canName(name) else { return nil }
        let created = CreatedEquipment(name: name, property: property)
        exercises = exercises.addingEquipment(created)
        do {
            try await store?.save(created)
        } catch {
            Logger.session.error("The created equipment didn't save: \(error)")
        }
        return created.id
    }

    /// Gives the created piece `id` the name `name`, as Create names it, and `property`,
    /// everywhere it is named; nothing for a name that is empty or another piece's, or when
    /// neither changes. Every workout's rows of an exercise using it read the change at once: a
    /// weight to plan with weight on, none with it off; a row keeps a weight it stored.
    public func editEquipment(
        _ id: Equipment,
        name: String,
        property: EquipmentProperty?,
        weightUnit: WeightUnit,
    ) async {
        let name = EquipmentList.createdName(from: name)
        guard let stored = exercises.equipment.created(id),
              exercises.equipment.canName(name, besides: id)
        else { return }
        var edited = stored
        edited.name = name
        edited.property = property
        guard edited != stored else { return }
        await changeExercises(
            weightUnit: weightUnit,
            storing: { try await $0.save(edited) },
            listing: { $0.addingEquipment(edited) },
        )
    }

    /// Deletes the created piece `id`, taking it off every exercise that uses it, so every
    /// workout's rows read without it, and off Add exercise's filter. Returns whether it is gone:
    /// false when the store failed and the piece stays.
    @discardableResult
    public func deleteEquipment(_ id: Equipment, weightUnit: WeightUnit) async -> Bool {
        await changeExercises(
            weightUnit: weightUnit,
            storing: { try await $0.deleteEquipment(id) },
            listing: { $0.removingEquipment(id) },
        )
        addExerciseFilter = addExerciseFilter.pruned(to: exercises.equipment)
        return !exercises.equipment.contains(id)
    }

    /// Saves an exercise's new settings: a created one's own, a built-in's as its customization,
    /// stored apart from the catalog. Every workout's rows of it read them at once, keeping
    /// their sets, reps or time, and weight. A created exercise's automatic rest follows its new
    /// groups; a built-in's stays by its kind of lift. Either set to Stretch rests none.
    public func customize(
        _ id: Exercise.ID,
        to settings: ExerciseSettings,
        weightUnit: WeightUnit,
    ) async {
        let settings = exercises.keepingUnlisted(settings, of: id)
        let created = exercises.created(id: id).map { created in
            var created = created
            created.settings = settings
            return created
        }
        let shipped = exercises.original(id: id)
        await changeExercises(
            weightUnit: weightUnit,
            storing: { store in
                if let created {
                    try await store.save(created)
                } else if let shipped {
                    try await store.save(Customization(of: shipped, to: settings))
                }
            },
            listing: { $0.customizing(id, to: settings) },
        )
    }

    /// Saves `note` as the exercise `id`'s, its own words for every workout: a created one's
    /// with its settings, a built-in's beside its customization. Every workout's rows of it read
    /// it at once, a count or rest under way kept. It waits for a change under way, then reads
    /// the exercise as that left it.
    public func setNote(_ note: String, of id: Exercise.ID, weightUnit: WeightUnit) async {
        await changeExercises(
            weightUnit: weightUnit,
            storing: { store in
                if var created = exercises.created(id: id) {
                    created.note = note
                    try await store.save(created)
                } else {
                    try await store.saveNote(note, ofBuiltIn: id)
                }
            },
            listing: { $0.noting(id, note) },
        )
    }

    /// Returns once no switch or exercise change is under way, resumed as the last one ends,
    /// never by polling. Another waiting may take the turn first, so it waits again then.
    func afterSwitching() async {
        while isSwitching {
            await withCheckedContinuation { switchEndWaiters.append($0) }
        }
    }

    /// Resumes every `afterSwitching()` waiting, as a switch or exercise change ends.
    func endSwitchWaits() {
        let waiting = switchEndWaiters
        switchEndWaiters = []
        waiting.forEach { $0.resume() }
    }

    /// Puts the built-in `id` back as it shipped, in every workout that uses it; the rows keep
    /// their numbers.
    public func clearCustomizations(_ id: Exercise.ID, weightUnit: WeightUnit) async {
        await changeExercises(
            weightUnit: weightUnit,
            storing: { try await $0.clearCustomizations(id) },
            listing: { $0.clearingCustomizations(id) },
        )
    }

    /// Deletes a created exercise, and its rows from every workout that uses it, once `ready`
    /// has returned: the beats a screen plays first, while its rows still show. From the call
    /// until the delete is stored or refused, it is deleting (`isDeleting(_:)`), so none of its
    /// rows opens a sheet and it can't be picked: a row tapped in the beats opened on a form
    /// for an exercise going, and a pick added a row the delete then took.
    public func deleteExercise(
        _ id: Exercise.ID,
        weightUnit: WeightUnit,
        once ready: () async -> Void = { },
    ) async {
        deleting.insert(id)
        defer { deleting.remove(id) }
        await ready()
        await changeExercises(
            weightUnit: weightUnit,
            storing: { try await $0.deleteExercise(id) },
            listing: { $0.removing(id) },
        )
    }

    /// Whether `id`'s delete is confirmed and not yet stored: it is still listed, and its rows
    /// still show, but it can't be picked.
    public func isDeleting(_ id: Exercise.ID) -> Bool {
        deleting.contains(id)
    }

    /// Whether the open workout has the row `row`, of an exercise not being deleted: the only
    /// rows whose sheet can open.
    func canOpenSheet(of row: WorkoutExercise.ID) -> Bool {
        current.exercises.contains { $0.id == row && !deleting.contains($0.exercise.id) }
    }

    /// Whether the open workout has a row of `id`: the workout a delete's question names first.
    public func openWorkoutUses(_ id: Exercise.ID) -> Bool {
        current.exercises.contains { $0.exercise.id == id }
    }

    /// The workouts with a row of `id`, the latest opened or edited first.
    public func workouts(using id: Exercise.ID) -> [Workout] {
        recent.filter { workout in workout.exercises.contains { $0.exercise.id == id } }
    }

    /// Lets every edit to the open workout land, then stores `change` to the exercises,
    /// and reads the open workout and the saved ones back, so each shows what it did to their
    /// rows. The list takes `listing` only once the change is stored, so a refused or failed
    /// change shows nowhere, and a form on the exercise stays up while it saves. Waits for a
    /// switch or exercise change under way rather than being dropped, since a change dropped is
    /// the person's words or settings lost, and holds off Start and a switch while it runs. With
    /// no store, nothing changes. The workout screen showing stores the open workout's edit as
    /// it shows it (`ShownScreen.show`), so it never draws the edit's count on the workout
    /// before it.
    func changeExercises(
        weightUnit: WeightUnit,
        storing change: (Store) async throws -> Void,
        listing: (ExerciseList) -> ExerciseList,
    ) async {
        await afterSwitching()
        guard let store else { return }
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        do {
            try await change(store)
            exercises = listing(exercises)
            // Gone only if it was left with nothing: it reads as that, under its id. An edit
            // like any other, so a count whose set's measure it flips goes, and the one due
            // after it begins, unless the screen is on its way to a set as it is stored.
            let edited = try await store.workout(current.id, weightUnit: weightUnit)
                ?? Workout(id: current.id, name: current.name)
            let storing = { self.send(.edited(edited, isOnTheWay: self.isScreenOnTheWay)) }
            if let shownScreen {
                shownScreen.show(edited, storing)
            } else {
                storing()
            }
        } catch {
            Logger.session.error("The exercise change didn't save: \(error)")
        }
        await refreshRecent(weightUnit: weightUnit)
    }
}
