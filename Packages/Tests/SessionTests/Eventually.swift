/// Whether `condition` comes true, checked each turn of the main actor. The time limit only ends
/// a wait that would never end: these tests share the main actor, and on Xcode Cloud's cold
/// simulator it can be busy for seconds as they all set up at once (a 2 or 3 second limit
/// failed every wait for the link there), so a short one fails tests that are only waiting.
@MainActor
func eventually(within limit: Duration = .seconds(30), _ condition: () -> Bool) async -> Bool {
    let start = ContinuousClock.now
    while !condition() {
        guard ContinuousClock.now - start < limit else { return false }
        try? await Task.sleep(for: .milliseconds(20))
    }
    return true
}
