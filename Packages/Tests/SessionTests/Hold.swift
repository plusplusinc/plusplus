/// Something a test holds until it lets go: `waited()` returns once `letGo()` is called, before
/// or after. For a read or a landing a test needs another step to overtake.
struct Hold {
    private let stream: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream(of: Void.self)
    }

    func waited() async {
        for await _ in stream {
            break
        }
    }

    func letGo() {
        continuation.yield()
    }
}
