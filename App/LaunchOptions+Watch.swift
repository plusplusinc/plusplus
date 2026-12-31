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
    /// `-watchTaps "log@4,finish@9.5"`, with `connected`: taps on the wrist, in order, each that
    /// many seconds after it joined (`WristTap`), so what the phone shows for one can be recorded.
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
        Task { await tap(watch, for: session) }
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

    /// Sends `-watchTaps`, each made on the Watch's own copy of the workout as the phone holds it
    /// then, so its message is the one the Watch would send. Numbered from the clock, so a
    /// relaunch into the same workout sends none the phone takes for one it has applied.
    private static func tap(
        _ watch: AsyncStream<MirrorEvent>.Continuation,
        for session: AppSession,
    ) async {
        let joined = ContinuousClock.now
        let taps = UserDefaults.standard.string(forKey: "watchTaps") ?? ""
        var number = Int(Date.now.timeIntervalSince1970)
        for tap in taps.split(separator: ",").compactMap(WristTap.init) {
            try? await Task.sleep(until: joined + .seconds(tap.seconds), tolerance: .zero)
            guard let workoutSession = session.workoutSession else { return }
            var wrist = LinkedWorkout()
            wrist.take(
                LinkState(
                    rev: 0,
                    watchSeq: number,
                    plan: session.current,
                    session: workoutSession,
                ),
                for: workoutSession.id,
            )
            guard let live = wrist.live, let action = tap.action(in: live) else { continue }
            wrist.act(action, at: .now)
            number += 1
            let message = LinkMessage(session: workoutSession.id, body: .actions(wrist.pending))
            if let data = try? message.encoded() {
                watch.yield(.received(data))
            }
        }
    }
}

/// One of `-watchTaps`, as `<what>@<seconds>`; nil for one that doesn't read.
private struct WristTap {
    enum What: String {
        /// The set whose turn it is as it is tapped.
        case log
        case skipRest
        case pause
        case resume
        case finish
        case discard
    }

    let what: What
    let seconds: Double

    init?(_ text: Substring) {
        let parts = text.split(separator: "@")
        guard parts.count == 2, let what = What(rawValue: String(parts[0])),
              let seconds = Double(parts[1])
        else { return nil }
        self.what = what
        self.seconds = seconds
    }

    /// Nil for a log with every set logged.
    func action(in live: LiveWorkout) -> LiveWorkoutAction? {
        switch what {
        case .log: live.currentSet.map { .log($0) }
        case .skipRest: .skipRest
        case .pause: .pause
        case .resume: .resume
        case .finish: .finish
        case .discard: .discard
        }
    }
}
#endif
