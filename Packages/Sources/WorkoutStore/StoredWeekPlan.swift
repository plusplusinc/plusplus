import Foundation

typealias StoredWeekPlan = StoreSchemaV31.StoredWeekPlan

/// `Subroutine` as the shipped schemas name it. Their text never changes: `scripts/device.sh`
/// compares it with what is on the phone, and refuses a build whose text differs.
typealias WeekPlan = Subroutine

/// `Subroutine` as its callers still name it, until a routine holds several.
public typealias Routine = Subroutine

extension StoredWeekPlan {
    /// `shuffleRound` with a seed and no draw: Shuffle never chosen.
    static let noDraw = -1

    /// The plan as stored; a day, id, or time this build can't read is left out.
    var routine: Routine {
        let seed = shuffleSeed.map { UInt64(bitPattern: Int64($0)) }
        return Routine(
            trainingDays: Set(trainingDays.split(separator: ",").compactMap { Int($0) }),
            order: Self.ids(workoutOrder),
            ordering: Routine.Ordering(rawValue: ordering) ?? .loop,
            seed: seed,
            shuffle: seed.flatMap { seed in
                shuffleRound < 0 ? nil : Routine.Shuffle(
                    seed: seed,
                    round: shuffleRound,
                    roundStart: shuffleRoundStart,
                    carried: shuffleCarried.map(Self.ids),
                )
            },
            times: times,
        )
    }

    /// Sets only the fields that changed. A plan with no seed keeps the one stored, and an
    /// ordering, a time, or a choice of times this build can't read stays until it is changed here.
    func write(_ plan: Routine) {
        update(
            \.trainingDays,
            to: plan.trainingDays.sorted().map(String.init).joined(separator: ","),
        )
        update(\.workoutOrder, to: Self.joined(plan.order))
        update(\.ordering, to: plan.ordering, unreadAs: .loop)
        if let seed = plan.seed {
            update(\.shuffleSeed, to: Int(Int64(bitPattern: seed)))
        }
        update(\.shuffleRound, to: plan.shuffle?.round ?? Self.noDraw)
        update(\.shuffleRoundStart, to: plan.shuffle?.roundStart)
        update(\.shuffleCarried, to: plan.shuffle?.carried.map(Self.joined))
        write(plan.times)
    }

    private var times: WorkoutTimes {
        let days = dayTimes.split(separator: ",").compactMap { entry -> (Int, Int)? in
            let parts = entry.split(separator: ":").compactMap { Int($0) }
            return parts.count == 2 ? (parts[0], parts[1]) : nil
        }
        return WorkoutTimes(
            WorkoutTimes.Choice(rawValue: timeChoice) ?? .constant,
            usual: usualTime ?? WorkoutTimes.start,
            byDay: Dictionary(days, uniquingKeysWith: { first, _ in first }),
        )
    }

    private func write(_ times: WorkoutTimes) {
        let stored = self.times
        if times.usual != stored.usual {
            usualTime = times.usual
        }
        if times.byDay != stored.byDay {
            dayTimes = times.byDay.sorted { $0.key < $1.key }
                .map { "\($0.key):\($0.value)" }
                .joined(separator: ",")
        }
        update(\.timeChoice, to: times.choice, unreadAs: .constant)
    }

    /// Ids joined by commas; one this build can't read is left out.
    private static func ids(_ joined: String) -> [UUID] {
        joined.split(separator: ",").compactMap { UUID(uuidString: String($0)) }
    }

    /// Ids joined by commas, as `ids(_:)` reads them.
    private static func joined(_ ids: [UUID]) -> String {
        ids.map(\.uuidString).joined(separator: ",")
    }
}
