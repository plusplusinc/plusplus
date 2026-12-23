import DesignSystem
import StoreKit
import SwiftUI

/// In place of the whole app while the store on disk was saved by a newer version of it
/// (`Store.SavedByNewerVersion`): the workouts are safe, as the store was left as it was, and
/// the newer version opens them. Its key opens the page the update comes from (`UpdateSource`).
/// Nothing is opened under it, so nothing can be logged that would then be lost, and nothing
/// writes: no workout, Watch, Lock Screen card, or Apple Health.
struct UpdateScreen: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        NoticeScreen(
            title: "Your workouts are safe",
            message: "A newer version of PlusPlus saved them.\nUpdate to open them.",
            key: "Update PlusPlus",
        ) {
            Task { await openUpdate() }
        }
    }

    private func openUpdate() async {
        let source = await UpdateSource.current()
        openURL(source.page) { opened in
            if !opened, let fallback = source.fallback {
                openURL(fallback)
            }
        }
    }
}

/// Where this copy of the app gets its updates. One build can reach a phone from either, so it is
/// read from the running app: every TestFlight copy runs in StoreKit's sandbox, and an App Store
/// copy in production.
enum UpdateSource {
    case appStore
    case testFlight

    /// Read on the tap, not at launch, since StoreKit may ask the network. When it can't say,
    /// the App Store, where all but the beta's few come from.
    static func current() async -> Self {
        guard let copy = try? await AppTransaction.shared else { return .appStore }
        // Unverified is enough to choose a page.
        return copy.unsafePayloadValue.environment == .production ? .appStore : .testFlight
    }

    /// The app's page, by its App Store Connect id.
    var page: URL {
        switch self {
        case .appStore: URL(string: "https://apps.apple.com/app/id6808082840")!
        case .testFlight: URL(string: "itms-beta://beta.itunes.apple.com/v1/app/6808082840")!
        }
    }

    /// Where to go when the page can't open: a phone without TestFlight gets TestFlight's own
    /// page in the App Store.
    var fallback: URL? {
        switch self {
        case .appStore: nil
        case .testFlight: URL(string: "https://apps.apple.com/app/testflight/id899247664")!
        }
    }
}

/// In place of the workout while the launch couldn't read what was saved (`Store.launch`):
/// nothing is opened under it, so no new workout is saved beside the one in progress, and
/// nothing writes. Try again reads again (`tryAgain`).
struct UnreadScreen: View {
    let tryAgain: () -> Void

    var body: some View {
        NoticeScreen(
            title: "Your workouts didn’t open",
            message: "PlusPlus couldn’t read them just now, and will change nothing until it can.",
            key: "Try again",
            action: tryAgain,
        )
    }
}

#Preview("Update") {
    UpdateScreen()
}

#Preview("Unread") {
    UnreadScreen { }
}
