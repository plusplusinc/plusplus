import Foundation
import Testing
@testable import WorkoutStore

/// How a time is handed to an open row in its parts, each unit kept by its id, so "55s" keeps
/// its place as "0m" arrives beside it; and what has no parts.
@Suite("Time parts")
struct TimePartsTests {
    private static let english = Locale(identifier: "en_US")

    @Test("A time's units come in order, each its number and its unit, the space after it kept")
    func splitsByUnit() {
        let time = TimeText.parts(seconds: 95, locale: Self.english)
        #expect(time.units.map(\.id) == ["minutes", "seconds"])
        #expect(time.units.map(\.number) == ["1", "35"])
        #expect(time.units.map(\.unit) == ["m\u{00A0}", "s"])
        #expect(TimeText.parts(seconds: 55, locale: Self.english).units.map(\.id) == ["seconds"])
    }

    @Test("The same unit keeps its id and text as the time changes shape")
    func unitKeepsIdentity() throws {
        let closed = try #require(TimeText.parts(seconds: 55, locale: Self.english).units.first)
        let open = try #require(WorkoutExercise.dialedTimeParts(55, locale: Self.english).units
            .last)
        #expect(open == closed)
    }

    @Test("A locale's longer unit comes whole")
    func germanUnits() {
        let time = TimeText.parts(seconds: 95, locale: Locale(identifier: "de_DE"))
        #expect(time.units.map(\.unit) == ["min\u{00A0}", "s"])
    }

    @Test("A per-side time is its units, the last with a no-break space, then its words")
    func perSide() throws {
        let plank = try WorkoutExercise.builtIn("Side plank") { $0.target = .time(seconds: 60) }
        let time = try #require(plank.timeParts(of: .target, dialed: true, locale: Self.english))
        #expect(time.units.map(\.number) == ["1", "0"])
        #expect(time.units.map(\.unit) == ["m\u{00A0}", "s\u{00A0}"])
        #expect(time.words == "per side")
        #expect(time.text == "1m\u{00A0}0s\u{00A0}per side")
        #expect(plank.value(of: .target, locale: Self.english) == "1m\u{00A0}per side")
    }

    @Test("No rest is a word in place of a time")
    func word() {
        let none = WorkoutExercise.restParts(0, dialed: false, locale: Self.english)
        #expect(none.units.isEmpty)
        #expect(none.text == "None")
    }

    @Test("Sets, reps, and a weight have no time parts")
    func notTimes() throws {
        let curl = try WorkoutExercise.builtIn("Biceps curl")
        for part in [PlanPart.sets, .target, .weight] {
            #expect(curl.timeParts(of: part, dialed: false) == nil)
        }
        #expect(curl.timeParts(of: .rest, dialed: false) != nil)
    }

    @Test("A time's parts read as the system's own text, in every locale's shape")
    func textIsTheFormatters() {
        let locales = ["en_US", "de_DE", "ja_JP", "fr_FR", "ar", "he_IL", "fa_IR", "ko_KR"]
        for locale in locales.map(Locale.init(identifier:)) {
            for seconds in stride(from: 0, through: 600, by: 5) {
                let system = Duration.seconds(seconds)
                    .formatted(
                        .units(allowed: [.minutes, .seconds], width: .narrow)
                            .locale(locale),
                    )
                    .replacing(" ", with: "\u{00A0}")
                #expect(TimeText.parts(seconds: seconds, locale: locale).text == system)
            }
        }
    }
}
