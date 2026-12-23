import SwiftUI

/// A whole screen in place of the app's own, for the rare time the app can't open what it saved:
/// the green "++" mark, what happened as a title, what the person can do under it in the
/// secondary gray, all centered in the room above the one key, which does it (`primaryKeyBar`).
/// Nothing else on it takes a touch. At the largest text sizes the words scroll above the key.
///
/// VoiceOver reads the title, a header, then the words under it, then the key; the mark is
/// decoration and left out.
public struct NoticeScreen: View {
    private let title: String
    private let message: String
    private let key: String
    private let action: () -> Void

    /// The mark's size: well over the title's, between `largeTitle` and the next step, scaling
    /// as `largeTitle` does.
    @ScaledMetric(relativeTo: .largeTitle) private var markSize: CGFloat = 44

    public init(
        title: String,
        message: String,
        key: String,
        action: @escaping () -> Void,
    ) {
        self.title = title
        self.message = message
        self.key = key
        self.action = action
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    Text(verbatim: "++")
                        .font(.system(size: markSize, weight: .bold, design: .monospaced))
                        .foregroundStyle(.pp(.accent))
                        .accessibilityHidden(true)
                        .padding(.bottom, Spacing.lg)
                    Text(title)
                        .ppFixedTitleFont()
                        .foregroundStyle(.pp(.textPrimary))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, Spacing.sm)
                    Text(message)
                        .font(.ppNote)
                        .foregroundStyle(.pp(.textSecondary))
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
                .padding(.vertical, Spacing.lg)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Color.pp(.background).ignoresSafeArea())
        .primaryKeyBar(isPresented: true) {
            Button(key, action: action)
        }
    }
}

#Preview {
    NoticeScreen(
        title: "Your workouts are safe",
        message: "A newer version of PlusPlus saved them. Update to open them.",
        key: "Update PlusPlus",
    ) { }
}
