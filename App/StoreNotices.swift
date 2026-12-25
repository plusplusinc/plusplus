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
    /// Read as the screen appears, so the key opens a page at once, never waiting on StoreKit.
    @State private var source = UpdateSource.unknown

    var body: some View {
        NoticeScreen(
            title: "Your workouts are safe",
            message: "A newer version of PlusPlus saved them.\nUpdate to open them.",
            key: "Update PlusPlus",
        ) {
            openURL(source.page) { opened in
                if !opened, let fallback = source.fallback {
                    openURL(fallback)
                }
            }
        }
        .task { source = await .current() }
    }
}

/// Where this copy of the app gets its updates. One build can reach a phone from either, so it is
/// read from the running app: every TestFlight copy runs in StoreKit's sandbox, and an App Store
/// copy in production.
enum UpdateSource {
    case appStore
    case testFlight
    /// StoreKit hasn't said, or couldn't: TestFlight is tried first, then the App Store, so a
    /// tester is never sent to a page without their build.
    case unknown

    static func current() async -> Self {
        guard let copy = try? await AppTransaction.shared else { return .unknown }
        // Unverified is enough to choose a page.
        return copy.unsafePayloadValue.environment == .production ? .appStore : .testFlight
    }

    /// The app's page, by its App Store Connect id.
    var page: URL {
        switch self {
        case .appStore: URL(string: "https://apps.apple.com/app/id6808082840")!
        case .testFlight, .unknown:
            URL(string: "itms-beta://beta.itunes.apple.com/v1/app/6808082840")!
        }
    }

    /// Where to go when the page can't open, on a phone without TestFlight: TestFlight's own page
    /// in the App Store for a TestFlight copy, else the app's.
    var fallback: URL? {
        switch self {
        case .appStore: nil
        case .unknown: Self.appStore.page
        case .testFlight: URL(string: "https://apps.apple.com/app/testflight/id899247664")!
        }
    }
}

/// In place of the workout while the launch couldn't open the store, as with the disk full, or
/// read what it holds: the workouts, the routine, or the exercises. Nothing is opened under it, so
/// no new workout is saved beside the one in progress, and nothing writes: no workout, Watch,
/// Lock Screen card, or Apple Health. Try again opens the store and reads it again (`tryAgain`).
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

extension View {
    /// While the store refuses what the screen shows, a quiet line over it that says so
    /// (`quietNotice(_:isShown:)`): the workout goes on, and is saved as soon as it can be, but the
    /// app closed first loses it. Full storage is the likely reason, never known to be the one.
    /// `hasRoomUnderBar` while a current exercise lands under the bar.
    func savingNotice(isShown: Bool, hasRoomUnderBar: Bool = false) -> some View {
        quietNotice(
            String(localized: "Not saving. Your iPhone may be full."),
            isShown: isShown,
            hasRoomUnderBar: hasRoomUnderBar,
        )
    }
}

#Preview("Update") {
    UpdateScreen()
}

#Preview("Unread") {
    UnreadScreen { }
}
