import Foundation

extension WeekPlan {
    /// Shuffle's deck: the workouts dealt in a random order, done first to last, each once a
    /// pass, then dealt again, the one just done never first in the new pass.
    ///
    /// A workout done, in turn or out of it, leaves the pass, the rest keeping their order; one
    /// done again in the same pass changes nothing. One taken out of the order drops out; one
    /// added takes its dealt place among those still to come in the pass. The schedule runs the
    /// pass forward, each as if done.
    ///
    /// Each pass's deal comes from `seed`, `round`, and the pass's number counted from
    /// `roundStart`, each workout sorted by a key drawn from them and its id, so the same
    /// finishes and order deal the same schedule, launch after launch, and the order the
    /// workouts are listed in deals nothing.
    public struct Shuffle: Equatable, Sendable {
        public let seed: UInt64
        /// A salt on the randomness, a new one each time Shuffle is turned on
        /// (`choose(_:finishes:now:calendar:)`), so each turn-on draws afresh.
        public let round: Int
        /// While Shuffle is chosen, its first pass is dealt here: a finish after it is done in
        /// the deck, and the last before it is the one just done. While Loop is, the first
        /// listed is held next until a finish after it (`heldFirst(after:)`). Nil: every finish
        /// is done in the deck.
        public let roundStart: Date?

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
                let start = shuffle.roundStart
                let played = counted.filter { finish in start.map { finish.endedAt > $0 } ?? true }
                let before = counted.last { finish in start.map { finish.endedAt <= $0 } ?? false }
                left = []
                left = deal(0, after: before?.workoutID)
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
                let salt = Shuffle.mix(shuffle.salt ^ Shuffle.mix(UInt64(bitPattern: Int64(pass))))
                // A tie, all but impossible, goes by id, so it too is the same each launch.
                var dealt = order.sorted { first, second in
                    let (one, two) = (
                        Shuffle.mix(salt ^ Shuffle.key(first)),
                        Shuffle.mix(salt ^ Shuffle.key(second)),
                    )
                    return one != two ? one < two : Shuffle.key(first) < Shuffle.key(second)
                }
                if dealt.count > 1, dealt.first == justDone {
                    dealt.swapAt(0, 1)
                }
                return dealt
            }
        }

        private var salt: UInt64 {
            Self.mix(seed ^ Self.mix(UInt64(bitPattern: Int64(round))))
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
    /// Shuffle turned on draws afresh: its picks counted from the last finish, with the first
    /// salt after its last whose rows (`rows(finishes:now:calendar:)`) differ from the last
    /// draw's and from the rows shown as it is turned on, else from the last draw's alone, so
    /// turning it off and on never lands on the same order twice in a row where another is
    /// possible. Its first pick is up, whichever was before. Loop turned on goes on as if
    /// Shuffle had never been on: the one after the last finished is next, nothing held.
    public mutating func choose(
        _ ordering: Ordering,
        finishes: [WorkoutFinish],
        now: Date = .now,
        calendar: Calendar = .current,
    ) {
        guard ordering != self.ordering else { return }
        let start = counted(finishes).last?.endedAt
        let shown = rows(finishes: finishes, now: now, calendar: calendar)
        self.ordering = ordering
        guard let seed else { return }
        guard ordering == .shuffle else {
            // A start before every finish holds nothing (`heldFirst(after:)`).
            shuffle = Shuffle(seed: seed, round: shuffle?.round ?? 0, roundStart: .distantPast)
            return
        }
        let chosen = self
        let drawnRows = { (round: Int) in
            var drawn = chosen
            drawn.shuffle = Shuffle(seed: seed, round: round, roundStart: start)
            return drawn.rows(finishes: finishes, now: now, calendar: calendar)
        }
        let last = shuffle.map { drawnRows($0.round) }
        let first = shuffle.map { $0.round + 1 } ?? 0
        let rounds = first ..< first + Self.drawTries
        let round = rounds.first { drawnRows($0) != last && drawnRows($0) != shown }
            ?? rounds.first { drawnRows($0) != last }
            ?? first
        shuffle = Shuffle(seed: seed, round: round, roundStart: start)
    }

    /// With Loop chosen, the first listed while it is held next: from a change to the order on
    /// Routine (`settle(from:finishes:)`) until a workout is finished. Nil otherwise.
    func heldFirst(after counted: [WorkoutFinish]) -> Workout.ID? {
        guard ordering == .loop, let shuffle,
              !counted.contains(where: { finish in
                  shuffle.roundStart.map { finish.endedAt > $0 } ?? true
              })
        else { return nil }
        return order.first
    }

    /// Settles this plan, changed on Routine from `previous`. It takes `previous`'s draw, unless
    /// it chose the other ordering; a draw `previous` lacks stays.
    ///
    /// With Loop, a change to the order keeps the rows where they showed: a reorder's order is
    /// the rows as dropped, and a workout added or taken out leaves the rest as they showed,
    /// one added at the end. Its first, the top row, is held next until a workout is finished
    /// (`heldFirst(after:)`), so the rows read back as the change left them. The hold is the
    /// draw's start, so nothing new is stored. A drop is `reordered` even where the rows as
    /// dropped are the order as stored, as when the one done last, after the first stored, goes
    /// to the top: Loop listed the rows from the one after it, so the drop changed what shows.
    public mutating func settle(
        from previous: Self,
        finishes: [WorkoutFinish],
        reordered: Bool = false,
    ) {
        if let draw = previous.shuffle, previous.ordering == ordering {
            shuffle = draw
        }
        guard ordering == .loop, previous.ordering == .loop,
              reordered || order != previous.order, let seed
        else { return }
        // Only added at the end or taken out, the rest as stored: placed as they showed.
        let stayed = previous.order.filter(order.contains)
        if Set(order) != Set(previous.order),
           order == stayed + order.filter { !previous.order.contains($0) }
        {
            let shown = previous.loopRows(after: previous.counted(finishes))
            let kept = shown.filter(order.contains)
            reorder(kept + order.filter { !kept.contains($0) })
        }
        shuffle = Shuffle(
            seed: seed,
            round: shuffle?.round ?? 0,
            roundStart: counted(finishes).last?.endedAt,
        )
    }
}
