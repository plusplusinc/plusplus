import DesignSystem
import Session
import SwiftUI
import WorkoutStore

/// The period Log reads over, trailing in its bar and in a muscle group's screen's: "Oct 25 –
/// Nov 21", plain secondary text, not a control. Always there, empty until the log is read, so
/// the bar never puts the item in or takes it out. Its numbers are set in SF Mono, but the bar
/// draws a system font's monospaced design in the default one, in a run, a text of its own, or a
/// `UIFont`, so they show in SF Pro; only a named font kept its face.
struct LogPeriodText: View {
    let session: AppSession

    @Environment(\.locale) private var locale

    var body: some View {
        let calendar = Calendar.current
        let period = session.log?.period(now: session.now(), calendar: calendar)
        let text = period?.rangeText(locale: locale, calendar: calendar) ?? ""
        Text(AttributedString.monoNumbers(text, font: .ppRowDetailNumber))
            .font(.ppRowDetail)
            .foregroundStyle(.pp(.textSecondary))
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel(period?.spokenRange(locale: locale, calendar: calendar) ?? "")
            .accessibilityShown(period != nil)
            .hiddenBehindDrawer()
    }
}
