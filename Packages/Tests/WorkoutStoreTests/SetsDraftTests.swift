import Foundation
import Testing
@testable import WorkoutRules

/// A finished exercise's numbers as its sheet changes them: for every set and side at once, for
/// one set, or for one side, and what going back and forth between those keeps.
@Suite("Changing what was logged")
struct SetsDraftTests {
    private let locale = Locale(identifier: "en_US")

    /// An exercise's sets by their sides, left then right or one of no side; nil for a side never
    /// logged.
    private func draft(
        _ id: String,
        _ sets: [[(reps: Int, pounds: Double)?]],
    ) throws -> SetsDraft {
        let row = UUID()
        let logged = sets.enumerated().flatMap { index, sides in
            zip(sides.count == 1 ? [Side?.none] : [.left, .right], sides)
                .compactMap { side, numbers in
                    numbers.map {
                        LogFixture.set(
                            id,
                            round: index + 1,
                            .reps($0.reps),
                            Weight($0.pounds, .pounds),
                            side: side,
                            row: row,
                        )
                    }
                }
        }
        let session = LogFixture.workoutSession(daysAgo: 0, logged)
        return try SetsDraft(#require(session.loggedExercises(in: .builtIn).first).sets)
    }

    private func squat(_ reps: [[Int?]]) throws -> SetsDraft {
        try draft("bulgarian-split-squat", reps.map { $0.map { $0.map { ($0, 30) } } })
    }

    private func reps(_ draft: SetsDraft) -> String {
        sides(draft, .target) ?? draft.value(of: .target, locale: locale).full
    }

    /// A set's sides in place of a value, as the card has them: "L 8 R 6".
    private func sides(_ draft: SetsDraft, _ part: PlanPart, dialed: Bool = false) -> String? {
        draft.sidesValue(of: part, dialed: dialed, locale: locale)?
            .map { "\($0.side.initial) \($0.value ?? "–")" }
            .joined(separator: " ")
    }

    private func changedSets(_ draft: SetsDraft) -> Int {
        Set(draft.edits.map(\.id.wholeSet)).count
    }

    /// Every number the workout would have with the changes kept.
    private func kept(_ draft: SetsDraft) -> [Int] {
        let edits = draft.edits
        return draft.logged.flatMap(\.editable).compactMap { set in
            let numbers = edits.first { $0.id == set.id }?.numbers
            return (numbers ?? set.numbers)?.target.amount
        }
    }

    private func down(_ row: inout WorkoutExercise) {
        row.step(.target, by: .down)
    }

    @Test("Alike, it opens Constant, one number a step changes for every set and side")
    func constant() throws {
        var draft = try squat([[8, 8], [8, 8], [8, 8]])
        #expect(!draft.isVariable(.target))
        #expect(!draft.isVariable(.weight))
        #expect(reps(draft) == "8")
        #expect(draft.edits.isEmpty)
        draft.changeAll(.target, by: down)
        #expect(reps(draft) == "7")
        #expect(kept(draft) == [7, 7, 7, 7, 7, 7])
        #expect(changedSets(draft) == 3)
    }

    @Test("A set's sides taken apart change alone, together again take the left's, and come back")
    func sides() throws {
        var draft = try squat([[8, 8], [8, 8], [8, 8]])
        let right = SetsDraft.Place(set: 1, side: 1)
        draft.setVariable(true, .target)
        draft.setSplit(true, 1, .target)
        draft.change(.target, at: right, by: down)
        draft.change(.target, at: right, by: down)
        #expect(reps(draft) == "L 8 R 6")
        #expect(kept(draft) == [8, 8, 8, 6, 8, 8])
        #expect(changedSets(draft) == 1)
        #expect(draft.spokenValue(of: .target, locale: locale)
            == "8 reps, left 8 reps and right 6 reps, and 8 reps")
        // The weight keeps its own.
        #expect(!draft.isSplit(1, .weight))

        draft.setSplit(false, 1, .target)
        #expect(draft.edits.isEmpty)
        draft.setSplit(true, 1, .target)
        #expect(kept(draft) == [8, 8, 8, 6, 8, 8])
    }

    @Test("Both sides stepped as one number, then taken apart, start alike")
    func splitAfterStep() throws {
        var draft = try squat([[8, 8], [8, 8]])
        draft.setVariable(true, .target)
        draft.change(.target, at: .init(set: 0, side: 0), by: down)
        draft.setSplit(true, 0, .target)
        #expect(kept(draft) == [7, 7, 8, 8])
    }

    @Test("Logged with sides that differ, it opens with that set's apart, and goes back to them")
    func opensSplit() throws {
        var draft = try squat([[8, 8], [8, 6]])
        #expect(draft.isVariable(.target))
        #expect([0, 1].map { draft.isSplit($0, .target) } == [false, true])
        #expect(draft.edits.isEmpty)
        draft.setSplit(false, 1, .target)
        #expect(kept(draft) == [8, 8, 8, 8])
        draft.setSplit(true, 1, .target)
        #expect(draft.edits.isEmpty)
    }

    @Test("Constant takes the first set's number for all, and Variable gives them back their own")
    func backAndForth() throws {
        var draft = try squat([[10, 10], [8, 6]])
        draft.setVariable(false, .target)
        #expect(kept(draft) == [10, 10, 10, 10])
        draft.changeAll(.target, by: down)
        draft.setVariable(true, .target)
        #expect(draft.edits.isEmpty)
        // Alike, they start from the number shared.
        var alike = try squat([[10, 10], [10, 10]])
        alike.changeAll(.target, by: down)
        alike.setVariable(true, .target)
        #expect(kept(alike) == [9, 9, 9, 9])
    }

    @Test("A side never logged reads a dash, has no menu, and is never given a number")
    func neverLogged() throws {
        var draft = try squat([[8, 8], [8, nil]])
        #expect(!draft.isVariable(.target))
        draft.setVariable(true, .target)
        #expect(!draft.canSplit(1, .target))
        #expect(draft.isSplit(1, .target))
        #expect(reps(draft) == "L 8 R –")
        #expect(draft.row(.target, at: .init(set: 1, side: 1)) == nil)
        draft.changeAll(.target, by: down)
        #expect(kept(draft) == [7, 7, 7])
    }

    @Test("A weight's list has its unit once, in the shape its ruler sets")
    func weights() throws {
        let sides: [[(reps: Int, pounds: Double)?]] = [[(8, 30), (8, 30)], [(8, 30), (8, 27.5)]]
        let draft = try draft("bulgarian-split-squat", sides)
        #expect(!draft.isVariable(.target))
        let unit = "\u{00A0}lb/side"
        #expect(self.sides(draft, .weight) == "L 30 R 27.5\(unit)")
        #expect(self.sides(draft, .weight, dialed: true) == "L 30.0 R 27.5\(unit)")
        let whole = try self.draft("bulgarian-split-squat", [sides[0], [(8, 27.5), (8, 27.5)]])
        #expect(whole.value(of: .weight, locale: locale).full == "30, 27.5\(unit)")
        #expect(whole.value(of: .weight, dialed: true, locale: locale).full
            == "30.0, 27.5\(unit)")
    }

    @Test("The first set whose sides differ is shown alone; with none, the list, then the range")
    func firstThatDiffers() throws {
        #expect(try reps(squat([[10, 10], [8, 6], [8, 6]])) == "L 8 R 6")
        #expect(try reps(squat([[10, 10], [8, 6], [7, 9]])) == "L 8 R 6")
        #expect(try reps(squat([[10, 10], [8, nil]])) == "L 8 R –")
        #expect(try reps(squat([[10, 10], [nil, 8]])) == "L – R 8")
        let whole = try squat([[8, 8], [6, 6]])
        #expect(reps(whole) == "8, 6")
        #expect(whole.value(of: .target, locale: locale).short == "6–8")
        // More sets than a line lists.
        let more = Array(repeating: [Int?](repeating: 8, count: 2), count: 5)
        #expect(try reps(squat(more + [[8, 6]])) == "L 8 R 6")
        #expect(try reps(squat(more + [[6, 6]])) == "6–8")
        // Asked for apart, but still alike.
        var alike = try squat([[10, 10], [8, 8]])
        alike.setSplit(true, 1, .target)
        #expect(reps(alike) == "10, 8")
    }

    @Test("Sets of no side have no sides to take apart, and one alone has nothing to vary")
    func noSides() throws {
        let draft = try draft("barbell-bench-press", [[(8, 135)], [(6, 135)]])
        #expect(reps(draft) == "8, 6")
        #expect(!draft.canSplit(0, .target))
        #expect(!draft.isSplit(0, .target))
        #expect(draft.canVary)
        #expect(try !self.draft("barbell-bench-press", [[(8, 135)]]).canVary)
    }

    @Test("A set of an exercise since deleted is there to read, with nothing to change")
    func deleted() throws {
        let draft = try draft("gone", [[(8, 45)], [(6, 45)]])
        #expect(draft.parts.isEmpty)
        #expect(draft.loggedValues(locale: locale).map(\.label) == ["Reps", "Weight"])
        #expect(draft.loggedValues(locale: locale).map(\.value) == ["8, 6", "45\u{00A0}lb"])
    }

    @Test("Every set stepped to the same number keeps it through Constant and back")
    func alikeAgain() throws {
        var draft = try squat([[8, 8], [8, 8]])
        draft.setVariable(true, .target)
        for set in 0 ... 1 {
            draft.change(.target, at: .init(set: set, side: 0), by: down)
        }
        draft.setVariable(false, .target)
        #expect(reps(draft) == "7")
        draft.setVariable(true, .target)
        #expect(kept(draft) == [7, 7, 7, 7])
    }

    @Test("With only right sides logged, a Constant number is still read out")
    func rightAlone() throws {
        let draft = try squat([[nil, 8]])
        #expect(!draft.isVariable(.target))
        #expect(reps(draft) == "8")
        #expect(draft.spokenValue(of: .target, locale: locale) == "8 reps")
    }

    /// A push-up holds no weight, so its first set, logged with one, can't be changed.
    @Test(
        "A set that can't be changed counts in whether they vary, and its weight is there to read",
    )
    func someUnchangeable() throws {
        let sets = [
            LogFixture.set("push-up", round: 1, .reps(12), Weight(30, .pounds)),
            LogFixture.set("push-up", round: 2, .reps(10)),
        ]
        let session = LogFixture.workoutSession(daysAgo: 0, sets)
        let draft = try SetsDraft(#require(session.loggedExercises(in: .builtIn).first).sets)
        #expect(draft.parts == [.target])
        #expect(reps(draft) == "12, 10")
        #expect(draft.loggedValues(locale: locale).map(\.label) == ["Weight"])
        #expect(draft.loggedValues(locale: locale).map(\.value) == ["30\u{00A0}lb, –"])
    }

    @Test("Sets that count different things each say what, and no step crosses between them")
    func mixed() throws {
        let sets = [
            LogFixture.set("push-up", round: 1, .reps(30)),
            LogFixture.set("push-up", round: 2, .time(seconds: 30)),
        ]
        let session = LogFixture.workoutSession(daysAgo: 0, sets)
        var draft = try SetsDraft(#require(session.loggedExercises(in: .builtIn).first).sets)
        #expect(draft.isVariable(.target))
        #expect(reps(draft) == "30\u{00A0}reps, 30s")
        #expect(draft.spokenValue(of: .target, locale: locale) == "30 reps and 30 seconds")
        draft.changeAll(.target, by: down)
        #expect(draft.edits.map(\.numbers.target) == [.reps(29)])
    }

    /// Reps alike and each set at its own weight, the last logged in kilograms in an app that
    /// reads pounds.
    @Test("A number changed leaves each set's other number as logged, in the unit it was logged in")
    func otherNumberStays() throws {
        let row = UUID()
        let weights = [Weight(135, .pounds), Weight(145, .pounds), Weight(65, .kilograms)]
        let logged = weights.enumerated().map { index, weight in
            LogFixture.set("barbell-bench-press", round: index + 1, .reps(8), weight, row: row)
        }
        let session = LogFixture.workoutSession(daysAgo: 0, logged)
        let sets = try #require(session.loggedExercises(in: .builtIn).first).sets
        func stored(_ draft: SetsDraft) -> [SetNumbers] {
            draft.edits.reduce(session) { $0.correcting($1.id, to: $1.numbers) }.sets.map(\.numbers)
        }

        var fewer = SetsDraft(sets)
        #expect(!fewer.isVariable(.target))
        #expect(fewer.isVariable(.weight))
        fewer.changeAll(.target, by: down)
        #expect(stored(fewer) == weights.map { SetNumbers(target: .reps(7), weight: $0) })

        var heavier = SetsDraft(sets)
        heavier.change(.weight, at: .init(set: 0, side: 0)) { $0.step(.weight, by: .up) }
        #expect(stored(heavier) == [Weight(140, .pounds), weights[1], weights[2]].map {
            SetNumbers(target: .reps(8), weight: $0)
        })
    }
}

extension ReviewedSet {
    /// What of it can be put right.
    var editable: [ReviewedSide] {
        sides.filter { $0.canChange(.target) }
    }
}

extension ReviewedSide {
    var parts: [PlanPart] {
        [.target, .weight].filter(canChange)
    }
}
