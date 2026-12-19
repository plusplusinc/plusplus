import Foundation
import SwiftData

typealias StoredExercise = StoreSchemaV23.StoredExercise

extension StoredExercise {
    /// The exercise as set, or nil for a measure this build doesn't know, or muscle groups none of
    /// which it knows, from a newer version: left out of the list rather than read as something
    /// else. None stored at all is an exercise that works none. An unknown group or piece of
    /// equipment beside known ones is left out of its set; an unknown kind reads Strength, which
    /// changes no number.
    var created: CreatedExercise? {
        let groups = Set<MuscleGroup>(stored: muscleGroups)
        guard groups.isEmpty == muscleGroups.isEmpty,
              let measure = Measure(rawValue: measure) else { return nil }
        return CreatedExercise(
            id: id,
            name: name,
            muscleGroups: groups,
            equipment: Set(stored: equipment),
            kind: ExerciseKind(rawValue: kind) ?? .strength,
            measure: measure,
            isPerSide: isPerSide,
            createdAt: createdAt,
            note: note.trimmedNote,
        )
    }

    /// Sets only the fields that changed, so an unchanged exercise stays clean. A kind this build
    /// can't read, which reads Strength, stays as a newer version stored it until another kind
    /// is chosen here.
    func write(_ created: CreatedExercise) {
        update(\.name, to: created.name)
        update(\.muscleGroups, to: created.muscleGroups.stored)
        update(\.equipment, to: created.equipment.stored)
        if ExerciseKind(rawValue: kind) != nil || created.kind != .strength {
            update(\.kind, to: created.kind.rawValue)
        }
        update(\.measure, to: created.measure.rawValue)
        update(\.isPerSide, to: created.isPerSide)
        update(\.createdAt, to: created.createdAt)
        update(\.note, to: created.note.trimmedNote)
    }
}
