import DesignSystem
import SwiftUI

/// The Watch app with no workout running: the "++", "No workout running", and where to start
/// one. Start on the phone brings the app up by itself on the workout's set page.
struct IdlePage: View {
    /// Whether to say so, or show the "++" alone (`OpeningPage`).
    var showsWords = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "++")
                .ppWatchFont(.mark)
                .foregroundStyle(Color.pp(.accent))
                .accessibilityHidden(true)
            Group {
                Text("No workout running")
                    .ppWatchFont(.title)
                    .foregroundStyle(Color.pp(.textPrimary))
                Text("Start one on your iPhone and it opens here.")
                    .ppWatchFont(.body)
                    .foregroundStyle(Color.pp(.textSecondary))
            }
            .opacity(showsWords ? 1 : 0)
            .accessibilityHidden(!showsWords)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WatchPage.sideInset)
    }
}

/// The idle page as the app comes up, its "++" alone until it is known that no workout is on
/// its way. Start on the phone brings the app up a moment before the system says why, and the
/// workout comes a moment after that, so the words would show and go at every Start. They fade
/// in once the app has been up for `wait` with no Start, and at once after a workout.
struct OpeningPage: View {
    /// Start brought the app up, and its workout has yet to come (`WatchWorkout.isStarting`).
    let isStarting: Bool
    /// Whether the app has been up for `wait` since it launched or came back.
    @Binding var hasSettled: Bool

    static let wait = Duration.seconds(1.5)

    var body: some View {
        IdlePage(showsWords: hasSettled && !isStarting)
            .animation(WatchMotion.dimFade, value: hasSettled)
    }
}

#Preview {
    IdlePage()
        .preferredColorScheme(.dark)
}
