import Foundation

extension WeekPlan {
    /// Shuffle's draw: each next workout picked at random, weighted toward the one waited on
    /// longest, so it feels random yet rarely repeats one soon or passes one over long.
    ///
    /// Each pick reads, for every workout in the order, how many picks ago it was last done (the
    /// one just done, 1). A workout never done counts as done just before the one done longest
    /// ago, the first listed longest ago. One waited on `n + max(1, n / 2)` picks or more, with
    /// `n` workouts, comes next, the longest first. Otherwise each is weighted by its wait to the
    /// power
    /// `n - 2`, the one just done never next with two or more: with three a wait counts as itself,
    /// with more it counts for more, so the fewer the workouts the more random the pick, and two
    /// take turns. The schedule runs the same pick forward, each picked as if done.
    ///
    /// The randomness comes from `seed`, `round`, and the pick's number counted from
    /// `roundStart`, so the same finishes and order draw the same schedule, launch after launch.
    /// A workout done out of turn is simply the one just done, and the picks after it are drawn
    /// again from there.
    public struct Shuffle: Equatable, Sendable {
        public let seed: UInt64
        /// A salt on the randomness, changed only to keep the workout up when Loop or Shuffle is
        /// chosen (`pinning(_:in:after:)`).
        public let round: Int
        /// Picks are numbered from here: a finish after it is a pick already made. Nil: every
        /// finish is one.
        public let roundStart: Date?

        /// The next `count` workouts in `order`, after the `counted` finishes, oldest first.
        func coming(
            in order: [Workout.ID],
            after counted: [WorkoutFinish],
            count: Int,
        ) -> [Workout.ID] {
            guard !order.isEmpty else { return [] }
            var waits = Waits(order: order, counted: counted, start: roundStart)
            return (0 ..< count).map { _ in
                let next = waits.pick(salt: salt(round))
                waits.done(next)
                return next
            }
        }

        /// This draw with its next pick `first`: the first salt from its own on that picks it.
        /// Only the salt changes, so nothing new is stored. One no salt can pick (the one just
        /// done, or one passed over for a workout waited on too long) leaves the draw as it is;
        /// the bound is many times the tries the least likely pick takes.
        func pinning(
            _ first: Workout.ID,
            in order: [Workout.ID],
            after counted: [WorkoutFinish],
        ) -> Self {
            guard !order.isEmpty else { return self }
            let waits = Waits(order: order, counted: counted, start: roundStart)
            guard waits.canPick(first) else { return self }
            let pinned = (round ..< round + 1 << 16).first { waits.pick(salt: salt($0)) == first }
            return Self(seed: seed, round: pinned ?? round, roundStart: roundStart)
        }

        private func salt(_ round: Int) -> UInt64 {
            Self.mix(seed ^ Self.mix(UInt64(bitPattern: Int64(round))))
        }

        /// Where each workout was last done, as the draw stands before a pick: the finishes,
        /// then the picks made after them. A pick and a finish count alike, so the schedule
        /// comes true as each is done.
        private struct Waits {
            let order: [Workout.ID]
            /// Each done workout's last place among the finishes and picks.
            var last: [Workout.ID: Int] = [:]
            /// The place the next pick takes.
            var now: Int
            var justDone: Workout.ID?
            /// The next pick's number, counted from the draw's start.
            var index: Int

            init(order: [Workout.ID], counted: [WorkoutFinish], start: Date?) {
                self.order = order
                for (place, finish) in counted.enumerated() {
                    last[finish.workoutID] = place
                }
                now = counted.count
                justDone = counted.last?.workoutID
                index = start.map { start in counted.count { $0.endedAt > start } } ?? now
            }

            mutating func done(_ id: Workout.ID) {
                last[id] = now
                now += 1
                justDone = id
                index += 1
            }

            /// How many picks ago each was last done, the one just done 1. One never done
            /// counts as done just before the one waited on longest, the first listed longest
            /// ago, so a workout new to the order comes soon without waiting on everything ever
            /// finished.
            private var waits: [(id: Workout.ID, wait: Int)] {
                let never = order.filter { last[$0] == nil }
                let earliest = last.values.min() ?? now
                let placed = Dictionary(
                    uniqueKeysWithValues: never.enumerated()
                        .map { ($1, earliest - never.count + $0) },
                )
                return order.map { id in (id, now - (last[id] ?? placed[id] ?? 0)) }
            }

            /// The one waited on too long, which comes next whatever the salt; nil with none.
            private func overdue(_ waits: [(id: Workout.ID, wait: Int)]) -> Workout.ID? {
                let size = order.count
                return waits.max { $0.wait < $1.wait }
                    .flatMap { $0.wait >= size + max(1, size / 2) ? $0.id : nil }
            }

            /// Whether some salt picks `id` next.
            func canPick(_ id: Workout.ID) -> Bool {
                overdue(waits).map { $0 == id }
                    ?? (order.contains(id) && (order.count < 2 || id != justDone))
            }

            /// The next workout: the one waited on too long, or a weighted draw
            /// (Efraimidis–Spirakis: each takes a uniform `u` to the power `1 / weight`, and
            /// the largest wins).
            func pick(salt: UInt64) -> Workout.ID {
                let size = order.count
                let waits = waits
                if let overdue = overdue(waits) {
                    return overdue
                }
                let pickKey = Shuffle.mix(salt ^ Shuffle.mix(UInt64(bitPattern: Int64(index))))
                let drawn: [(id: Workout.ID, key: Double)] = waits
                    .filter { size < 2 || $0.id != justDone }
                    .map { entry in
                        let weight = pow(Double(entry.wait), Double(max(0, size - 2)))
                        let bits = Shuffle.mix(pickKey ^ Shuffle.key(entry.id))
                        let uniform = Double((bits >> 11) + 1) / 0x1p53
                        return (id: entry.id, key: log(uniform) / weight)
                    }
                // A tie, all but impossible, goes by id, so it too is the same each launch.
                let winner = drawn.max { first, second in
                    if first.key != second.key {
                        return first.key < second.key
                    }
                    return Shuffle.key(first.id) < Shuffle.key(second.id)
                }
                return winner?.id ?? order[0]
            }
        }

        /// A workout's id as a number, the same on every launch, unlike `Hasher`'s.
        private static func key(_ id: UUID) -> UInt64 {
            withUnsafeBytes(of: id.uuid) { bytes in
                let words = bytes.load(as: (UInt64, UInt64).self)
                return mix(words.0) ^ mix(words.1 &+ 0x9E37_79B9_7F4A_7C15)
            }
        }

        /// SplitMix64's finalizer: every bit of the input moves about half the output's.
        private static func mix(_ value: UInt64) -> UInt64 {
            var mixed = value &+ 0x9E37_79B9_7F4A_7C15
            mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
            mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
            return mixed ^ (mixed >> 31)
        }
    }

    /// Chooses Loop or Shuffle, never changing which workout is up: the one up as it is chosen
    /// stays first, and only what follows changes.
    ///
    /// Both start the draw's picks at the last finish and pin its salt
    /// (`Shuffle.pinning(_:in:after:)`) so its next pick is the workout up. Shuffle chosen then
    /// draws from there; Loop chosen keeps Shuffle's next up until a workout is finished, then
    /// carries on down the listed order from the one finished, coming around.
    public mutating func choose(_ ordering: Ordering, finishes: [WorkoutFinish]) {
        guard ordering != self.ordering else { return }
        let counted = counted(finishes)
        let up = coming(after: counted, count: 1).first
        self.ordering = ordering
        guard let up, let seed else { return }
        shuffle = Shuffle(seed: seed, round: shuffle?.round ?? 0, roundStart: counted.last?.endedAt)
            .pinning(up, in: order, after: counted)
    }

    /// With Loop chosen from Shuffle and no workout finished since, the one Shuffle had up,
    /// which Loop keeps first; nil otherwise. Loop starts the draw at the last finish
    /// (`choose(_:finishes:)`), so a finish after it ends this.
    func loopsFirst(after counted: [WorkoutFinish]) -> Workout.ID? {
        guard ordering == .loop, let shuffle,
              !counted.contains(where: { finish in
                  shuffle.roundStart.map { finish.endedAt > $0 } ?? true
              })
        else { return nil }
        return shuffle.coming(in: order, after: counted, count: 1).first
    }

    /// Takes `previous`'s draw, for this plan changed from it. With Loop chosen and keeping
    /// Shuffle's next up (`loopsFirst(after:)`), the draw is pinned again in this plan's order,
    /// so a change to the order keeps that one up while it is in it. A draw this plan has that
    /// `previous` lacks, or one from choosing the other ordering, stays.
    public mutating func settleShuffle(from previous: Self, finishes: [WorkoutFinish]) {
        guard let draw = previous.shuffle, previous.ordering == ordering else { return }
        shuffle = draw
        guard ordering == .loop,
              let up = previous.loopsFirst(after: previous.counted(finishes)),
              order.contains(up)
        else { return }
        shuffle = draw.pinning(up, in: order, after: counted(finishes))
    }
}
