import Foundation
import Testing
import WorkoutStore
@testable import Session

@Suite("Heart rate read ahead for the workouts in view in Log")
@MainActor
struct LoggedHeartRatesTests {
    private let rates = LoggedHeartRates()
    private let first = WorkoutSession.ID()
    private let second = WorkoutSession.ID()

    @Test("Each in view is read once, and one out of view is let go")
    func keeps() async {
        var reads: [WorkoutSession.ID] = []
        let read = { (id: WorkoutSession.ID) -> HealthHeartRate? in
            reads.append(id)
            return .nothing
        }
        rates.keep([first], read: read)
        rates.keep([first, second], read: read)
        await rates.wait(for: first, upTo: .seconds(5))
        await rates.wait(for: second, upTo: .seconds(5))
        #expect(rates.known == [first: .nothing, second: .nothing])
        rates.keep([second], read: read)
        #expect(rates.known == [second: .nothing])
        #expect(reads == [first, second])
        rates.forget()
        #expect(rates.known.isEmpty)
    }

    @Test("A tap waits only so long for a slow read, which is still known once it comes")
    func waits() async {
        let (answers, answer) = AsyncStream.makeStream(of: HealthHeartRate.self)
        rates.keep([first]) { _ in
            for await answer in answers {
                return answer
            }
            return nil
        }
        await rates.wait(for: first, upTo: .milliseconds(1))
        #expect(rates.known.isEmpty)
        answer.yield(.nothing)
        // Far longer than it takes: the answer ends the wait.
        await rates.wait(for: first, upTo: .seconds(60))
        #expect(rates.known == [first: .nothing])
    }
}
