import Foundation
import OSLog
import Usage

extension UsageClient {
    /// Where this build sends usage data the person shares: the PostHog project whose token the
    /// build has (`POSTHOG_PROJECT_TOKEN`), or, with none, nowhere, and it never asks. A debug
    /// build asks but only logs what it would send, so trying the app adds nothing to the real
    /// numbers; from an empty store, as the UI tests start, it doesn't ask, unless launched with
    /// `-seedUsage YES`.
    static var app: Self? {
        #if DEBUG
        guard !LaunchOptions.resetsStore || UserDefaults.standard.bool(forKey: "seedUsage") else {
            return nil
        }
        return Self { @MainActor messages in
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            let json = try String(bytes: encoder.encode(messages), encoding: .utf8) ?? ""
            Logger.app.info("Usage data, not sent: \(json, privacy: .public)")
        }
        #else
        let token = Bundle.main.object(forInfoDictionaryKey: "PostHogProjectToken") as? String
        guard let token, !token.isEmpty else { return nil }
        return .live(token: token)
        #endif
    }
}
