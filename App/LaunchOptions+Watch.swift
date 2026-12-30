#if DEBUG
import Foundation
import Health
import Session
import WorkoutStore

/// A Watch for the simulator, which has none paired: what the phone would hear of one.
extension LaunchOptions {
    /// `-seedWatch paired`: a Watch with the app on it that never joins the workout; `connected`,
    /// one that joins three seconds into it. `-heartRateFeed "72,75,80"`, with `connected`: then
    /// sends these, five seconds apart, the first five seconds after it joined, and no more.
    static func watch(for session: AppSession) -> (mirror: WorkoutMirror, queue: WatchQueue)? {
        guard let seeded = UserDefaults.standard.string(forKey: "seedWatch") else { return nil }
        let (events, watch) = AsyncStream.makeStream(of: MirrorEvent.self)
        if seeded == "connected" {
            Task { await run(watch, for: session) }
        }
        var queue = WatchQueue.unavailable
        queue.hasWatch = AsyncStream { $0.yield(true) }
        return (WorkoutMirror(events: events, send: { _ in }), queue)
    }

    private static func run(
        _ watch: AsyncStream<MirrorEvent>.Continuation,
        for session: AppSession,
    ) async {
        while session.workoutSession == nil {
            try? await Task.sleep(for: .milliseconds(100))
        }
        try? await Task.sleep(for: .seconds(3))
        watch.yield(.connected)
        let feed = UserDefaults.standard.string(forKey: "heartRateFeed") ?? ""
        for beats in feed.split(separator: ",").compactMap({ Double($0) }) {
            try? await Task.sleep(for: .seconds(5))
            guard let id = session.workoutSession?.id else { return }
            let reading = WireHeartRate(HeartRate(beatsPerMinute: beats, at: .now))
            if let data = try? LinkMessage(session: id, body: .heartRate(reading)).encoded() {
                watch.yield(.received(data))
            }
        }
    }
}
#endif
