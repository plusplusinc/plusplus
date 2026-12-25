import Foundation
import Synchronization
import Usage

/// A PostHog that records each request it takes, or refuses them, or holds the next one.
final class FakeUsage: Sendable {
    struct Offline: Error { }

    let taken = Mutex<[[UsageMessage]]>([])
    let isOffline = Mutex(false)
    let holdsNext = Mutex(false)
    private let held = Mutex<CheckedContinuation<Void, Never>?>(nil)
    private let holds: AsyncStream<Void>
    private let hold: AsyncStream<Void>.Continuation

    init() {
        (holds, hold) = AsyncStream.makeStream()
    }

    /// Everything taken, as PostHog reads it: each message's JSON.
    var events: [UsageJSON] {
        taken.withLock { $0.flatMap(\.self) }.map(UsageJSON.init)
    }

    /// Returns once a request is held.
    func requestHeld() async {
        var held = holds.makeAsyncIterator()
        _ = await held.next()
    }

    func release() {
        held.withLock {
            $0?.resume()
            $0 = nil
        }
    }

    var client: UsageClient {
        UsageClient { messages in
            if self.holdsNext.withLock({ holds in
                defer { holds = false }
                return holds
            }) {
                await withCheckedContinuation { done in
                    self.held.withLock { $0 = done }
                    self.hold.yield()
                }
            }
            if self.isOffline.withLock({ $0 }) {
                throw Offline()
            }
            self.taken.withLock { $0.append(messages) }
        }
    }
}

/// A message as it leaves the phone, read back from its JSON.
nonisolated struct UsageJSON: Decodable, Equatable {
    var event: String
    var person: UUID
    var properties: [String: Value]

    enum CodingKeys: String, CodingKey {
        case event
        case person = "distinct_id"
        case properties
    }

    enum Value: Decodable, Equatable {
        case bool(Bool)
        case int(Int)
        case string(String)
        case marks([String: Bool])

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let bool = try? container.decode(Bool.self) {
                self = .bool(bool)
            } else if let int = try? container.decode(Int.self) {
                self = .int(int)
            } else if let string = try? container.decode(String.self) {
                self = .string(string)
            } else {
                self = try .marks(container.decode([String: Bool].self))
            }
        }
    }

    init(_ message: UsageMessage) {
        do {
            self = try JSONDecoder().decode(Self.self, from: JSONEncoder().encode(message))
        } catch {
            preconditionFailure("A usage message isn't JSON PostHog takes: \(error)")
        }
    }
}
