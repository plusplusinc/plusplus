import Session
import SwiftUI
import WorkoutStore

/// An exercise's Customize form (`ExerciseForm`) wired to the session, as a workout row's
/// Customize… (and its sheet after Create) and Add exercise's hold menu push it. Each change is
/// stored as made: a created exercise's as its own, with Delete handed to the host, which
/// removes it and its rows, closing what shows the form first
/// (`WorkoutScreen.deleteExercise(_:closing:)`); a built-in's apart from the catalog, with
/// Clear customizations putting it back as it shipped. Nothing shows for an id the list no
/// longer has.
struct CustomizeScreen: View {
    let id: Exercise.ID
    let session: AppSession
    let namer: WorkoutNamer
    /// Runs once each change has reached the store.
    var onStored: () -> Void = { }
    /// Deletes the created exercise, from the confirming tap.
    let onDelete: () async -> Void
    /// Opens with the name selected to type over, as after a Create with nothing typed.
    var focusesName = false

    @Environment(\.weightUnit) private var weightUnit

    var body: some View {
        let usedIn = session.workouts(using: id).map(namer.listedName(of:))
        if let exercise = session.exercises.exercise(id: id) {
            ExerciseForm(
                customizing: id,
                settings: exercise.settings,
                exercises: session.exercises,
                usedIn: usedIn,
                onSave: { settings in
                    await session.customize(id, to: settings, weightUnit: weightUnit)
                    onStored()
                },
                ending: ending,
                equipmentEditing: EquipmentEditing(
                    create: { settings in
                        await session.createEquipment(
                            named: settings.name,
                            property: settings.property,
                            ownUnit: settings.weightUnit,
                        )
                    },
                    edit: { piece, settings in
                        await edit(piece, to: settings)
                        onStored()
                    },
                    delete: { piece in
                        let deleted = await session.deleteEquipment(piece, weightUnit: weightUnit)
                        onStored()
                        return deleted
                    },
                ),
                progressionEditing: ProgressionEditing(
                    change: {
                        session.change($0)
                        return session.exercises
                    },
                    create: session.create,
                ),
                focusesName: focusesName,
            )
            // The workouts Used in and Delete's question count, as stored now.
            .task { await session.refreshRecent(weightUnit: weightUnit) }
            // Whether Delete's question names them.
            .task { await session.readComments(on: id) }
        }
    }

    /// A built-in has only its unit to change.
    private func edit(_ piece: Equipment, to settings: EquipmentSettings) async {
        if piece.isCreated {
            await session.editEquipment(
                piece,
                name: settings.name,
                property: settings.property,
                ownUnit: settings.weightUnit,
                weightUnit: weightUnit,
            )
        } else {
            await session.setWeightUnit(
                settings.weightUnit,
                ofBuiltIn: piece,
                weightUnit: weightUnit,
            )
        }
    }

    /// Delete for a created exercise; Clear customizations for a built-in, back to how it
    /// shipped.
    private var ending: ExerciseForm.Ending {
        if let original = session.exercises.original(id: id) {
            .clear(original: original.settings) {
                await session.clearCustomizations(id, weightUnit: weightUnit)
                onStored()
            }
        } else {
            .delete(question: session.deleteQuestion(for: id), onDelete)
        }
    }
}
