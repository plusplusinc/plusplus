import Foundation
import Testing
@testable import Session
@testable import WorkoutStore

/// Changes to the exercises the store refuses: each shows at once, and all land in order.
extension AppSessionRetryTests {
    @Test("A refused exercise change shows at once, keeps a refused edit, and lands after it")
    func customize() async throws {
        let session = try await fixture.launched()
        let bench = try #require(fixture.upper.exercises.first?.exercise)
        await fixture.refuse()
        session.save(fixture.upper.named("Upper two"))
        var settings = bench.settings
        settings.name = "Bench"
        await session.customize(bench.id, to: settings, weightUnit: .pounds)
        settings.name = "Flat bench"
        await session.customize(bench.id, to: settings, weightUnit: .pounds)
        await session.setNote("Seat on 4", of: bench.id, weightUnit: .pounds)
        #expect(session.current.name == "Upper two")
        for workout in session.listed {
            #expect(workout.exercises.map(\.exercise.name) == ["Flat bench"])
            #expect(workout.exercises.map(\.exercise.note) == ["Seat on 4"])
        }
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(fixture.upper.id) == session.current)
        #expect(try await fixture.relaunch().exercises(weightUnit: .pounds) == session.exercises)
    }

    @Test("A row of a created exercise the store refused is stored once the exercise is")
    func createdRow() async throws {
        let session = try await fixture.launched()
        await fixture.refuse("StoredExercise")
        let created = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        var workout = fixture.upper
        workout.exercises.append(WorkoutExercise(exercise: created, weightUnit: .pounds))
        session.save(workout)
        await session.writesTried()
        await session.open(fixture.lower.id, weightUnit: .pounds)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(workout.id)?.exercises.map(\.id)
            == workout.exercises.map(\.id))
    }

    @Test("Refused changes to the progressions show at once, and the last is stored")
    func progressions() async throws {
        let session = try await fixture.launched()
        await fixture.refuse("StoredProgression")
        session.change(.start("push-up", with: "ring-dip"))
        session.change(.remove("chin-up", from: "pull-ups"))
        await session.writesTried()
        #expect(session.exercises.progressions(with: "chin-up").isEmpty)
        #expect(try await fixture.relaunch().exercises().progressionChanges.isEmpty)
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.relaunch().exercises(weightUnit: .pounds) == session.exercises)
        #expect(session.exercises.progressionChanges.count == 2)
    }

    @Test(
        "A progression of a created exercise the store refused has it once the exercise is stored",
    )
    func createdMember() async throws {
        let session = try await fixture.launched()
        await fixture.refuse("StoredExercise")
        let created = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        session.change(.start(created.id, with: "inverted-row"))
        await session.writesTried()
        #expect(try await fixture.relaunch().exercises().progressionChanges.values.map(\.order)
            == [["inverted-row"]])
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.relaunch().exercises(weightUnit: .pounds) == session.exercises)
        #expect(session.exercises.progressions(with: created.id).count == 1)
    }

    @Test("A deleted exercise the store refused to delete leaves every workout, then the store")
    func deleteExercise() async throws {
        let session = try await fixture.launched()
        let created = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        var workout = fixture.upper
        workout.exercises.append(WorkoutExercise(exercise: created, weightUnit: .pounds))
        session.save(workout)
        await session.writesTried()
        await fixture.refuse()
        workout.exercises[1].plan.sets = 9
        session.save(workout)
        await session.deleteExercise(created.id, weightUnit: .pounds)
        #expect(session.current.exercises.map(\.id) == fixture.upper.exercises.map(\.id))
        await fixture.allow()
        await session.landWritesForLeaving()
        #expect(try await fixture.stored(workout.id) == session.current)
        #expect(try await fixture.relaunch().lastNumbers()[created.id] == nil)
    }

    @Test("An exercise change the store keeps refusing holds back no other exercise's")
    func refusedAlone() async throws {
        let session = try await fixture.launched()
        let bench = try #require(fixture.upper.exercises.first?.exercise)
        await fixture.refuse("StoredExercise")
        _ = await session.create(
            CreatedExercise(name: "Ring row with rotation", muscleGroups: [.back]),
        )
        await session.setNote("Seat on 4", of: bench.id, weightUnit: .pounds)
        session.save(session.current.named("Upper two"))
        await session.writesTried()
        let stored = try #require(try await fixture.stored(fixture.upper.id))
        #expect(stored.name == "Upper two")
        #expect(stored.exercises.first?.exercise.note == "Seat on 4")
    }
}
