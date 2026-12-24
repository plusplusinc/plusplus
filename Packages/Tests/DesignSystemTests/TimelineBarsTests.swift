import Foundation
import Testing
@testable import DesignSystem

@Suite("A finished workout's bars")
struct TimelineBarsTests {
    private let step = TimelineBars.width + TimelineBars.gap

    @Test("Each stands at its time where there is room")
    func atTheirTimes() {
        #expect(TimelineBars.places([0, 0.5, 1], width: 106) == [0, 50, 100])
        #expect(TimelineBars.places([], width: 106).isEmpty)
        #expect(TimelineBars.places([1], width: 106) == [100])
    }

    @Test("Sets done moments apart stand side by side, inside the width, even at its end")
    func apart() {
        for times in [[0, 0.01, 0.02], [0.98, 0.99, 1], [0.5, 0.5, 0.5], [0, 0.99, 1]] {
            let places = TimelineBars.places(times, width: 106)
            #expect(places.allSatisfy { (0 ... 100).contains($0) }, "\(places)")
            #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 >= step - 0.001 })
        }
    }

    @Test("More than fit go evenly across the width")
    func tooMany() {
        let places = TimelineBars.places(Array(repeating: 0.5, count: 51), width: 106)
        #expect(places.first == 0)
        #expect(places.last == 100)
        #expect(places[1] == 2)
    }
}
