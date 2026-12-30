/// The one task that plays a motion's timed beats, as the workout screen's Start, a logged set,
/// and End, held so that what stops a sequence can cancel it. Not observed, as `RowFrames` isn't:
/// nothing is drawn from it.
public final class SequenceTask {
    private var task: Task<Void, Never>?

    public init() { }

    /// Cancels the sequence playing, if one is, and plays `beats`. Made in the caller's turn, as
    /// a `Task { }` would be, so its first statement runs on a later turn of the run loop.
    public func run(_ beats: @escaping @MainActor () async throws -> Void) {
        task?.cancel()
        task = Task { try? await beats() }
    }

    public func cancel() {
        task?.cancel()
    }

    /// Returns once the last sequence run has ended, cancelled or not. For tests.
    func ended() async {
        await task?.value
    }
}

/// Sleeps to `deadline`, then throws if the sequence was cancelled meanwhile: a sleep that had
/// already ended when it was cancelled resumes without throwing.
public func beat(until deadline: ContinuousClock.Instant) async throws {
    try await Task.sleep(until: deadline, tolerance: .zero, clock: .continuous)
    try Task.checkCancellation()
}

/// Resumes on a later turn of the run loop, after the update the caller's changes go into, or
/// throws if the sequence was cancelled meanwhile.
public func laterTurn() async throws {
    await Task.yield()
    try Task.checkCancellation()
}
