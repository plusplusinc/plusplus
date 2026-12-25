import Foundation
import Testing
@testable import WorkoutStore

/// How an exercise reads in a finished workout's list: what was done, folded up where its sets
/// are alike, and where it went off its plan.
@Suite("An exercise done, in its workout's list")
struct LoggedExerciseTextTests {
    private typealias Fixture = LogFixture
    private let locale = LogFixture.locale

    private func plain(_ text: String?) -> String? {
        text?.replacing("\u{00A0}", with: " ").replacing("\u{2060}", with: "")
    }

    private func exercise(_ id: String, _ sets: [LoggedSet]) -> LoggedExercise {
        Fixture.workoutSession(daysAgo: 0, sets).loggedExercises(in: .builtIn)[0]
    }

    /// Sets of `id`, each done at its reps and pounds, planned at `planned` or as done.
    private func sets(
        _ id: String,
        _ done: [(reps: Int, pounds: Double?)],
        planned: (reps: Int, pounds: Double?)? = nil,
    ) -> LoggedExercise {
        exercise(id, done.enumerated().map { index, set in
            let plan = planned ?? set
            return LoggedSet(
                row: Fixture.row,
                exerciseID: id,
                exerciseName: "Name",
                round: index + 1,
                side: nil,
                numbers: SetNumbers(
                    target: .reps(set.reps),
                    weight: set.pounds.map(Fixture.pounds),
                ),
                plannedNumbers: SetNumbers(
                    target: .reps(plan.reps),
                    weight: plan.pounds.map(Fixture.pounds),
                ),
                loggedAt: Fixture.now,
            )
        })
    }

    @Test("Sets alike are counted; those that differ are listed, their weights too")
    func done() {
        func text(_ exercise: LoggedExercise) -> String? {
            plain(exercise.doneText(locale: locale))
        }
        #expect(text(sets("barbell-bench-press", [(5, 55), (5, 55), (5, 55)]))
            == "3 × 5 reps · 55 lb")
        #expect(text(sets("pull-up", [(6, nil), (5, nil), (4, nil)])) == "6, 5, 4 reps")
        #expect(text(sets("goblet-squat", [(8, 65), (8, 65), (6, 65)])) == "8, 8, 6 reps · 65 lb")
        #expect(text(sets("goblet-squat", [(8, 55), (8, 60), (8, 65)]))
            == "3 × 8 reps · 55, 60, 65 lb")
        #expect(text(sets("barbell-bench-press", [(5, 55)])) == "5 reps · 55 lb")
        // More than a line holds: their range, after the count.
        #expect(text(sets("pull-up", (0 ..< 7).map { (12 - $0, nil) })) == "7 × 6–12 reps")
        #expect(text(sets("dumbbell-bench-press", [(10, 25), (10, 25)]))
            == "2 × 10 reps · 25 lb/side")
        let sidePlank = exercise("side-plank", (1 ... 3).flatMap { round in
            [Side.left, .right].map {
                Fixture.set("side-plank", round: round, .time(seconds: 45), side: $0)
            }
        })
        #expect(text(sidePlank) == "3 × 45s per side")
    }

    @Test("Sets in more than one measure, or some with no weight, each keep their own words")
    func unalike() {
        let mixed = exercise("plank", [
            Fixture.set("plank", round: 1, .reps(10)),
            Fixture.set("plank", round: 2, .time(seconds: 45)),
        ])
        #expect(plain(mixed.doneText(locale: locale)) == "10 · 0:45")
        #expect(plain(sets("goblet-squat", [(8, 65), (8, nil)]).doneText(locale: locale))
            == "8 × 65 lb · 8")
    }

    @Test("Against its plan in a word or two: a weight before reps, the farthest, else the total")
    func planNote() {
        func note(_ exercise: LoggedExercise) -> StandingNote? {
            exercise.planNote(locale: locale)
        }
        #expect(note(sets("pull-up", [(6, nil), (6, nil)])) == nil)
        let bench = { done in sets("barbell-bench-press", done, planned: (5, 45)) }
        #expect(note(bench([(5, 55), (4, 50)])) == .init(text: "10\u{A0}lb over", against: .more))
        #expect(note(bench([(5, 55), (5, 30)]))
            == .init(text: "15\u{A0}lb under", against: .less))
        #expect(
            note(bench([(5, 55), (5, 35)]))
                == .init(text: "10\u{A0}lb under", against: .less),
            "Of two as far, the one short",
        )
        let pullUp = { done in sets("pull-up", done, planned: (6, nil)) }
        #expect(note(pullUp([(6, nil), (5, nil), (4, nil)]))
            == .init(text: "3\u{A0}reps short", against: .less))
        #expect(note(pullUp([(6, nil), (7, nil)])) == .init(
            text: "1\u{A0}rep over",
            against: .more,
        ))
        #expect(note(pullUp([(5, nil), (7, nil)])) == nil, "They even out")
        let plank = exercise("plank", [
            Fixture.set("plank", .time(seconds: 45), planned: .time(seconds: 60)),
        ])
        #expect(note(plank) == .init(text: "15s short", against: .less))
    }

    @Test("Opened, the plan only where it differed, and the last time")
    func review() {
        func review(
            _ exercise: LoggedExercise,
            _ change: Change?,
            plannedSets: Int? = nil,
        ) -> ReviewText? {
            exercise.reviewText(change: change, plannedSets: plannedSets, locale: locale)
        }
        let heavier = sets("barbell-bench-press", [(4, 55), (5, 55)], planned: (5, 45))
        let text = review(heavier, .up(.weight(Fixture.pounds(5))))
        #expect(plain(text?.text) == "Planned 5 reps · 45 lb. 5 lb more than last time.")
        #expect(text?.spoken
            == "Planned 5 reps, 45 pounds, over and under plan. Up 5 pounds")
        let asPlanned = sets("pull-up", [(6, nil), (6, nil)])
        #expect(review(asPlanned, .same)?.text == "Same as last time.")
        #expect(review(asPlanned, nil) == nil)
        #expect(plain(review(asPlanned, .first, plannedSets: 3)?.text)
            == "Planned 3 sets. First time.")
    }

    @Test("Its row in words: what was done, and the plan only where it is told")
    func spoken() {
        let exercise = sets("barbell-bench-press", [(5, 55), (5, 55)], planned: (5, 45))
        #expect(exercise.spoken(change: .first, showsPlan: false, locale: locale)
            == "Name. First time. 2 sets of 5 reps, 55 pounds")
        #expect(exercise.spoken(change: nil, showsPlan: true, locale: locale)
            == "Name. 2 sets of 5 reps, 55 pounds. Planned 45 pounds, over plan")
        #expect(sets("pull-up", [(6, nil)]).spoken(
            change: nil,
            showsPlan: true,
            plannedSets: 2,
            locale: locale,
        ) == "Name. 6 reps. Planned 2 sets")
    }

    @Test("A set opens on its own numbers, or its sides on theirs; a deleted exercise's, on none")
    func rows() {
        let bench = sets("barbell-bench-press", [(5, 55)], planned: (5, 45)).sets(locale: locale)
        #expect(bench[0].editable.map(\.row.plan.weight) == [Fixture.pounds(55)])
        #expect(bench[0].editable.map(\.parts) == [[.target, .weight]])
        let side = exercise("side-plank", [
            Fixture.set("side-plank", .time(seconds: 45), side: .left),
            Fixture.set("side-plank", .time(seconds: 45), side: .right),
        ])
        #expect(side.sets(locale: locale)[0].editable.map(\.parts) == [[.target], [.target]])
        #expect(sets("gone", [(5, 55)]).sets(locale: locale)[0].editable.isEmpty)
        // A weight the exercise no longer holds: its sheet couldn't put it back.
        #expect(sets("push-up", [(5, 10)]).sets(locale: locale)[0].editable.isEmpty)
    }
}
