import Foundation

extension WeekPlan {
    /// Shuffle's draw. Each time around, a round, every workout in the order comes once, in an
    /// order drawn from `seed` and the round's number, so the same seed draws the same rounds,
    /// relaunch after relaunch. A round is over once each workout in the order has been
    /// finished in it; the next round's first is never the workout that ended the last, with
    /// two or more. Within a round, the next is the first in the draw not yet finished in it, so
    /// doing one out of turn takes it off the round and leaves the rest as drawn.
    ///
    /// Only the seed and where the round under way began are stored: the round is worked out
    /// again from the finishes after it (`coming(in:after:count:)`). A change to the order
    /// first settles that start at the round under way (`settle(finishes:)`), so the change
    /// reaches no round before it: what is done this round stays done, a workout added is drawn
    /// into what is left of it, one removed leaves it, and the listed order means nothing to it.
    public struct Shuffle: Equatable, Sendable {
        public let seed: UInt64
        /// The round under way's number, as of `roundStart`: the rounds drawn before it.
        public let round: Int
        /// The round under way as of the last settle began after this: finishes after it count
        /// toward it, and the workout finished last at or before it never comes first in it.
        /// Nil: from the plan's start.
        public let roundStart: Date?

        public init(seed: UInt64, round: Int = 0, roundStart: Date? = nil) {
            self.seed = seed
            self.round = round
            self.roundStart = roundStart
        }

        /// The next `count` workouts in `order`, after the `counted` finishes, oldest first:
        /// what is left of the round under way, then whole rounds after it.
        func coming(
            in order: [Workout.ID],
            after counted: [WorkoutFinish],
            count: Int,
        ) -> [Workout.ID] {
            let now = underWay(in: order, after: counted)
            var number = now.number
            var coming = draw(
                order.filter { !now.done.contains($0) },
                round: number,
                after: now.done.isEmpty ? now.previous : nil,
            )
            while coming.count < count {
                number += 1
                coming += draw(order, round: number, after: coming.last)
            }
            return Array(coming.prefix(count))
        }

        /// The draw settled at the round under way.
        func settled(in order: [Workout.ID], after counted: [WorkoutFinish]) -> Self {
            let now = underWay(in: order, after: counted)
            return Self(seed: seed, round: now.number, roundStart: now.start)
        }

        private struct Round {
            var number: Int
            var start: Date?
            /// The workout finished last before it began.
            var previous: Workout.ID?
            /// The workouts finished in it, in the order first done.
            var done: [Workout.ID] = []
        }

        private func underWay(in order: [Workout.ID], after counted: [WorkoutFinish]) -> Round {
            let start = roundStart
            var round = Round(
                number: round,
                start: start,
                previous: start.flatMap { start in
                    counted.last { $0.endedAt <= start }?.workoutID
                },
            )
            for finish in counted where start.map({ finish.endedAt > $0 }) ?? true {
                if !round.done.contains(finish.workoutID) {
                    round.done.append(finish.workoutID)
                }
                if round.done.count >= order.count {
                    round = Round(
                        number: round.number + 1,
                        start: finish.endedAt,
                        previous: finish.workoutID,
                    )
                }
            }
            return round
        }

        /// `ids` in round `number`'s order, the first never `previous` with two or more.
        private func draw(
            _ ids: [Workout.ID],
            round number: Int,
            after previous: Workout.ID?,
        ) -> [Workout.ID] {
            let roundKey = Self.mix(seed ^ Self.mix(UInt64(bitPattern: Int64(number))))
            var drawn = ids
                .map { (id: $0, key: Self.mix(roundKey ^ Self.key($0))) }
                .sorted { ($0.key, $0.id.uuidString) < ($1.key, $1.id.uuidString) }
                .map(\.id)
            if drawn.count >= 2, drawn.first == previous {
                drawn.swapAt(0, 1)
            }
            return drawn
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

    /// Chooses Loop or Shuffle. Shuffle chosen for the first time draws from `seed`, and takes
    /// over Loop's round under way: what was finished since the last workout in the order was
    /// last finished stays done this round. Chosen again after Loop, it carries on the draw it
    /// had, counting what was finished meanwhile.
    public mutating func choose(_ ordering: Ordering, finishes: [WorkoutFinish], seed: UInt64) {
        if ordering == .shuffle, shuffle == nil {
            let loopStart = counted(finishes).last { $0.workoutID == order.last }?.endedAt
            shuffle = Shuffle(seed: seed, roundStart: loopStart)
        }
        self.ordering = ordering
    }

    /// Settles Shuffle's draw at the round under way, before the order changes, so the change
    /// reaches no round before it (`Shuffle`). Nothing without a draw.
    public mutating func settle(finishes: [WorkoutFinish]) {
        shuffle = shuffle?.settled(in: order, after: counted(finishes))
    }

    /// The plan with only the workouts in `kept` in its order (`keeping(_:)`), Shuffle's draw
    /// settled first when that drops one.
    public func keeping(_ kept: Set<Workout.ID>, finishes: [WorkoutFinish]) -> Self {
        guard order.contains(where: { !kept.contains($0) }) else { return self }
        var settled = self
        settled.settle(finishes: finishes)
        return settled.keeping(kept)
    }

    /// Takes `previous`'s draw settled at the round under way in `previous`'s order: the draw
    /// for this plan, changed from it. A draw this plan has that `previous` lacks, Shuffle just
    /// chosen, stays.
    public mutating func settleShuffle(from previous: Self, finishes: [WorkoutFinish]) {
        guard previous.shuffle != nil else { return }
        var settled = previous
        settled.settle(finishes: finishes)
        shuffle = settled.shuffle
    }
}

extension WeekPlan.Queued {
    /// The day as Routine's preview names it: "today"; a weekday, "Thursday", within the six
    /// days after; from a week on, a date, "Dec 9".
    public func dayWord(now: Date, calendar: Calendar, locale: Locale = .current) -> String {
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: today, to: day).day ?? 0
        if days <= 0 {
            return "today"
        }
        return UpNext.day(day, calendar: calendar, locale: locale, wide: days < 7)
    }
}
