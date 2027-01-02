extension ExerciseList {
    public func progression(id: Progression.ID) -> Progression? {
        progressions.first { $0.id == id }
    }

    /// The progressions the exercise `id` is in, A to Z by name.
    public func progressions(with id: Exercise.ID) -> [Progression] {
        progressions.filter { $0.exercises.contains { $0.id == id } }
    }

    /// The names of those the exercise `id` is in as a line of text, "Explosive push-ups,
    /// push-ups", or nil for none: one of the app's lowercased after the first, as a built-in
    /// piece of equipment is (`EquipmentList.line(of:dumbbells:)`), and one someone made as it is.
    public func progressionLine(of id: Exercise.ID) -> String? {
        let names = progressions(with: id).enumerated().map { index, progression in
            index > 0 && progression.isBuiltIn ? progression.name.lowercased() : progression.name
        }
        return names.isEmpty ? nil : names.joined(separator: ", ")
    }

    /// The exercises of `progression` that pass `filter`'s Level, the one filter it has, which
    /// leaves them in its order.
    public func shown(of progression: Progression, by filter: ExerciseFilter) -> [Exercise] {
        progression.exercises.filter { passesLevel($0, in: filter) }
    }

    /// `filter` once `edit` has been made to this list as the exercise `current` is being swapped:
    /// Level goes off where it would hide an exercise the edit put in a progression, since a card
    /// without what was added to it reads as an add that failed, and once `current` is in none,
    /// where Level isn't there to turn off.
    public func filter(
        _ filter: ExerciseFilter,
        after edit: ProgressionEdit,
        swapping current: Exercise.ID,
    ) -> ExerciseFilter {
        let isHiding = edit.added.compactMap(exercise(id:))
            .contains { !passesLevel($0, in: filter) }
        guard isHiding || progressions(with: current).isEmpty else { return filter }
        var filter = filter
        filter.level = Level.scale
        return filter
    }

    /// The filter Add to progression opens with for `exercise`: its muscle groups, or none where
    /// no progression would show.
    public func progressionFilter(openingFor exercise: Exercise) -> ExerciseFilter {
        let filter = ExerciseFilter(muscleGroups: groups(of: exercise))
        return progressions(by: filter, matching: "").isEmpty ? ExerciseFilter() : filter
    }

    /// The progressions named by `query`, A to Z, with an exercise that mainly works one of
    /// `filter`'s muscle groups. While the filter `isAsOpened`, a search looks past it
    /// (`ExerciseFilter.inForce`).
    public func progressions(
        by filter: ExerciseFilter,
        matching query: String,
        isAsOpened: Bool = false,
    ) -> [Progression] {
        let groups = filter.inForce(isAsOpened: isAsOpened, matching: query).muscleGroups
        return progressions.matching(query, name: \.name).filter { progression in
            groups.isEmpty || progression.exercises.contains {
                !$0.mainGroups.union(self.groups(of: $0)).isDisjoint(with: groups)
            }
        }
    }
}

extension ExerciseList {
    /// Every progression, A to Z by name: the app's `shipped`, with what someone changed of them,
    /// then the ones they made. A change to one the app doesn't have, as from a newer version, is
    /// left unread.
    func readProgressions(shipped: [Progression.Shipped] = Progression.shipped) -> [Progression] {
        let followers = followers
        let builtIn = shipped.map { shipped in
            let asShipped = members(of: shipped.order, with: nil, followers: followers)
            let read = progressionChanges[shipped.id].map {
                members(of: shipped.order, with: $0, followers: followers)
            }
            return Progression(
                id: shipped.id,
                name: shipped.name,
                exercises: read ?? asShipped,
                isChanged: read.map { $0.map(\.id) != asShipped.map(\.id) } ?? false,
            )
        }
        var taken = builtIn.map(\.name)
        // One whose name someone set takes it first, so it never gives way to one that appeared.
        let own = progressionChanges.values.filter { !$0.isBuiltIn }.sorted {
            ($0.name.isEmpty ? 1 : 0, $0.createdAt, $0.id)
                < ($1.name.isEmpty ? 1 : 0, $1.createdAt, $1.id)
        }.map { change in
            let exercises = members(of: [], with: change, followers: followers)
            let name = Self.untaken(
                change.name.isEmpty ? self.name(for: exercises) : change.name,
                among: taken,
            )
            taken.append(name)
            return Progression(id: change.id, name: name, exercises: exercises, isChanged: false)
        }
        return (builtIn + own).alphabetical(by: \.name)
    }

    /// The exercises in a progression, easiest first: in the order someone left it, but for those
    /// the list doesn't have, or else as `shipped`. What they have never seen in it joins where the
    /// app puts it: an exercise that ships in it after the nearest before it there, and one someone
    /// created right after the built-in its name holds (`namesake(of:among:)`), A to Z among
    /// several: Push-up, Depth pushup, Decline push-up.
    private func members(
        of shipped: [Exercise.ID],
        with change: ProgressionChange?,
        followers: [Exercise.ID: [Exercise.ID]],
    ) -> [Exercise] {
        let seen = change.map { $0.removed.union($0.order) } ?? []
        var ids = change?.order.filter { exercise(id: $0) != nil } ?? []
        for (place, id) in shipped.enumerated() where !seen.contains(id) {
            let before = shipped[..<place].last(where: ids.contains)
            ids.insert(id, at: before.flatMap(ids.firstIndex).map { $0 + 1 } ?? 0)
        }
        // Only after one that ships here: a built-in someone adds brings no other with it.
        return ids.flatMap { id in
            let following = shipped.contains(id) ? followers[id, default: []] : []
            return [id] + following.filter { !seen.contains($0) }
        }.compactMap(exercise(id:))
    }

    /// The created exercises by the id of their namesake, A to Z.
    private var followers: [Exercise.ID: [Exercise.ID]] {
        let created = all.filter { created(id: $0.id) != nil }
        guard !created.isEmpty else { return [:] }
        let namesakes = namesakes
        return Dictionary(grouping: created) { namesake(of: $0, among: namesakes)?.id ?? "" }
            .mapValues { $0.map(\.id) }
    }
}
