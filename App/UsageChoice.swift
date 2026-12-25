import DesignSystem
import Session
import SwiftUI

/// Usage data's card in Settings: the switch, everything that is sent and who it goes to, and,
/// once anything was, "Delete my usage data". The switch shares as Log's ask does, and turned off
/// sends nothing more. Delete asks first, in a centered alert, turns the switch off, and leaves in
/// its place the day it was asked for until PostHog must be done. The words here, the privacy
/// policy, and `App/PrivacyInfo.xcprivacy` say what `UsageEvent` sends.
struct UsageChoice: View {
    let usage: UsageSharing
    /// Shares from here on, beginning with the latest workout (`AppSession.shareUsage()`).
    let share: () async -> Void

    @State private var isAskingToDelete = false

    private static let sent = """
    The days you open the app, when you start and finish workouts, how many you’ve saved, and if \
    you have a routine. It goes to PostHog, an analytics company, under a random number. Never \
    exercises, weights, names, or anything from Apple Health.
    """

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SwitchRow(
                "Share usage data",
                hint: "",
                isOn: Binding { usage.isShared } set: { shares in
                    if shares {
                        Task { await share() }
                    } else {
                        usage.stop()
                    }
                },
            )
            caption(Self.sent)
                .padding(.bottom, Spacing.sm + Spacing.xs)
            if usage.hasSent {
                CardSeparator()
                Button { isAskingToDelete = true } label: {
                    Text("Delete my usage data")
                        .font(.ppRowTitle)
                        .foregroundStyle(.pp(.textPrimary))
                        .multilineTextAlignment(.leading)
                        .padding(.vertical, Spacing.sm + Spacing.xs)
                        .frame(maxWidth: .infinity, minHeight: Touch.minimum, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            } else if let asked = usage.deleteUnderWay(at: .now) {
                CardSeparator()
                caption("""
                You asked to delete your usage data on \
                \(asked.formatted(.dateTime.month(.wide).day())). It takes up to 30 days.
                """)
                .padding(.vertical, Spacing.sm + Spacing.xs)
            }
        }
        .settingsCard()
        .alert("Delete your usage data?", isPresented: $isAskingToDelete) {
            Button("Delete usage data", role: .destructive) { usage.requestDelete(at: .now) }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("""
            This also turns sharing off. The data will be gone within 30 days. Your workouts stay \
            on your iPhone.
            """)
        }
    }

    private func caption(_ words: String) -> some View {
        Text(words)
            .font(.ppCaption)
            .foregroundStyle(.pp(.textSecondary))
            .fixedSize(horizontal: false, vertical: true)
    }
}
