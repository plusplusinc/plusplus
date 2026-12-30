import Foundation
import Health
import Testing
@testable import Session
@testable import WorkoutStore

/// The phone's Health access on the Watch, which Health's refusal of the mirrored session would
/// otherwise leave unexplained.
extension LinkBothEndsTests {
    @Test("The Watch hears Health is off on the phone, and that it was turned on in Health")
    func healthOffThenOn() async {
        health.access.withLock { $0 = .off }
        let link = launchLink()
        #expect(watch.phoneHealth == nil)
        await session.caughtUpHealth()
        #expect(await eventually { watch.phoneHealth == .off })

        // Turned on in the Health app; the phone's app reads it as it comes back to the front.
        health.access.withLock { $0 = .on }
        await session.caughtUpHealth()
        #expect(await eventually { watch.phoneHealth == .on })
        _ = link
    }

    @Test("Never asked is told apart, and Allow on Apple's sheet clears it")
    func neverAskedThenAllowed() async {
        health.access.withLock { $0 = .notAsked }
        // Read before the link is made, as Log's offer can.
        session.health.refresh()
        let link = launchLink()
        #expect(await eventually { watch.phoneHealth == .notAsked })
        await session.askToSaveToHealth()
        #expect(await eventually { watch.phoneHealth == .on })
        _ = link
    }

    @Test("A Start with Health off leaves the Watch nothing to wait for; with it on, it waits")
    func startWithHealthOff() async {
        let starting = Task { await watch.start() }
        #expect(await eventually { watch.isStarting })
        health.access.withLock { $0 = .off }
        let link = launchLink()
        await session.caughtUpHealth()
        #expect(await eventually { !watch.isStarting })
        starting.cancel()
        _ = link
    }
}
