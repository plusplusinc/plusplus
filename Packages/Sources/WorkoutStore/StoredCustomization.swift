import Foundation

typealias StoredCustomization = StoreSchemaV23.StoredCustomization

extension Customization {
    /// No change to `shipped`, its settings held as it shipped: what a row kept for a note alone
    /// stores, so whatever reads its settings without `changed` reads the built-in's own.
    init(unchanged shipped: Exercise) {
        self.init(exerciseID: shipped.id, settings: shipped.settings, changed: [])
    }
}

extension StoredCustomization {
    /// The customization as set. A setting this build can't read, from a newer version (an
    /// unknown kind or measure, or muscle groups none of which it knows), reads as shipped; an
    /// unknown group beside known ones is left out of its set. Equipment is read whole: the list
    /// leaves out pieces it doesn't have (`Customization.keeping(_:)`).
    var customization: Customization {
        var changed = Set<Customization.Setting>(stored: changed)
        let groups = Set<MuscleGroup>(stored: muscleGroups)
        if groups.isEmpty != muscleGroups.isEmpty {
            changed.remove(.muscleGroups)
        }
        let equipment = Set<Equipment>(stored: equipment)
        let kind = ExerciseKind(rawValue: kind)
        if kind == nil {
            changed.remove(.kind)
        }
        let measure = Measure(rawValue: measure)
        if measure == nil {
            changed.remove(.measure)
        }
        return Customization(
            exerciseID: exerciseID,
            settings: ExerciseSettings(
                name: name,
                muscleGroups: groups,
                equipment: equipment,
                kind: kind ?? .strength,
                measure: measure ?? .reps,
                isPerSide: isPerSide,
            ),
            changed: changed,
        )
    }

    /// Whether it changes nothing and has no note, so nothing is left to keep it for.
    var holdsNothing: Bool {
        changed.isEmpty && note.trimmedNote.isEmpty
    }

    /// Sets only the fields that changed, so an unchanged customization stays clean. A kind, a
    /// measure, or muscle groups this build can't read stay as a newer version stored them, and
    /// marked changed, until that setting is changed here; a group it can't read stays beside
    /// those chosen here, unless none is.
    func write(_ customization: Customization, at date: Date) {
        let settings = customization.settings
        let marked = Set<Customization.Setting>(stored: changed)
        // Compared as they show: a setting this build can't read shows as shipped.
        let shipped = Exercise.builtIn(id: exerciseID)?.settings ?? settings
        let (old, new) = (
            self.customization.applied(to: shipped),
            customization.applied(to: shipped),
        )
        var kept = Set<Customization.Setting>()
        if marked.contains(.kind), ExerciseKind(rawValue: kind) == nil, old.kind == new.kind {
            kept.insert(.kind)
        }
        if marked.contains(.measure), Measure(rawValue: measure) == nil,
           old.measure == new.measure
        {
            kept.insert(.measure)
        }
        var groups = settings.muscleGroups.stored
        if marked.contains(.muscleGroups), !Set<MuscleGroup>.unread(in: muscleGroups).isEmpty {
            if old.muscleGroups == new.muscleGroups {
                groups = muscleGroups
                kept.insert(.muscleGroups)
            } else if !new.muscleGroups.isEmpty {
                groups = new.muscleGroups.stored(over: muscleGroups)
                kept.insert(.muscleGroups)
            }
        }
        let writes = [
            update(\.changed, to: customization.changed.union(kept).stored(over: changed)),
            update(\.name, to: settings.name),
            update(\.muscleGroups, to: groups),
            update(\.equipment, to: settings.equipment.stored),
            !kept.contains(.kind) && update(\.kind, to: settings.kind.rawValue),
            !kept.contains(.measure) && update(\.measure, to: settings.measure.rawValue),
            update(\.isPerSide, to: settings.isPerSide),
        ]
        if writes.contains(true) {
            editedAt = date
        }
    }
}
