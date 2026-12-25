import Foundation

/// The app's one way to PostHog: a closure, so everything above it is tested with a fake that
/// records what it was given, and only `live` uses the network. Written here rather than taken
/// from PostHog's SDK, which contacts PostHog as it is set up, before anyone has agreed to
/// anything, and adds the phone's model, language, time zone, and more to every event.
public struct UsageClient: Sendable {
    /// Sends the messages in one request; throws when PostHog didn't take them.
    public var send: @Sendable ([UsageMessage]) async throws -> Void

    public init(send: @escaping @Sendable ([UsageMessage]) async throws -> Void) {
        self.send = send
    }

    public struct Refused: Error {
        public let status: Int?
    }

    /// PostHog, for the project whose public token is `token`.
    public static func live(token: String) -> Self {
        // Nothing kept between requests: no cookie, no cache.
        let session = URLSession(configuration: .ephemeral)
        return Self { messages in
            let (_, response) = try await session.data(for: request(messages, token: token))
            let status = (response as? HTTPURLResponse)?.statusCode
            guard let status, (200 ..< 300).contains(status) else {
                throw Refused(status: status)
            }
        }
    }

    static func request(_ messages: [UsageMessage], token: String) throws -> URLRequest {
        guard let url = URL(string: "https://us.i.posthog.com/batch/") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        // The system's own names the app's build and the version of iOS.
        request.setValue("PlusPlus", forHTTPHeaderField: "User-Agent")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        request.httpBody = try encoder.encode(Batch(token: token, messages: messages))
        return request
    }

    private struct Batch: Encodable {
        let token: String
        let messages: [UsageMessage]

        enum CodingKeys: String, CodingKey {
            case token = "api_key"
            case messages = "batch"
        }
    }
}
