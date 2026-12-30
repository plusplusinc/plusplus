import DesignSystem
import SwiftUI

/// About, pushed from its row at the bottom of Settings: one card, its rows (`InfoRow`) split by
/// the separator: the privacy policy, which opens in the browser; Contact, the support address,
/// which starts an email to it; and the version with its build in parentheses, to quote in one.
/// A build from `scripts/device.sh` adds a row that shows its note again (`BuildNote`).
/// App Review asks for the first two inside the app (guidelines 5.1.1 and 1.5).
struct AboutScreen: View {
    static let privacyPolicy = URL(string: "https://plusplus.fit/privacy/")!
    static let supportAddress = "support@plusplus.fit"
    static let supportEmail = URL(string: "mailto:support@plusplus.fit")!

    @Environment(\.openURL) private var openURL
    #if DEBUG
    @State private var isBuildNoteShown = false
    #endif

    var body: some View {
        ScrollView {
            card
                .padding(Spacing.md)
        }
        .headerGround()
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
            CardSeparator()
            InfoRow(
                "Contact",
                value: Self.supportAddress,
                destination: .outside(hint: "Starts an email") { openURL(Self.supportEmail) },
            )
            CardSeparator()
            InfoRow("Version", value: Self.version)
            #if DEBUG
            if BuildNote.current != nil {
                CardSeparator()
                InfoRow("This build", destination: .screen { isBuildNoteShown = true })
                    .buildNoteAlert(isPresented: $isBuildNoteShown)
            }
            #endif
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
}

#Preview {
    NavigationStack {
        AboutScreen()
    }
    .sheetGround()
}
