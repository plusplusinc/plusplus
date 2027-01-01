extension ExerciseList {
    /// The progressions the exercise `id` is in, A to Z by name.
    public func progressions(with id: Exercise.ID) -> [Progression] {
        progressions.filter { $0.exercises.contains { $0.id == id } }
    }

    /// The exercises of `progression` that pass `filter`'s Level, the one filter it has, which
    /// leaves them in its order.
    public func shown(of progression: Progression, by filter: ExerciseFilter) -> [Exercise] {
        progression.exercises.filter { passesLevel($0, in: filter) }
    }

    /// Every progression, A to Z by name: the app's `shipped`, each with the created exercises
    /// whose names hold its own.
    func readProgressions(shipped: [Progression.Shipped] = Progression.shipped) -> [Progression] {
        let followers = followers
        return shipped.map {
            Progression(
                id: $0.id,
                name: $0.name,
                exercises: members(shipped: $0.order, followers: followers),
            )
        }.alphabetical(by: \.name)
    }

    /// The exercises in a progression, easiest first. A created one is right after the built-in
    /// its name holds (`namesake(of:among:)`), A to Z among several: Push-up, Depth pushup,
    /// Decline push-up.
    private func members(
        shipped: [Exercise.ID],
        followers: [Exercise.ID: [Exercise]],
    ) -> [Exercise] {
        shipped.compactMap(exercise(id:)).flatMap { [$0] + followers[$0.id, default: []] }
    }

    /// The created exercises by the id of their namesake, A to Z.
    private var followers: [Exercise.ID: [Exercise]] {
        let created = all.filter { created(id: $0.id) != nil }
        guard !created.isEmpty else { return [:] }
        let namesakes = namesakes
        return Dictionary(grouping: created) { namesake(of: $0, among: namesakes)?.id ?? "" }
    }
}
