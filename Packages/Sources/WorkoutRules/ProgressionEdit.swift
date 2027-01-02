import Foundation

/// A change someone makes to the progressions (`ExerciseList.making(_:at:)`).
public enum ProgressionEdit: Equatable, Sendable {
    /// Makes a progression of an exercise and one that goes with it, the lower Level first; the
    /// first one first where neither is lower. Two start one: none is ever made of one exercise.
    case start(Exercise.ID, with: Exercise.ID)
    /// Puts an exercise in before the first there of a higher Level, else last.
    case add(Exercise.ID, to: Progression.ID)
    /// Takes an exercise out of one progression. Someone's own left with none is deleted.
    case remove(Exercise.ID, from: Progression.ID)
    /// Puts its exercises in this order.
    case reorder(Progression.ID, to: [Exercise.ID])
    /// Names one someone made, which keeps that name whatever joins it.
    case rename(Progression.ID, to: String)
    /// Deletes one someone made; its exercises stay.
    case delete(Progression.ID)
    /// Puts one of the app's back as it comes.
    case clear(Progression.ID)
    /// Puts a built-in back in those of the app's it comes in, and takes it out of those of the
    /// app's it was added to, the rest of their order and someone's own as they left them: the
    /// progressions' part of clearing its customizations.
    case restore(Exercise.ID)

    /// The exercises it puts in a progression.
    var added: [Exercise.ID] {
        switch self {
        case let .start(one, other): [one, other]
        case let .add(added, _): [added]
        case .remove, .reorder, .rename, .delete, .clear, .restore: []
        }
    }
}

extension ExerciseList {
    /// The list with `edit` made; as it is where the edit changes nothing, or names an exercise
    /// or a progression the list doesn't have.
    public func making(_ edit: ProgressionEdit, at now: Date = .now) -> Self {
        switch edit {
        case let .start(one, other):
            return starting(one, with: other, at: now)
        case let .add(added, id):
            return adding(added, to: id, at: now)
        case let .remove(removed, id):
            return changing(id, at: now) { change, _ in
                change.order.removeAll { $0 == removed }
                // Nothing puts it back in someone's own.
                if change.isBuiltIn {
                    change.removed.insert(removed)
                }
            }
        case let .reorder(id, order):
            return changing(id, at: now) { change, _ in
                guard order.sorted() == change.order.sorted() else { return }
                change.order = order
            }
        case let .rename(id, name):
            guard canNameProgression(name, besides: id) else { return self }
            return changing(id, at: now) { change, _ in
                guard !change.isBuiltIn else { return }
                change.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
            }
        case let .delete(id):
            return dropping(id, isBuiltIn: false)
        case let .clear(id):
            return dropping(id, isBuiltIn: true)
        case let .restore(id):
            return isMovedAmongProgressions(id) ? restoring(id) : self
        }
    }

    /// Whether the built-in `id` is out of one of the app's progressions it comes in, or in one
    /// it was added to, which clearing its customizations puts back.
    public func isMovedAmongProgressions(_ id: Exercise.ID) -> Bool {
        original(id: id) != nil && Progression.shipped.contains { shipped in
            progression(id: shipped.id)?.exercises.contains { $0.id == id }
                != shipped.order.contains(id)
        }
    }

    private func restoring(_ id: Exercise.ID) -> Self {
        let changes = progressionChanges.filter(\.value.isBuiltIn).mapValues { change in
            var change = change
            // Once it isn't taken out, reading the progression puts it where it comes.
            change.removed.remove(id)
            if Progression.shipped.first(where: { $0.id == change.id })?.order
                .contains(id) != true
            {
                change.order.removeAll { $0 == id }
            }
            return change
        }
        return with(progressionChanges: progressionChanges.merging(changes) { $1 })
            .settling(changes.keys)
    }

    private func dropping(_ id: Progression.ID, isBuiltIn: Bool) -> Self {
        with(progressionChanges: progressionChanges.filter {
            $0.key != id || $0.value.isBuiltIn != isBuiltIn
        })
    }

    private func starting(_ one: Exercise.ID, with other: Exercise.ID, at now: Date) -> Self {
        guard one != other, let first = exercise(id: one), let second = exercise(id: other)
        else { return self }
        var order = [one, other]
        if let level = level(of: first), let easier = self.level(of: second), easier < level {
            order = [other, one]
        }
        let id = Progression.idPrefix + UUID().uuidString.lowercased()
        let started = ProgressionChange(id: id, order: order, createdAt: now)
        return with(progressionChanges: progressionChanges.merging([id: started]) { $1 })
    }

    private func adding(_ added: Exercise.ID, to id: Progression.ID, at now: Date) -> Self {
        guard let exercise = exercise(id: added) else { return self }
        // One its name alone put there is there for good from now on, whatever its name.
        let isPinned = created(id: added) != nil
            && progressionChanges[id]?.order.contains(added) != true
        return changing(id, at: now, keeping: isPinned) { change, exercises in
            guard !change.order.contains(added) else { return }
            change.order.insert(added, at: place(of: exercise, among: exercises))
            change.removed.remove(added)
        }
    }

    /// Whether `name` can name the progression `id`: something is typed, and no other has that
    /// name, by the one rule for a taken name (`isName(_:among:)`).
    public func canNameProgression(_ name: String, besides id: Progression.ID) -> Bool {
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return !typed.isEmpty
            && !isName(typed, among: progressions.filter { $0.id != id }.map(\.name))
    }

    /// Where `exercise` joins a progression's `exercises`: before the first of a higher Level, else
    /// last. Theirs are a built-in's own or by name (`ratedLevel(of:among:)`), never the one a
    /// created exercise has from its place here: one put first, ahead of a Ring dip, stays ahead of
    /// an easier exercise added.
    private func place(of exercise: Exercise, among exercises: [Exercise]) -> Int {
        guard let level = level(of: exercise) else { return exercises.endIndex }
        let namesakes = namesakes
        return exercises.firstIndex { other in
            ratedLevel(of: other, among: namesakes).map { $0 > level } ?? false
        } ?? exercises.endIndex
    }

    /// The list with the progression `id` changed by `edit`, from its exercises as they show; as it
    /// is where that changes nothing, unless it `keepsOrder`, which records those it shows. A
    /// change that comes to nothing isn't kept (`settling(_:)`).
    private func changing(
        _ id: Progression.ID,
        at now: Date,
        keeping keepsOrder: Bool = false,
        _ edit: (inout ProgressionChange, [Exercise]) -> Void,
    ) -> Self {
        guard let progression = progression(id: id) else { return self }
        var change = progressionChanges[id] ?? ProgressionChange(id: id, order: [], createdAt: now)
        change.order = progression.exercises.map(\.id)
        let shown = change
        edit(&change, progression.exercises)
        guard keepsOrder || change != shown else { return self }
        var changes = progressionChanges
        changes[id] = change
        return with(progressionChanges: changes).settling([id])
    }

    /// The list without the exercise `id` in any progression, as it is deleted.
    package func takingOutOfProgressions(_ id: Exercise.ID) -> Self {
        let held = progressionChanges.filter {
            $0.value.order.contains(id) || $0.value.removed.contains(id)
        }
        guard !held.isEmpty else { return self }
        let changes = progressionChanges.merging(held.mapValues { change in
            var change = change
            change.order.removeAll { $0 == id }
            change.removed.remove(id)
            return change
        }) { $1 }
        return with(progressionChanges: changes).settling(held.keys)
    }

    /// The list without the changes to `ids` that come to nothing: someone's own with no exercise
    /// left, and one of the app's that reads as it comes, which a later version can then change
    /// whole. One holding an exercise someone created is kept even so: its name puts it there
    /// today, and it stays once renamed.
    private func settling(_ ids: some Sequence<Progression.ID>) -> Self {
        let nothing = ids.filter { id in
            guard let change = progressionChanges[id] else { return false }
            return change.isBuiltIn
                ? progression(id: id)?.isChanged == false
                && !change.order.contains { created(id: $0) != nil }
                : change.order.isEmpty
        }
        guard !nothing.isEmpty else { return self }
        return with(progressionChanges: progressionChanges.filter { !nothing.contains($0.key) })
    }
}
