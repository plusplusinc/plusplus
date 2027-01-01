import Foundation
import OSLog
import WorkoutStore

extension AppSession {
    /// Adds a created exercise to the list at once, and returns it once it is stored, so a
    /// workout save that names it always lands after it: await this before adding its row.
    /// A save the store refuses is made again (`StoreWrites`), the exercise usable meanwhile.
    public func create(_ created: CreatedExercise) async -> Exercise {
        exercises = exercises.adding(created)
        await writes.land(.saving(created))
        return exercises.exercise(id: created.id)
            ?? Exercise(created: created, equipment: exercises.equipment)
    }

    /// Adds a piece of equipment named `name`, as Create names it
    /// (`EquipmentList.createdName(from:)`), to the list at once, and returns it once it is
    /// stored, so an exercise save that checks it lands after it; nil, adding nothing, for a
    /// name that is empty or another piece's. Its weights read in `ownUnit`, or in the app's
    /// for nil. A save the store refuses is made again (`StoreWrites`), the piece usable
    /// meanwhile.
    public func createEquipment(
        named name: String,
        property: EquipmentProperty? = nil,
        ownUnit: WeightUnit? = nil,
    ) async -> Equipment? {
        let name = EquipmentList.createdName(from: name)
        guard exercises.equipment.canName(name) else { return nil }
        let created = CreatedEquipment(name: name, property: property, weightUnit: ownUnit)
        exercises = exercises.addingEquipment(created)
        await writes.land(.saving(created))
        return created.id
    }

    /// Gives the created piece `id` the name `name`, as Create names it, `property`, and
    /// `ownUnit`, nil for the app's, everywhere it is named; nothing for a name that is empty or
    /// another piece's, or when none changes. Every workout's rows of an exercise using it read
    /// the change at once: a weight to plan with weight on, none with it off, in its unit; a row
    /// keeps a weight it stored. The piece is read again in its turn, so one a change ahead
    /// deleted stays deleted.
    public func editEquipment(
        _ id: Equipment,
        name: String,
        property: EquipmentProperty?,
        ownUnit: WeightUnit? = nil,
        weightUnit: WeightUnit,
    ) async {
        let name = EquipmentList.createdName(from: name)
        // Checked now as well, so an edit that changes nothing sends no change at all.
        let edit = { self.editing(id, name: name, property: property, ownUnit: ownUnit) }
        guard edit() != nil else { return }
        var edited: CreatedEquipment?
        await changeExercises(
            weightUnit: weightUnit,
            storing: {
                edited = edit()
                return edited.map(StoreWrite.saving)
            },
            listing: { list in edited.map(list.addingEquipment) ?? list },
        )
    }

    /// The created piece `id` as named `name` with `property` and `ownUnit`; nil when it is gone,
    /// the name is another piece's, or none changes.
    private func editing(
        _ id: Equipment,
        name: String,
        property: EquipmentProperty?,
        ownUnit: WeightUnit?,
    ) -> CreatedEquipment? {
        guard let stored = exercises.equipment.created(id),
              exercises.equipment.canName(name, besides: id)
        else { return nil }
        var edited = stored
        edited.name = name
        edited.property = property
        edited.weightUnit = ownUnit
        return edited == stored ? nil : edited
    }

    /// Weighs the built-in `piece` in `ownUnit`, or in the app's for nil: every workout's rows
    /// of an exercise that holds its weight in it read so at once, each weight as it was stored.
    public func setWeightUnit(
        _ ownUnit: WeightUnit?,
        ofBuiltIn piece: Equipment,
        weightUnit: WeightUnit,
    ) async {
        guard exercises.equipment.ownWeightUnit(of: piece) != ownUnit else { return }
        await changeExercises(
            weightUnit: weightUnit,
            storing: {
                .save(.equipment(piece.rawValue)) { try await $0.save(ownUnit, ofBuiltIn: piece) }
            },
            listing: { $0.weighing(piece, in: ownUnit) },
        )
    }

    /// Reads every weight in `unit`, the app's, but on equipment with a unit of its own: the open
    /// workout, a workout session in progress, the saved ones, and Log. The unit is the app's to
    /// keep, and each weight stays as it was stored, so it is no edit: nothing is saved, and the
    /// workout launch picked is still untouched. Nothing when the list is in it already, as at
    /// each return to the app.
    public func useWeightUnit(_ unit: WeightUnit) async {
        await afterSwitching()
        guard exercises.equipment.appWeightUnit != unit else { return }
        exercises = exercises.weighing(in: unit)
        let shown = current.weighed(as: exercises)
        let showing = {
            self.current = shown
            self.onWorkoutChange.forEach { $0(nil) }
        }
        show(shown, showing)
        await refreshRecent(weightUnit: unit)
    }

    /// Deletes the created piece `id`, taking it off every exercise that uses it, so every
    /// workout's rows read without it, and off Add exercise's filter. Returns whether it is gone:
    /// false with no store.
    @discardableResult
    public func deleteEquipment(_ id: Equipment, weightUnit: WeightUnit) async -> Bool {
        await changeExercises(
            weightUnit: weightUnit,
            storing: { .delete(.equipment(id.rawValue)) },
            listing: { $0.removingEquipment(id) },
        )
        addExerciseFilter = addExerciseFilter.pruned(to: exercises.equipment)
        return !exercises.equipment.contains(id)
    }

    /// Saves an exercise's new settings: a created one's own, a built-in's as its customization,
    /// stored apart from the catalog. Every workout's rows of it read them at once, keeping
    /// their sets, target, and weight. A created exercise's automatic rest follows its new
    /// groups; a built-in's stays by its kind of lift. Either set to Stretch rests none. Like a
    /// note, it reads the exercise as a change ahead of it left it: its note kept, and nothing
    /// stored for one deleted.
    public func customize(
        _ id: Exercise.ID,
        to settings: ExerciseSettings,
        weightUnit: WeightUnit,
    ) async {
        // Set in the turn, and listed as it was stored.
        var kept = settings
        await changeExercises(
            weightUnit: weightUnit,
            storing: {
                kept = exercises.keepingUnlisted(settings, of: id)
                if var created = exercises.created(id: id) {
                    created.settings = kept
                    return .saving(created)
                }
                return exercises.original(id: id)
                    .map { .saving(Customization(of: $0, to: kept)) }
            },
            listing: { $0.customizing(id, to: kept) },
        )
    }

    /// Saves `note` as the exercise `id`'s, its own words for every workout: a created one's
    /// with its settings, a built-in's beside its customization. Every workout's rows of it read
    /// it at once, a count or rest under way kept. It waits for a change under way, then reads
    /// the exercise as that left it.
    public func setNote(_ note: String, of id: Exercise.ID, weightUnit: WeightUnit) async {
        await changeExercises(
            weightUnit: weightUnit,
            storing: {
                if var created = exercises.created(id: id) {
                    created.note = note
                    return .saving(created)
                }
                return .save(.note(id)) { try await $0.saveNote(note, ofBuiltIn: id) }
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
            storing: {
                exercises.original(id: id).map { _ in
                    .save(.customization(id)) { try await $0.clearCustomizations(id) }
                }
            },
            listing: { $0.clearingCustomizations(id) },
        )
    }

    /// Deletes a created exercise, and its rows from every workout that uses it, once `ready`
    /// has returned: the beats a screen plays first, while its rows still show. From the call
    /// until the store has answered the delete, it is deleting (`isDeleting(_:)`), so none of its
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
            storing: {
                lastNumbers.forget(id)
                comments[id] = nil
                commentDrafts[id] = nil
                return .delete(.exercise(id))
            },
            listing: { $0.removing(id) },
        )
    }

    /// Whether `id`'s delete is confirmed and not yet stored: it is still listed, and its rows
    /// still show, but it can't be picked.
    public func isDeleting(_ id: Exercise.ID) -> Bool {
        deleting.contains(id)
    }

    /// Whether the open workout shows the row `row`, of an exercise not being deleted: the only
    /// rows whose sheet can open.
    func canOpenSheet(of row: WorkoutExercise.ID) -> Bool {
        (parts?.shown.workout ?? current).exercises
            .contains { $0.id == row && !deleting.contains($0.exercise.id) }
    }

    /// Whether the open workout has a row of `id`: the workout a delete's question names first.
    public func openWorkoutUses(_ id: Exercise.ID) -> Bool {
        current.exercises.contains { $0.exercise.id == id }
    }

    /// The workouts with a row of `id`, in alphabetical order.
    public func workouts(using id: Exercise.ID) -> [Workout] {
        listed.filter { workout in workout.exercises.contains { $0.exercise.id == id } }
    }

    /// Lets every edit to the open workout land, then stores the write `change` gives, if any, to
    /// the exercises, and reads the open workout and the saved ones back, so each shows what it
    /// did to their rows; an edit made while it runs lands first and is in what is read. `storing`
    /// reads the list in its turn, so it sees what a change ahead left. The list takes `listing`
    /// once the store has answered, so a form on the exercise stays up while it saves; a write it
    /// refused shows as if stored, and is made again (`StoreWrites`). Waits for a switch or
    /// exercise change under way rather than being dropped, since a change dropped is the
    /// person's words or settings lost, and holds off Start and a switch while it runs. With no
    /// store, nothing changes. The workout screen showing stores the open workout's edit as it
    /// shows it (`ShownScreen.show`), so it never draws the edit's count on the workout before it.
    func changeExercises(
        weightUnit: WeightUnit,
        storing change: () -> StoreWrite?,
        listing: (ExerciseList) -> ExerciseList,
    ) async {
        await afterSwitching()
        guard let store else { return }
        isSwitching = true
        defer { isSwitching = false }
        await finishSaving()
        if let write = change() {
            await writes.land(write)
        }
        exercises = listing(exercises)
        // An edit made meanwhile, as a ruler coasting, reached only `current`: it lands, and
        // the workout is read again until none came in during the read.
        var landed: Workout
        var shown: Workout
        repeat {
            await finishSaving()
            landed = current
            shown = await reread(landed, from: store, weightUnit: weightUnit)
        } while current != landed
        // An edit like any other, so a count whose set's measure it flips goes, and the one due
        // after it begins, unless the screen is on its way to a set as it is stored.
        let storing = { self.send(.edited(shown, isOnTheWay: self.isScreenOnTheWay)) }
        show(shown, storing)
        await refreshRecent(weightUnit: weightUnit)
    }

    /// Has the screen showing the open workout, if one does, take `workout`, and makes `change`.
    func show(_ workout: Workout, _ change: @escaping () -> Void) {
        if let shownScreen {
            shownScreen.show(workout, change)
        } else {
            change()
        }
    }

    /// `workout`, the open one, its edits landed, read back through the exercises as they are now:
    /// from the store, or, where it lacks a write or can't be read, from what the session has.
    private func reread(
        _ workout: Workout,
        from store: Store,
        weightUnit: WeightUnit,
    ) async -> Workout {
        guard writes.waiting.isEmpty else { return workout.read(as: exercises) }
        do {
            // Gone only if it was left with nothing: it reads as that, under its id.
            return try await store.workout(workout.id, weightUnit: weightUnit)
                ?? Workout(id: workout.id, name: workout.name)
        } catch {
            Logger.session.error("The workout didn't load after an exercise change: \(error)")
            return workout.read(as: exercises)
        }
    }
}

extension StoreWrite {
    fileprivate static func saving(_ created: CreatedExercise) -> Self {
        .save(.exercise(created.id)) { try await $0.save(created) }
    }

    fileprivate static func saving(_ created: CreatedEquipment) -> Self {
        .save(.equipment(created.id.rawValue)) { try await $0.save(created) }
    }

    fileprivate static func saving(_ customization: Customization) -> Self {
        .save(.customization(customization.exerciseID)) { try await $0.save(customization) }
    }
}
