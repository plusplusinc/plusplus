/// What a background wake for the queued way (`WatchQueue`) still waits on: each message
/// delivered to be handled, and each send asked for to have gone to the system, as one still in
/// the app's memory is lost if watchOS ends the app with the wake.
struct QueueWake {
    /// Messages yielded to `WatchQueue.received`, and those the app has said it handled.
    var delivered = 0
    var handled = 0
    /// Runs of the transfers asked for, and those done.
    var transfersAsked = 0
    var transfersRun = 0

    var isSettled: Bool {
        handled >= delivered && transfersRun >= transfersAsked
    }
}
