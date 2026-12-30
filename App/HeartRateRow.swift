import DesignSystem
import SwiftUI
import WorkoutStore

/// The exercise sheet's Target heart rate row, on a ride: Off, one of the person's zones in Apple
/// Health, which a line under them says, or a range of their own from its wheels. One never set
/// shows as the zone it is held to. With no zones, Off and "Your own range" alone, with what zones
/// need under them, and a zone chosen before reads Off.
struct HeartRateRow: View {
    @Binding var target: HeartRateTarget?
    /// The person's, the easiest first.
    let zones: [HeartRateRange]
    let isOpen: Bool
    let onToggle: () -> Void

    @Environment(\.locale) private var locale
    /// What the wheels hold while it is off: the range last shown.
    @State private var lastRange: HeartRateRange?

    /// The choice that isn't a zone's number or 0, Off.
    private static let ownRange = -1
    /// The row sets this ride's target alone; the zones are the person's, everywhere.
    private static var zonesSource: String {
        String(localized: "Your zones come from Apple Health.")
    }

    /// Apps can't tell being refused from there being nothing to read, so it says both.
    private static var needsForZones: String {
        String(localized: """
        To use zones, add your date of birth in Apple Health and let PlusPlus read your heart rate.
        """)
    }

    /// The wheels' range until a zone or a range has been shown.
    private static let start = HeartRateRange(low: 120, high: 140)

    var body: some View {
        let range = target?.range(in: zones)
        let wheels = shown.wheels
        HeartRateTargetRow(
            note: note,
            value: range?.text(locale: locale) ?? String(localized: "Off"),
            spokenValue: range.map {
                String(localized: "\($0.spoken(locale: locale)) beats per minute")
            } ?? String(localized: "Off"),
            choices: choices,
            choicesNote: zones.isEmpty ? Self.needsForZones : Self.zonesSource,
            picked: picked,
            low: wheels.low,
            high: wheels.high,
            lows: HeartRateRange.lows,
            highs: HeartRateRange.highs,
            isOpen: isOpen,
            onToggle: onToggle,
            onPick: pick,
            onLow: { set(.range(shown.turning(low: $0))) },
            onHigh: { set(.range(shown.turning(high: $0))) },
        )
    }

    /// The range the wheels show.
    private var shown: HeartRateRange {
        target?.range(in: zones) ?? lastRange
            ?? HeartRateTarget.neverSet.range(in: zones) ?? Self.start
    }

    private var note: String? {
        guard target?.range(in: zones) != nil else { return nil }
        return switch target?.held {
        case let .zone(number): Self.name(ofZone: number, locale: locale)
        case .range: String(localized: "Your own range")
        case .off, .neverSet, nil: nil
        }
    }

    private static func name(ofZone number: Int, locale: Locale) -> String {
        String(localized: "Zone \(number.localized(locale))")
    }

    private var choices: [HeartRateTargetRow.Choice] {
        let off = String(localized: "Off")
        let own = String(localized: "Your own range")
        return [.init(id: 0, title: off, spoken: off)] + (
            zones.isEmpty ? [.init(id: Self.ownRange, title: own, spoken: own)]
                : zones.indices.map { index in
                    .init(
                        id: index + 1,
                        title: (index + 1).localized(locale),
                        spoken: Self.name(ofZone: index + 1, locale: locale),
                    )
                }
        )
    }

    private var picked: Int? {
        guard target?.range(in: zones) != nil else { return 0 }
        return switch target?.held {
        case let .zone(number): number
        case .range: zones.isEmpty ? Self.ownRange : nil
        case .off, .neverSet, nil: 0
        }
    }

    private func pick(_ choice: Int) {
        switch choice {
        case 0: set(.off)
        case Self.ownRange: set(.range(shown))
        default: set(.zone(choice))
        }
    }

    private func set(_ changed: HeartRateTarget) {
        lastRange = shown
        withAnimation(.tapChange) { target = changed }
    }
}
