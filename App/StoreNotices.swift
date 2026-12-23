import DesignSystem
import SwiftUI

/// In place of the whole app while the store on disk was saved by a newer version of it
/// (`Store.SavedByNewerVersion`): the workouts are safe, as the store was left as it was, and
/// the newer version opens them. Its key opens the app's page in TestFlight, where its builds
/// come from, or, on a phone without TestFlight, TestFlight's page in the App Store. Nothing is
/// opened under it, so nothing can be logged that would then be lost, and
/// nothing writes: no workout, Watch, Lock Screen card, or Apple Health.
struct UpdateScreen: View {
    @Environment(\.openURL) private var openURL

    /// The app's page in the TestFlight app, by its App Store Connect id.
    static let testFlight = URL(string: "itms-beta://beta.itunes.apple.com/v1/app/6808082840")!
    /// TestFlight in the App Store, for a phone that hasn't it.
    static let getTestFlight = URL(string: "https://apps.apple.com/app/testflight/id899247664")!

    var body: some View {
        NoticeScreen(
            title: "Your workouts are safe",
            message: "A newer version of PlusPlus saved them.\nUpdate to open them.",
            key: "Update PlusPlus",
        ) {
            openURL(Self.testFlight) { opened in
                if !opened {
                    openURL(Self.getTestFlight)
                }
            }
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
