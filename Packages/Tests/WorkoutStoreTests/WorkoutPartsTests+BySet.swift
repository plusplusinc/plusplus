import Testing
@testable import WorkoutRules

/// Each set's own numbers, set from the sheet of an exercise shown in parts.
extension WorkoutPartsTests {
    @Test(
        "A number given to one set in a part's sheet is that set's alone, of the part tapped",
        arguments: all, [PlanPart.target, .weight],
    )
    func storesOneSet(fixture: PartsFixture, part: PlanPart) throws {
        var varied = try fixture.live()
        for index in varied.workout.exercises.indices {
            varied.workout.exercises[index].plan.repsBySet = SetValues(
                isVariable: true,
                values: [20, 18, 16, 14],
            )
        }
        // Turned Variable in the sheet, and each set's own from before.
        for live in try [fixture.live(), varied] {
            let parts = live.parts
            for shown in parts.shown.workout.exercises {
                guard var sheet = parts.editable(shown.id), sheet.canVary(part) else { continue }
                sheet.setVariable(true, part)
                let own = try #require(live.workout.exercises.first {
                    $0.id == parts.row(of: shown.id)
                })
                for round in shown.rounds {
                    var item = sheet
                    item.step(part, round: round, by: .up)
                    let stored = try #require(parts.storing(item))
                    let named = parts.planned(PlannedSet(row: shown.id, round: round, side: nil))
                    let changed = own.rounds.filter {
                        stored.plannedNumbers(round: $0) != own.plannedNumbers(round: $0)
                    }
                    #expect(changed == [named.round], "Set \(round) of \(shown.exercise.name)")
                }
            }
        }
    }

    /// As any superset begun does; the exercise only swapped in is a plain row until it grows.
    @Test("In a rest, the next exercise keeps its bars as its partner does, if it was begun")
    func barsInARest() throws {
        for (fixture, keeps) in [
            (PartsFixture.swappedBackInSuperset, true), (.firstOfSuperset, false),
        ] {
            let shown = try fixture.live().parts.shown
            let next = try #require(shown.currentSet).row
            let partner = try #require(shown.workout.partners(of: next).first).id
            #expect(shown.keepsBars(shown.progress(of: next), of: next, restingTo: next) == keeps)
            #expect(shown.keepsBars(shown.progress(of: partner), of: partner, restingTo: next))
        }
    }

    @Test("Each part with its exercise's sheet edits it, its sets from there on")
    func editsFromThere() throws {
        let parts = try PartsFixture.earlierUnloggedLastDone.live().parts
        let ids = parts.shown.workout.exercises.map(\.id)
        #expect(ids.map { parts.editable($0)?.plan.sets } == [2, nil, 1, 3])
        // Not down to where the later part, and with it the sheet's own, would be gone.
        let first = try #require(parts.editable(ids[0]))
        #expect(!first.canStep(.sets, by: .down))
        #expect(first.canStep(.sets, by: .up))
    }
}
