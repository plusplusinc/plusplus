import Foundation

extension Subroutine {
    /// Shuffle's deck: the workouts dealt in a random order, done first to last, each once a
    /// pass, then dealt again, the one just done never first in the new pass.
    ///
    /// A workout done, in turn or out of it, leaves the pass, the rest keeping their order; one
    /// done again in the same pass changes nothing. One taken out of the order drops out; one
    /// added takes a random place among those still to come in the pass, each place as likely. The
    /// schedule runs the pass forward, each as if done.
    ///
    /// Each pass's deal comes from `seed`, `round`, and the pass's number counted from
    /// `roundStart` (and, after a carry, `roundStart` itself), each workout sorted by a key
    /// drawn from them and its id, so the same
    /// finishes and order deal the same schedule, launch after launch, and the order the
    /// workouts are listed in deals nothing.
    public struct Shuffle: Equatable, Sendable {
        public let seed: UInt64
        /// A salt on the randomness, a new one each time Shuffle is turned on
        /// (`choose(_:finishes:now:calendar:)`), so each turn-on draws afresh: 1 at the first,
        /// 0 for a Loop hold made before it.
        public let round: Int
        /// While Shuffle is chosen, its first pass is dealt here: a finish after it is done in
        /// the deck, and the last before it is the one just done. While Loop is, the first
        /// listed is held next until a finish after it (`heldFirst(after:)`). Nil: every finish
        /// is done in the deck.
        public let roundStart: Date?
        /// The workouts still to come in the pass at `roundStart`, in order, where an add or a
        /// remove on Routine (`carrying(from:to:after:justDone:at:)`) started the draw there: the
        /// deck starts from them, one no longer in the order left out, and deals afresh once
        /// they are done. The finishes before it are counted once, here: one deleted from Log since
        /// brings its workout back only in the next pass. While Loop is chosen, kept for what
        /// Shuffle last showed (`choose(_:finishes:now:calendar:)`). Nil: the deck starts from a
        /// deal.
        public let carried: [Workout.ID]?

        public init(seed: UInt64, round: Int, roundStart: Date?, carried: [Workout.ID]? = nil) {
            self.seed = seed
            self.round = round
            self.roundStart = roundStart
            self.carried = carried
        }

        /// The draw after a change to the order, from `old` to `new`, at `start`, after the
        /// `counted` finishes, all before it: the pass as it stands carried from `start`, one
        /// removed out of it and one added at a place drawn among the rest, so the rest keep their
        /// order, and `justDone`, the last finished of either order, not first.
        ///
        /// Each place is as likely, first to last: with 4 left, one added is next 1 time in 5.
        /// `justDone` itself, added back, draws from the places after the first; and one added
        /// to an order of only `justDone` is always next. The draw comes from the seed, `start`,
        /// and the id, and is stored as `carried`, so it never moves.
        func carrying(
            from old: [Workout.ID],
            to new: [Workout.ID],
            after counted: [WorkoutFinish],
            justDone: Workout.ID?,
            at start: Date,
        ) -> Self {
            let deck = Deck(order: old, counted: counted, shuffle: self)
            var left = deck.left.filter(new.contains)
            let salt = salt(carriedFrom: start)
            for added in new where !old.contains(added) {
                let first = added == justDone && !left.isEmpty ? 1 : 0
                let places = UInt64(left.count + 1 - first)
                left.insert(added, at: first + Int(Self.mix(salt ^ Self.key(added)) % places))
            }
            return Self(
                seed: seed,
                round: round,
                roundStart: start,
                carried: Self.notFirst(justDone, in: left),
            )
        }

        /// `ids` with `justDone` moved back one place where it is first, unless it is the only one.
        static func notFirst(_ justDone: Workout.ID?, in ids: [Workout.ID]) -> [Workout.ID] {
            guard ids.count > 1, ids.first == justDone else { return ids }
            var moved = ids
            moved.swapAt(0, 1)
            return moved
        }

        /// `order` sorted by the keys `pass` draws, before the one just done is moved.
        func sorted(_ order: [Workout.ID], pass: Int) -> [Workout.ID] {
            let salt = Self.mix(salt ^ Self.mix(UInt64(bitPattern: Int64(pass))))
            // A tie, all but impossible, goes by id, so it too is the same each launch.
            return order.sorted { first, second in
                let (one, two) = (
                    Self.mix(salt ^ Self.key(first)),
                    Self.mix(salt ^ Self.key(second)),
                )
                return one != two ? one < two : Self.key(first) < Self.key(second)
            }
        }

        /// Whether `finish` came after `roundStart`, so it is done in the deck, or with Loop ends
        /// the hold; with no start, every finish does.
        func isPlayed(_ finish: WorkoutFinish) -> Bool {
            roundStart.map { finish.endedAt > $0 } ?? true
        }

        /// The next `count` workouts in `order`, after the `counted` finishes, oldest first.
        func coming(
            in order: [Workout.ID],
            after counted: [WorkoutFinish],
            count: Int,
        ) -> [Workout.ID] {
            guard !order.isEmpty else { return [] }
            var deck = Deck(order: order, counted: counted, shuffle: self)
            return (0 ..< count).map { _ in
                let next = deck.left[0]
                deck.done(next)
                return next
            }
        }

        /// The workouts still to come in the pass, as the deck stands after the finishes.
        private struct Deck {
            let order: [Workout.ID]
            let shuffle: Shuffle
            var pass = 0
            /// Never empty: the pass's last done deals the next.
            var left: [Workout.ID]

            init(order: [Workout.ID], counted: [WorkoutFinish], shuffle: Shuffle) {
                self.order = order
                self.shuffle = shuffle
                let played = counted.filter(shuffle.isPlayed)
                let before = counted.last { !shuffle.isPlayed($0) }?.workoutID
                left = []
                if let carried = shuffle.carried {
                    // A workout deleted since drops out, and the one just done never moves up to
                    // first.
                    left = carried.filter(order.contains)
                    if left.count < carried.count {
                        left = Shuffle.notFirst(before, in: left)
                    }
                    if left.isEmpty {
                        pass = 1
                        left = deal(pass, after: before)
                    }
                } else {
                    left = deal(0, after: before)
                }
                for finish in played {
                    done(finish.workoutID)
                }
            }

            mutating func done(_ id: Workout.ID) {
                guard let place = left.firstIndex(of: id) else { return }
                left.remove(at: place)
                if left.isEmpty {
                    pass += 1
                    left = deal(pass, after: id)
                }
            }

            /// The order dealt for `pass`, `justDone` not first unless it is the only one.
            func deal(_ pass: Int, after justDone: Workout.ID?) -> [Workout.ID] {
                Shuffle.notFirst(justDone, in: shuffle.sorted(order, pass: pass))
            }
        }

        /// The round's salt; after a carry, the change's start's too, so the passes dealt after
        /// each change are its own, not the round's first passes again.
        private var salt: UInt64 {
            guard carried != nil, let roundStart else { return roundSalt }
            return salt(carriedFrom: roundStart)
        }

        private var roundSalt: UInt64 {
            Self.mix(seed ^ Self.mix(UInt64(bitPattern: Int64(round))))
        }

        private func salt(carriedFrom start: Date) -> UInt64 {
            // Whole seconds, so a start read back from the store a hair off deals the same.
            let seconds = Int64(start.timeIntervalSinceReferenceDate.rounded(.down))
            return Self.mix(roundSalt ^ Self.mix(UInt64(bitPattern: seconds)))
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

    /// How many salts on from the last a turn-on tries for an order unlike the last draw's.
    static let drawTries = 64

    /// Chooses Loop or Shuffle.
    ///
    /// Shuffle turned on draws afresh: its picks counted from `now`, with the first
    /// salt after its last whose rows (`rows(finishes:now:calendar:)`) differ from the last
    /// draw's and from the rows shown as it is turned on, else from the last draw's alone, so
    /// turning it off and on never lands on the same order twice in a row where another is
    /// possible. The last draw's rows are its salt dealt from `now`, or the
    /// pass it carried: what it showed as it was
    /// turned off wherever nothing was finished since it was turned on, as in a quick off and
    /// on. Where something was, what it showed isn't stored (Loop drops its start), and the
    /// rows are as near as the plan can tell. Its first pick is up, whichever was before. Loop
    /// turned on goes on as if Shuffle had never been on: the
    /// one after the last finished is next; where that changes what is next, it is held first
    /// from the turn, as a drag to the top holds it.
    public mutating func choose(
        _ ordering: Ordering,
        finishes: [WorkoutFinish],
        now: Date,
        calendar: Calendar = .current,
    ) {
        guard ordering != self.ordering else { return }
        let counted = counted(finishes)
        let start = Self.start(after: counted, now: now)
        let shown = rows(counted: counted, now: now, calendar: calendar)
        self.ordering = ordering
        guard let seed else { return }
        guard ordering == .shuffle else {
            // No start: every finish ends the hold, so with one nothing is held
            // (`heldFirst(after:)`).
            shuffle = holdDraw(from: nil, seed: seed)
            let next = coming(after: counted, count: 1).first
            if next != shown.first {
                // A new one up: the order as Loop lists it, its top held from now; the rows
                // read the same.
                reorder(loopRows(next: next))
                shuffle = holdDraw(from: start, seed: seed)
            }
            return
        }
        let first = (shuffle?.round ?? 0) + 1
        // One workout, or two with one just done, which the next pass never deals first: every
        // salt deals the same rows.
        guard order.count > 2 || (order.count == 2 && counted.isEmpty) else {
            shuffle = Shuffle(seed: seed, round: first, roundStart: start)
            return
        }
        let chosen = self
        let drawnRows = { (round: Int, carried: [Workout.ID]?) in
            var drawn = chosen
            drawn.shuffle = Shuffle(
                seed: seed,
                round: round,
                roundStart: start,
                carried: carried,
            )
            return drawn.rows(counted: counted, now: now, calendar: calendar)
        }
        // Round 0 is never a draw shown: only a hold made before Shuffle was first turned on.
        let last = shuffle.flatMap { $0.round > 0 ? drawnRows($0.round, $0.carried) : nil }
        // Each salt's rows drawn once: the first unlike both, else the first unlike the last.
        var unlikeLast: Int?
        var round: Int?
        for candidate in first ..< first + Self.drawTries {
            let rows = drawnRows(candidate, nil)
            guard rows != last else { continue }
            guard rows == shown else {
                round = candidate
                break
            }
            unlikeLast = unlikeLast ?? candidate
        }
        shuffle = Shuffle(seed: seed, round: round ?? unlikeLast ?? first, roundStart: start)
    }

    /// With Loop chosen, the first listed while it is held next: from a change to the order on
    /// Routine (`reorder(_:finishes:now:)`) until a workout is finished. Nil otherwise.
    func heldFirst(after counted: [WorkoutFinish]) -> Workout.ID? {
        guard ordering == .loop, let shuffle, !counted.contains(where: shuffle.isPlayed)
        else { return nil }
        return order.first
    }

    /// Routine's reorder: the order as the rows were dropped, `ids`. With Loop, the top row is
    /// held next until a workout is finished (`heldFirst(after:)`), so the rows read back as
    /// dropped, even where they are the order as stored, as when the one done last, after the
    /// first stored, goes to the top: Loop listed the rows from the one after it, so the drop
    /// changed what shows. The hold is the draw's start, so nothing new is stored.
    public mutating func reorder(_ ids: [Workout.ID], finishes: [WorkoutFinish], now: Date) {
        holdingFirst(finishes, now: now) { $0.reorder(ids) }
    }

    /// Routine's add: `id` at the end of the order, unless it is in it already. With Loop, the
    /// rest stay as they showed, the top one held next (`reorder(_:finishes:now:)`); with
    /// Shuffle, it takes a random place among those still to come in the pass. With
    /// `finishes` nil, not read yet, it takes the place a replay of them gives it once they are,
    /// or waits for the next pass where this one was carried before.
    public mutating func add(_ id: Workout.ID, finishes: [WorkoutFinish]?, now: Date) {
        guard !order.contains(id) else { return }
        keepingRowsShown(finishes, now: now) { $0.add(id) }
    }

    /// Routine's remove: `id` out of the order. With Loop, the rest stay as they showed, the top
    /// one held next (`reorder(_:finishes:now:)`); with Shuffle, the rest of the pass keeps its
    /// order, but for `finishes` nil, as `add(_:finishes:now:)`.
    public mutating func remove(_ id: Workout.ID, finishes: [WorkoutFinish]?, now: Date) {
        guard order.contains(id) else { return }
        keepingRowsShown(finishes, now: now) { $0.remove(id) }
    }

    /// A workout deleted: `id` out of the order. With Shuffle, as Routine's remove; with Loop,
    /// nothing is held, and the one after the last finished of those left is next.
    public mutating func delete(_ id: Workout.ID, finishes: [WorkoutFinish]?, now: Date) {
        if ordering == .shuffle {
            remove(id, finishes: finishes, now: now)
        } else {
            remove(id)
        }
    }

    /// Makes `change` to the order; with Loop, then puts the order as the rows showed before it,
    /// one added at the end, and holds the top one next. With Shuffle, the pass as it stood is
    /// carried from the change (`Shuffle.carried`): a replay of every finish against the new
    /// order would deal one added into passes long done and hold them open for it. Where the
    /// finishes aren't read (nil), how the pass stands isn't known, so that replay it is:
    /// carried as if nothing were done, the pass would bring back those done in it.
    private mutating func keepingRowsShown(
        _ finishes: [WorkoutFinish]?,
        now: Date,
        _ change: (inout Self) -> Void,
    ) {
        if ordering == .shuffle, let shuffle {
            guard let finishes else { return change(&self) }
            let (old, counted) = (order, counted(finishes))
            change(&self)
            // The last finished of either order: one just removed, or one just added back.
            let last = (counted + self.counted(finishes)).max { $0.endedAt < $1.endedAt }
            self.shuffle = shuffle.carrying(
                from: old,
                to: order,
                after: counted,
                justDone: last?.workoutID,
                at: Self.start(after: last.map { [$0] } ?? [], now: now),
            )
            return
        }
        guard ordering == .loop, seed != nil else { return change(&self) }
        let finishes = finishes ?? []
        let shown = loopRows(next: coming(after: counted(finishes), count: 1).first)
        holdingFirst(finishes, now: now) { plan in
            change(&plan)
            let kept = shown.filter(plan.order.contains)
            plan.reorder(kept + plan.order.filter { !kept.contains($0) })
        }
    }

    /// Makes `change` to the order; with Loop, then holds the first listed next until a workout
    /// is finished after the change (`heldFirst(after:)`). The hold starts at `now` where the
    /// change put a new one first; where the one next stays first, it keeps the hold it had,
    /// else starts at the last finish.
    private mutating func holdingFirst(
        _ finishes: [WorkoutFinish],
        now: Date,
        _ change: (inout Self) -> Void,
    ) {
        let counted = counted(finishes)
        let next = coming(after: counted, count: 1).first
        let held = heldFirst(after: counted) == nil ? nil : shuffle?.roundStart
        change(&self)
        guard ordering == .loop, let seed else { return }
        let start = order.first == next
            ? held ?? counted.last?.endedAt ?? .distantPast
            : Self.start(after: counted, now: now)
        shuffle = holdDraw(from: start, seed: seed)
    }

    /// The draw while Loop is chosen, its hold from `start`: Shuffle's last, for the next turn-on.
    private func holdDraw(from start: Date?, seed: UInt64) -> Shuffle {
        Shuffle(
            seed: seed,
            round: shuffle?.round ?? 0,
            roundStart: start,
            carried: shuffle?.carried,
        )
    }

    /// Where a change at `now` starts a hold or a draw: at `now`, so every finish before it,
    /// whether or not it was read when the change was made, is before it; or at the last of
    /// the `counted` finishes where that is later, as with a clock set back (a launch's
    /// `-today`), so the finishes it was made after are still before it.
    static func start(after counted: [WorkoutFinish], now: Date) -> Date {
        max(now, counted.last?.endedAt ?? now)
    }
}
