import Foundation
import Testing
@testable import WorkoutRules

/// The Watch, the Live Activity, and VoiceOver on a workout swapped partway: each names the
/// exercise, and its set of how many, that the phone's screen does (`WorkoutParts`).
@Suite("A workout swapped partway, off the phone's screen")
struct WorkoutPartsElsewhereTests {
    private static let all = PartsFixture.swapped + PartsFixture.whole
    private static let locale = WatchFaceTests.locale

    /// A second after each tap, in the rest it begins, and with that rest over.
    @Test("Each names the set up as the phone does", arguments: all, [1.0, 99])
    func sameSet(fixture: PartsFixture, after seconds: Double) throws {
        for (index, live) in try fixture.steps().enumerated().dropFirst() {
            let now = JumpFixture.at(Double(index) * 100 + seconds)
            let shown = live.parts.shown
            let set = try #require(shown.currentSet)
            let item = try #require(shown.row(of: set))
            let sets = item.plan.sets

            let card = try #require(live.activityUpdate(at: now, locale: Self.locale)?.state)
            #expect(card.line == item.exercise.name)
            #expect(card.place.map { [$0.number, $0.total] }
                == (sets > 1 ? [set.round, sets] : nil))

            let row = try #require(
                live.watchList(locale: Self.locale).first { $0.dot == .current },
            )
            #expect(row.name == item.exercise.name)
            #expect(row.detail == "\(set.round) of \(sets)")

            let face = try #require(live.watchFace(at: now, locale: Self.locale))
            if case .resting = live.situation(at: now), !face.isNext { continue }
            #expect(face.name == item.exercise.name)
            #expect(WatchFaceTests.plain(face.caption).hasPrefix("\(set.round) of \(sets)"))
            #expect(face.set == nil || face.set == live.currentSet, "The crown's is the real set")
        }
    }

    @Test("The Watch's list has the superset done and the one to do, its page set 1 of 2")
    func superset() throws {
        let live = try PartsFixture.firstOfSuperset.live()
        let list = live.watchList(locale: Self.locale)
        #expect(list.map(\.name)
            == ["Push-up", "Pull-up", "Incline push-up", "Pull-up", "Plank"])
        #expect(list.map(\.dot) == [.done, .done, .current, .toDo, .toDo])
        #expect(Set(list.map(\.id)).count == list.count)
        let face = try #require(live.watchFace(at: JumpFixture.at(500), locale: Self.locale))
        #expect(face.bars.count == 2)
        #expect(face.cameBy == .down, "Down from the round done, above it")
        #expect(live.activityUpdate(at: JumpFixture.at(500), locale: Self.locale)?
            .state.next?.text == "Pull-up")
    }

    @Test("Back from time away, VoiceOver hears the shown set that is up")
    func upNow() throws {
        let shown = try PartsFixture.alone.live().parts.shown
        let set = try #require(shown.currentSet)
        #expect(shown.upNow(at: JumpFixture.at(900)) == .set(set))
        #expect(set.round == 1)
    }
}
