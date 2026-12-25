import Foundation
import Health
import WorkoutStore

/// When the phone runs a workout session of its own (`AwakeSession`): through a workout the Watch
/// isn't in, where Health is on, and never beside the Watch's.
extension PhoneLink {
    /// Starts, pauses, or ends the phone's session for the workout as it stands: asked at each
    /// change to the workout or the link, and as the app comes to the front, as one asked for in
    /// the background may be refused. Doing nothing where nothing is due, it can be asked at any
    /// time.
    func settleAwake() {
        followLeftOpen()
        awakeStep { link in
            // One left open holds nothing awake: it may be a forgotten one, all night. The Watch
            // app opening ends it too, so the Watch's session doesn't come up beside it.
            guard let running = link.running, !link.isConnected, !link.isOpeningWatch,
                  link.session?.leftOpen(at: link.now()) == nil, await link.awake.isAllowed()
            else {
                await link.awake.end()
                return
            }
            if !running.isPaused, link.joinedByWatch != running.id {
                await link.awake.start(running.id)
            }
            await link.awake.setPaused(running.isPaused)
        }
    }

    /// At launch: a session a killed app left running goes on with its workout, or ends, and a
    /// workout in progress with none left starts one. Taken back first, so there are never two.
    func recoverAwake() {
        awakeStep { link in
            await link.awake.recover(link.running?.id)
            link.settleAwake()
        }
    }

    /// The workout session the Watch last joined, in a launch before this one too: it may run on
    /// there out of reach, so the phone starts none for it.
    var joinedByWatch: UUID? {
        get { defaults.string(forKey: "joinedByWatch").flatMap(UUID.init) }
        set { defaults.set(newValue?.uuidString, forKey: "joinedByWatch") }
    }

    /// Asks again as the workout becomes one left open, which nothing else says.
    private func followLeftOpen() {
        awakeUntil?.cancel()
        guard let due = session?.leftOpenDate(at: now()) else { return }
        let left = due.timeIntervalSince(now())
        guard left > 0 else { return }
        awakeUntil = Task { [weak self, awake] in
            guard await (try? awake.wait(left)) != nil else { return }
            self?.settleAwake()
        }
    }

    /// Each step waits for the last, so an end asked during a start ends what that start made.
    private func awakeStep(_ step: @escaping (PhoneLink) async -> Void) {
        let previous = awakeSteps
        awakeSteps = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            await step(self)
        }
    }
}
