import Foundation
import Testing
@testable import WorkoutStore

/// A plan to paste and what should come of it, from a file of them. Each is "=== name", the plan
/// as pasted, "--- expect", then a line for each workout ("# Push") and row: the built-in's id,
/// or a new exercise's name in quotes; its sets and amounts; "@" its weight; "rest=" where the
/// plan gave one. A "+" joins a row to the one above. "usual" is a row whose plan gave no amount.
struct PlanFixture: CustomTestStringConvertible {
    let name: String
    let text: String
    let expected: [String]

    var testDescription: String {
        name
    }

    static let written = all(in: "pasted-plans-written")
    /// Collected from public pages, in two rounds, after the reader was written.
    static let found = all(in: "pasted-plans-found") + all(in: "pasted-plans-found-later")

    func read(finding exercises: [Exercise]) -> PastedPlan {
        PlanReader(finding: exercises, unit: .pounds).plan(from: text)
    }

    static func all(in file: String) -> [Self] {
        guard let url = Bundle.module.url(
            forResource: file, withExtension: "txt", subdirectory: "Fixtures",
        ), let contents = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return "\n\(contents)".components(separatedBy: "\n=== ").dropFirst().compactMap { block in
            let parts = block.components(separatedBy: "\n--- expect\n")
            guard parts.count == 2, let end = parts[0].firstIndex(of: "\n") else { return nil }
            return Self(
                name: String(parts[0][..<end]),
                text: String(parts[0][parts[0].index(after: end)...]),
                expected: parts[1].split(separator: "\n").map(String.init),
            )
        }
    }
}

/// How a plan came out against what it should have.
struct PlanScore {
    /// Expected lines that came out just so, in order.
    var right: Int
    var expected: Int
    /// Rows that came out some other way with nothing asking for a look: what must be none.
    var quietlyWrong: [String]
    var actual: [String]

    enum Grade: String {
        case right
        case partly
        case wrong
    }

    /// Fully right, at least half right, or less.
    var grade: Grade {
        right == expected && actual.count == expected ? .right : right * 2 >= expected ? .partly
            : .wrong
    }

    init(_ fixture: PlanFixture) {
        let plan = fixture.read(finding: PlanFixture.exercises)
        let lines = plan.lines
        actual = lines.map(\.text)
        expected = fixture.expected.count
        right = expected - fixture.expected.missing(from: actual)
        let known = Set(fixture.expected)
        quietlyWrong = lines.filter { !known.contains($0.text) && !$0.asks }.map(\.text)
    }
}

extension [String] {
    /// How many of these aren't in `other`, in order.
    fileprivate func missing(from other: [String]) -> Int {
        other.difference(from: self).removals.count
    }
}

extension PastedPlan {
    /// The plan as a fixture writes one, each line with whether it asks for a look.
    var lines: [(text: String, asks: Bool)] {
        workouts.flatMap { workout in
            let title = workout.name.isEmpty ? [] : [("# \(workout.name)", false)]
            let joined = workout.workout.joinedToNext
            return title + workout.rows.enumerated().map { index, row in
                let isJoined = index > 0 && joined.contains(workout.rows[index - 1].row.id)
                return ((isJoined ? "+ " : "") + row.line, row.needsCheck)
            }
        }
    }
}

extension PastedRow {
    /// The exercise's name, or the new one's.
    var exerciseName: String {
        created?.name ?? row.exercise.name
    }

    fileprivate var line: String {
        let name = created.map { "\"\($0.name)\"" } ?? row.exercise.id
        let sets = row.rounds.map { row.plannedNumbers(round: $0) }
        let parts = [name, amount(sets), weight(sets), restText]
        return parts.compactMap(\.self).joined(separator: " ")
    }

    private func amount(_ sets: [SetNumbers]) -> String {
        if notices.contains(.usualAmount) {
            return text.contains(where: \.isNumber) ? "\(row.plan.sets)xusual" : "usual"
        }
        let each = sets.map { numbers in
            switch numbers.target {
            case let .reps(reps): "\(reps)"
            case let .time(seconds): "\(seconds)s"
            case let .distance(far): short(far.amount) + far.unit.rawValue
            }
        }
        return Set(each).count == 1 ? "\(each.count)x\(each[0])" : each.joined(separator: ",")
    }

    private func weight(_ sets: [SetNumbers]) -> String? {
        guard !notices.contains(.startingWeight) else { return nil }
        let weights = sets.compactMap(\.weight)
        guard let unit = weights.first?.unit else { return nil }
        let each = weights.map { short($0.amount) }
        return "@" + (Set(each).count == 1 ? each[0] : each.joined(separator: ",")) + unit.rawValue
    }

    private var restText: String? {
        let rest = row.supersetID == nil ? row.plan.rest : row.roundRest
        let usual = row.exercise.defaultPlan(in: .pounds).rest
        if case let .byHand(seconds) = rest,
           row.supersetID != nil || rest != usual { return "rest=\(seconds)" }
        return nil
    }

    private func short(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value))" : "\(value)"
    }
}
