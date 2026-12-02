import Foundation

extension WeekPlan {
    /// Shuffle's draw. Each time around, a round, every workout in the order comes once, in an
    /// order drawn from `seed` and the round's number, so the same seed draws the same rounds,
    /// relaunch after relaunch. A round is over once each workout in the order has been
    /// finished in it; the next round's first is never the workout that ended the last, with
    /// two or more. Within a round, the next is the first in the draw not yet finished in it, so
    /// doing one out of turn takes it off the round and leaves the rest as drawn.
    ///
    /// Only the seed, the round's number, and where the round under way began are stored: the round
    /// is worked out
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

        /// This draw with its round under way putting `first` next: the first round's number
        /// from its own on that draws it first. Only the number changes, so nothing new is
        /// stored, and each try draws it first about once in as many tries as the round has
        /// workouts left; the bound only ends a search a workout that can't come first (the one
        /// that ended the last round) would never end, which leaves the draw as it is.
        func pinning(
            _ first: Workout.ID,
            in order: [Workout.ID],
            after counted: [WorkoutFinish],
        ) -> Self {
            (round ..< round + 4096).lazy
                .map { Self(seed: seed, round: $0, roundStart: roundStart) }
                .first { $0.coming(in: order, after: counted, count: 1).first == first }
                ?? self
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

    /// Chooses Loop or Shuffle, never changing which workout is up: the one up as it is chosen
    /// stays first, and only what follows changes.
    ///
    /// Shuffle chosen takes over Loop's round under way, what was finished since the last
    /// workout in the order was last finished staying done in it, and draws the rest of the
    /// round from the plan's `seed` with the workout up first; when that one was itself done in
    /// Loop's round, a new round starts at the last finish, every workout in it. Loop chosen
    /// keeps Shuffle's next up until a workout is finished, then carries on down the listed
    /// order from the one finished, coming around. Both pin the draw by its round's number
    /// (`Shuffle.pinning(_:in:after:)`): the draw that puts the workout up first.
    public mutating func choose(_ ordering: Ordering, finishes: [WorkoutFinish]) {
        guard ordering != self.ordering else { return }
        let counted = counted(finishes)
        let up = coming(after: counted, count: 1).first
        self.ordering = ordering
        guard let up, let seed else { return }
        let start: Date? = switch ordering {
        case .shuffle:
            Self.roundStart(of: up, afterLoop: order, counted)
        case .loop:
            counted.last?.endedAt
        }
        shuffle = Shuffle(seed: seed, round: shuffle?.round ?? 0, roundStart: start)
            .pinning(up, in: order, after: counted)
    }

    /// Where Shuffle chosen from Loop starts its round, `up` first in it: Loop's round, since
    /// the order's last workout was last finished, unless `up` was done in it; then a new one
    /// from the last finish.
    private static func roundStart(
        of up: Workout.ID,
        afterLoop order: [Workout.ID],
        _ counted: [WorkoutFinish],
    ) -> Date? {
        let loopStart = counted.last { $0.workoutID == order.last }?.endedAt
        let upDone = counted.contains { finish in
            finish.workoutID == up && loopStart.map { finish.endedAt > $0 } ?? true
        }
        return upDone ? counted.last?.endedAt : loopStart
    }

    /// With Loop chosen from Shuffle and no workout finished since, the one Shuffle had up,
    /// which Loop keeps first; nil otherwise. Loop pins the draw at the last finish
    /// (`choose(_:finishes:)`), so a finish after its round's start ends this.
    func loopsFirst(after counted: [WorkoutFinish]) -> Workout.ID? {
        guard ordering == .loop, let shuffle,
              !counted.contains(where: { finish in
                  shuffle.roundStart.map { finish.endedAt > $0 } ?? true
              })
        else { return nil }
        return shuffle.coming(in: order, after: counted, count: 1).first
    }

    /// Settles Shuffle's draw at the round under way, before the order changes, so the change
    /// reaches no round before it (`Shuffle`). Nothing without a draw, or while Loop is chosen,
    /// whose draw only holds what is up.
    public mutating func settle(finishes: [WorkoutFinish]) {
        guard ordering == .shuffle else { return }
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
    /// for this plan, changed from it. With Loop chosen and keeping Shuffle's next up
    /// (`loopsFirst(after:)`), the draw is pinned again in this plan's order, so a change to
    /// the order keeps that one up while it is in it. A draw this plan has that `previous`
    /// lacks, or one from choosing the other ordering, stays.
    public mutating func settleShuffle(from previous: Self, finishes: [WorkoutFinish]) {
        guard let draw = previous.shuffle, previous.ordering == ordering else { return }
        guard ordering == .loop else {
            var settled = previous
            settled.settle(finishes: finishes)
            shuffle = settled.shuffle
            return
        }
        shuffle = draw
        guard let up = previous.loopsFirst(after: previous.counted(finishes)),
              order.contains(up)
        else { return }
        shuffle = draw.pinning(up, in: order, after: counted(finishes))
    }
}

extension WeekPlan.Queued {
    /// The day as Routine's schedule names it, "Tue 1", or `wide`, as VoiceOver hears it,
    /// "Tuesday, December 1", each in the locale's own order.
    public func date(
        calendar: Calendar,
        locale: Locale = .current,
        wide: Bool = false,
    ) -> String {
        var style = wide
            ? Date.FormatStyle.dateTime.weekday(.wide).month(.wide).day()
            : Date.FormatStyle.dateTime.weekday(.abbreviated).day()
        style.locale = locale
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return day.formatted(style)
    }
}
