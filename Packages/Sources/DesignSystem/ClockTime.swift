import Foundation

/// A time of day as a locale's clock writes it, 12- or 24-hour, whole and in its parts.
public struct ClockTime: Equatable, Sendable {
    /// "6:00 PM", or "18:00". Its space is a whole one, not the system's narrow one, which all but
    /// closes beside SF Mono's digits.
    public let whole: String
    /// Without its period: "6:00".
    let time: String
    /// "6".
    let hour: String
    /// "00".
    let minute: String
    /// "PM"; nil on a 24-hour clock.
    let period: String?
    /// Whether the period is written before the time, as in Chinese and Korean.
    let isPeriodFirst: Bool

    /// `minutes` are after midnight.
    public init(minutes: Int, locale: Locale) {
        // A day in GMT, which no clock change shortens.
        let style = Date.FormatStyle(locale: locale, timeZone: .gmt).hour().minute()
        let text = style.attributed
            .format(Date(timeIntervalSinceReferenceDate: Double(minutes * 60)))
        let runs = text.runs.map { (field: $0.dateField, text: String(text[$0.range].characters)) }
        func part(
            _ field: AttributeScopes.FoundationAttributes.DateFieldAttribute
                .Field,
        ) -> String? {
            runs.first { $0.field == field }?.text
        }
        whole = runs.map(\.text).joined().replacing("\u{202F}", with: "\u{A0}")
        time = runs.filter { $0.field != .amPM }.map(\.text).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        hour = part(.hour) ?? ""
        minute = part(.minute) ?? ""
        period = part(.amPM)
        isPeriodFirst = runs.first?.field == .amPM
    }
}
