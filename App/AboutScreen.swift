import DesignSystem
import SwiftUI

/// About, pushed from its row at the bottom of Settings: one card, its rows (`InfoRow`) split by
/// the separator: the privacy policy, which opens in the browser; Contact, the support address,
/// which starts an email to it; and the version with its build in parentheses, to quote in one.
/// App Review asks for the first two inside the app (guidelines 5.1.1 and 1.5).
struct AboutScreen: View {
    static let privacyPolicy = URL(string: "https://plusplus.fit/privacy/")!
    static let supportAddress = "support@plusplus.fit"
    static let supportEmail = URL(string: "mailto:support@plusplus.fit")!

    @Environment(\.openURL) private var openURL
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        ScrollView {
            card
                .padding(Spacing.md)
        }
        .background { Color.pp(.background).ignoresSafeArea() }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var card: some View {
        VStack(spacing: 0) {
            InfoRow(
                "Privacy policy",
                destination: .outside(hint: "Opens in your browser") {
                    openURL(Self.privacyPolicy)
                },
            )
            separator
            InfoRow(
                "Contact",
                value: Self.supportAddress,
                destination: .outside(hint: "Starts an email") { openURL(Self.supportEmail) },
            )
            separator
            InfoRow("Version", value: Self.version)
        }
        .settingsCard()
    }

    /// The app's version and build, "1.0.0 (640)", as its bundle has them.
    private static var version: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        return "\(version) (\(build))"
    }

    /// As the Appearance card's (`AppearanceChoice`): two pixels thick.
    private var separator: some View {
        Rectangle()
            .fill(.pp(.separator))
            .frame(height: 2 / displayScale)
    }
}

#Preview {
    NavigationStack {
        AboutScreen()
    }
    .sheetGround()
}
