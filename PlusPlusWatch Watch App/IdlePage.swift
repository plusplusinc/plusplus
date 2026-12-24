import DesignSystem
import SwiftUI

/// The Watch app with no workout running: the "++", "No workout running", and where to start
/// one. Start on the phone brings the app up by itself on the workout's set page.
struct IdlePage: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "++")
                .ppWatchFont(.mark)
                .foregroundStyle(Color.pp(.accent))
                .accessibilityHidden(true)
            Text("No workout running")
                .ppWatchFont(.title)
                .foregroundStyle(Color.pp(.textPrimary))
            Text("Start one on your iPhone and it opens here.")
                .ppWatchFont(.body)
                .foregroundStyle(Color.pp(.textSecondary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WatchPage.sideInset)
    }
}

/// The app as it comes up: a large "++" alone in the middle of the screen, until it is known
/// that no workout is on its way. Start on the phone brings the app up a moment before the
/// system says why, and the workout comes a moment after that, so the idle page would show and
/// go at every Start. It fades in once the app has been up for `wait` with no Start, and is
/// there at once after a workout.
struct OpeningPage: View {
    /// Start brought the app up, and its workout has yet to come (`WatchWorkout.isStarting`).
    let isStarting: Bool
    /// Whether the app has been up for `wait` since it launched or came back.
    let hasSettled: Bool

    static let wait = Duration.seconds(1.5)
    /// The mark's size, in the idle page's "++"s.
    private static let markScale: CGFloat = 2

    private var isIdle: Bool {
        hasSettled && !isStarting
    }

    var body: some View {
        ZStack {
            if isIdle {
                IdlePage()
                    // Once the large "++" has gone, so its own "++" never shows beside it.
                    .transition(.opacity.animation(WatchMotion.dimFade.delay(0.25)))
            } else {
                Text(verbatim: "++")
                    .ppWatchFont(.mark, scale: Self.markScale)
                    .foregroundStyle(Color.pp(.accent))
                    .accessibilityLabel(Text(verbatim: "PlusPlus"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // The middle of the screen, not of the room under the time.
                    .ignoresSafeArea()
                    .transition(.opacity)
            }
        }
        .animation(WatchMotion.dimFade, value: isIdle)
    }
}

#Preview("Idle") {
    IdlePage()
        .preferredColorScheme(.dark)
}

#Preview("Opening") {
    OpeningPage(isStarting: true, hasSettled: false)
        .preferredColorScheme(.dark)
}
