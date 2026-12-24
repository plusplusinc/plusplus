import DesignSystem
import Health
import SwiftUI

/// The Watch app with no workout running: the "++", "No workout running", and where to start
/// one. Start on the phone brings the app up by itself on the workout's set page.
///
/// With Apple Health off on the phone (`HealthAccess.refusesWorkouts`) no workout can come, so it
/// says that instead, and how to turn it on: in the Health app, in the words of the phone's
/// Settings (`HealthChoice`), or, never asked, where Health doesn't list the app yet, from
/// Settings itself. It goes back as the phone says workouts are allowed. Either, longer than a
/// small Watch at large text, scrolls with the crown.
struct IdlePage: View {
    /// The phone's Health access, once told.
    var phoneHealth: HealthAccess?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let turnOn {
            scrolling(words(title: "Health is off", detail: turnOn))
        } else {
            let words = words(
                title: "No workout running",
                detail: "Start one on your iPhone and it opens here.",
            )
            // The largest size a Watch comes set to, at which the words fit every Watch.
            if textSize <= .xLarge {
                words
            } else {
                scrolling(words)
            }
        }
    }

    /// From under the clock to the screen's foot, so nothing scrolls up beside the clock.
    private func scrolling(_ words: some View) -> some View {
        WholeScreen { _, _ in
            ScrollView {
                words
                    .padding(.bottom, WatchPage.leastInk)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .clipped()
            .padding(.top, WatchPage.topInset)
        }
    }

    private func words(
        title: LocalizedStringKey,
        detail: LocalizedStringKey,
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: "++")
                .ppWatchFont(.mark)
                .foregroundStyle(Color.pp(.accent))
                .accessibilityHidden(true)
            Text(title)
                .ppWatchFont(.title)
                .foregroundStyle(Color.pp(.textPrimary))
            Text(detail)
                .ppWatchFont(.body)
                .foregroundStyle(Color.pp(.textSecondary))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, WatchPage.sideInset)
    }

    /// How to turn Health on, where it is off, short enough to read on a 40 mm Watch without
    /// scrolling at the default text size. The phone's app reads a change made in Health, and
    /// tells the Watch, once it is next opened, as it is to start a workout.
    private var turnOn: LocalizedStringKey? {
        switch phoneHealth {
        case .off:
            "In Health on your iPhone, tap your picture, then Privacy › Apps › PlusPlus."
        case .notAsked:
            "In PlusPlus on your iPhone, open Settings and tap Sync to Apple Health."
        case .on, .unavailable, nil:
            nil
        }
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
    var phoneHealth: HealthAccess?

    static let wait = Duration.seconds(1.5)
    /// The mark's size, in the idle page's "++"s.
    private static let markScale: CGFloat = 2

    private var isIdle: Bool {
        hasSettled && !isStarting
    }

    var body: some View {
        ZStack {
            if isIdle {
                IdlePage(phoneHealth: phoneHealth)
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
